// ルームごとの MatrixRTC セッション（通話メンバーシップの集合の監視）と、
// 参加中の全ルームのセッションをまとめて扱うマネージャ。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2023-2026 The Matrix.org Foundation C.I.C.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.
//
// 移植元（Apache-2.0）:
// - matrix-js-sdk src/matrixrtc/MatrixRTCSession.ts
//   （sessionMembershipsForSlot / collectMembersEvents / quickFilterNonRelevantContents /
//    isValidMembership / setExpiryTimer / recalculateSessionMembers）
// - matrix-js-sdk src/matrixrtc/MatrixRTCSessionManager.ts
//
// 判定は state_key の書式に依存せず、content と sender で行う。
// 計算部分は [computeSessionMemberships] に純粋関数として切り出してある。
//
// 注意: matrix SDK は「部分的に読み込まれたルーム」では importantStateEvents に
// 含まれない state を捨てる。サイドバーに未参加ルームの通話参加者を出すには、
// Client の生成時（init より前）に [kRtcImportantStateEvents] を
// `importantStateEvents` に加えること（[MatrixRtcSessionManager] も念のため追加する）。

import 'dart:async';

import 'package:matrix/matrix.dart';

import 'call_membership.dart';
import 'rtc_raw_event.dart';
import 'rtc_sticky_event_sync.dart';
import 'sticky_events.dart';

export 'rtc_raw_event.dart';

/// Element の「ビデオルーム」と同じ、通話用ルームの型（m.room.create の `type`）。
const kCallRoomType = 'org.matrix.msc3417.call';

/// Client の importantStateEvents に追加すべき state の型。
const kRtcImportantStateEvents = {kCallMemberEventType};

/// ボイスチャンネル（通話用ルーム）かどうか。
bool isCallRoom(Room room) =>
    room.getState(EventTypes.RoomCreate)?.content['type'] == kCallRoomType;

/// MatrixRTCSession.sessionMembershipsForSlot の移植。
///
/// - [stateEvents]: ルーム状態の `org.matrix.msc3401.call.member`（全 state_key）
/// - [stickyEvents]: 受信した `m.rtc.member`（同じ sticky key は新しいものだけ渡すこと）
/// - [isJoined]: その人がルームに参加しているか（分からなければ true を返す）
/// - [includeLegacyArrayFormat]: 廃止済みの `memberships: [...]` 形式も数えるか。
///   js-sdk の現行版は無視する（state event は消せないので古いものが残っているため）。
///
/// 戻り値は参加時刻（createdTs）の昇順。同じデバイスは 1 件にまとめる。
List<RtcCallMembership> computeSessionMemberships({
  required Iterable<RtcRawEvent> stateEvents,
  Iterable<RtcRawEvent> stickyEvents = const [],
  required int nowMs,
  bool Function(String userId)? isJoined,
  String application = kCallApplication,
  String callId = kRoomCallId,
  bool includeLegacyArrayFormat = false,
  String? roomId,
}) {
  final stickyKeys = <String>{};
  final candidates = <RtcCallMembership>[];
  for (final e in stickyEvents) {
    final key = e.stickyKey;
    if (key != null) stickyKeys.add(key);
    candidates.addAll(
      parseRtcMemberships(
        type: e.type,
        content: e.content,
        sender: e.sender,
        originServerTs: e.originServerTs,
        stateKey: e.stateKey,
        eventId: e.eventId,
        roomId: roomId,
      ),
    );
  }
  for (final e in stateEvents) {
    // sticky event に同じキーがあれば state event は見ない（js-sdk と同じ）。
    if (e.stateKey != null && stickyKeys.contains(e.stateKey)) continue;
    final content = e.content;
    if (isLeftMembershipContent(content)) continue;
    final isLegacyArray =
        content['memberships'] is List && !content.containsKey('application');
    if (isLegacyArray && !includeLegacyArrayFormat) continue;
    candidates.addAll(
      parseRtcMemberships(
        type: e.type,
        content: content,
        sender: e.sender,
        originServerTs: e.originServerTs,
        stateKey: e.stateKey,
        eventId: e.eventId,
        roomId: roomId,
      ),
    );
  }

  final targetSlot = '$application#$callId';
  final byDevice = <String, RtcCallMembership>{};
  for (final m in candidates) {
    // isValidMembership: 別のスロット、期限切れ、ルームにいない人を除く。
    if (m.slotId != targetSlot) continue;
    if (m.isExpired(nowMs)) continue;
    if (isJoined != null && !isJoined(m.userId)) continue;
    final existing = byDevice[m.key];
    if (existing == null || _prefer(m, existing)) byDevice[m.key] = m;
  }
  final list = byDevice.values.toList()
    ..sort((a, b) => a.createdTs.compareTo(b.createdTs));
  return list;
}

int _kindRank(RtcMembershipKind k) => switch (k) {
  RtcMembershipKind.rtc => 2,
  RtcMembershipKind.session => 1,
  RtcMembershipKind.legacyArray => 0,
};

bool _prefer(RtcCallMembership a, RtcCallMembership b) {
  final ra = _kindRank(a.kind), rb = _kindRank(b.kind);
  if (ra != rb) return ra > rb;
  return a.eventTs > b.eventTs;
}

/// 次に再計算すべき時刻（最も早い失効時刻）までのミリ秒。無ければ null。
int? msUntilNextExpiry(Iterable<RtcCallMembership> memberships, int nowMs) {
  int? soonest;
  for (final m in memberships) {
    final ms = m.msUntilExpiry(nowMs);
    if (soonest == null || ms < soonest) soonest = ms;
  }
  return soonest;
}

/// 1 つのルームの通話セッション。
class MatrixRtcSession {
  MatrixRtcSession._(
    this.room, {
    required this.nowMs,
    required this.includeLegacyArrayFormat,
  });

  final Room room;
  final int Function() nowMs;
  final bool includeLegacyArrayFormat;

  /// sticky key（sender|key）→ 最新の m.rtc.member。
  final Map<String, RtcRawEvent> _sticky = {};

  List<RtcCallMembership> _memberships = const [];

  /// 現在の参加者（参加時刻の昇順）。
  List<RtcCallMembership> get memberships => _memberships;

  final _changed = StreamController<List<RtcCallMembership>>.broadcast();

  /// メンバーシップの集合が変わったとき（新しい一覧）に流れる。
  Stream<List<RtcCallMembership>> get onMembershipsChanged => _changed.stream;

  Timer? _expiryTimer;
  bool _scheduled = false;
  bool _disposed = false;

  String get roomId => room.id;

  /// 再計算を予約する（同じフレーム内の複数の変更をまとめる）。
  void scheduleRecalculate() {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      recalculate();
    });
  }

  /// ルーム状態からメンバーシップを計算し直す。変化があれば true。
  bool recalculate() {
    if (_disposed) return false;
    final now = nowMs();
    final stateEvents = <RtcRawEvent>[];
    final states = room.states[kCallMemberEventType];
    if (states != null) {
      for (final s in states.values) {
        final raw = _rawFromState(s, now);
        if (raw != null) stateEvents.add(raw);
      }
    }
    // sticky event は送信から一定時間で消える。
    _sticky.removeWhere((_, e) => e.originServerTs + kStickyDurationMs <= now);
    final next = computeSessionMemberships(
      stateEvents: stateEvents,
      stickyEvents: _sticky.values,
      nowMs: now,
      isJoined: _isJoined,
      includeLegacyArrayFormat: includeLegacyArrayFormat,
      roomId: room.id,
    );
    final changed =
        next.length != _memberships.length ||
        Iterable<int>.generate(next.length)
            .any((i) => next[i] != _memberships[i]);
    _memberships = List.unmodifiable(next);
    _setExpiryTimer(now);
    if (changed && !_changed.isClosed) _changed.add(_memberships);
    return changed;
  }

  bool _isJoined(String userId) {
    final state = room.getState(EventTypes.RoomMember, userId);
    // lazy loading でメンバー情報が無い場合は参加中とみなす。
    if (state == null) return true;
    return state.content['membership'] == 'join';
  }

  static RtcRawEvent? _rawFromState(StrippedStateEvent s, int now) {
    final int ts;
    String? eventId;
    if (s is MatrixEvent) {
      ts = s.originServerTs.millisecondsSinceEpoch;
      eventId = s.eventId;
    } else {
      // 招待中のルームなどの stripped state。時刻が無いので今とみなす。
      ts = now;
    }
    return RtcRawEvent(
      type: s.type,
      content: s.content,
      sender: s.senderId,
      originServerTs: ts,
      stateKey: s.stateKey,
      eventId: eventId,
    );
  }

  /// 受信した m.rtc.member（sticky event）を取り込む。
  void addStickyEvent(RtcRawEvent e) {
    final key = e.stickyKey;
    if (key == null) return;
    final k = '${e.sender}|$key';
    final existing = _sticky[k];
    if (existing != null) {
      if (existing.eventId != null && existing.eventId == e.eventId) return;
      if (existing.originServerTs > e.originServerTs) return;
    }
    _sticky[k] = e;
    scheduleRecalculate();
  }

  void _setExpiryTimer(int now) {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final ms = msUntilNextExpiry(_memberships, now);
    if (ms == null) return;
    _expiryTimer = Timer(
      Duration(milliseconds: ms < 0 ? 0 : ms + 1),
      recalculate,
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    _expiryTimer?.cancel();
    await _changed.close();
  }
}

/// 参加中の全ルームの通話セッションを管理する。
///
/// サイドバーは、自分が通話に参加していないルームの参加者も表示する（Discord と同じ）。
class MatrixRtcSessionManager {
  MatrixRtcSessionManager(
    this.client, {
    int Function()? nowMs,
    this.includeLegacyArrayFormat = false,
    StickySyncCollector? stickyCollector,
  }) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       _stickyCollector =
           stickyCollector ?? StickySyncCollector.forClient(client) {
    _stickySync = RtcStickyEventSync(
      client: client,
      nowMs: _nowMs,
      addStickyEvent: (room, event) => sessionFor(room).addStickyEvent(event),
      isDisposed: () => _disposed,
    );
    client.importantStateEvents.addAll(kRtcImportantStateEvents);
  }

  final Client client;
  final int Function() _nowMs;
  final bool includeLegacyArrayFormat;
  final StickySyncCollector? _stickyCollector;

  final Map<String, MatrixRtcSession> _sessions = {};
  final Map<String, StreamSubscription<List<RtcCallMembership>>> _sessionSubs =
      {};
  final List<StreamSubscription<Object?>> _subs = [];
  final _roomChanged = StreamController<String>.broadcast();

  late final RtcStickyEventSync _stickySync;
  bool _started = false;
  bool _disposed = false;

  /// 通話参加者が変わったルームの ID が流れる。
  Stream<String> get onRoomChanged => _roomChanged.stream;

  /// 監視を始める。何度呼んでもよい。
  void start() {
    if (_started) return;
    _started = true;
    _subs.add(
      client.onRoomState.stream.listen((update) {
        final type = update.state.type;
        if (type == kCallMemberEventType) {
          _sessionForId(update.roomId)?.scheduleRecalculate();
        } else if (type == EventTypes.RoomMember) {
          // 退出した人のメンバーシップを消すため。通話があるルームだけ再計算する。
          final s = _sessions[update.roomId];
          if (s != null && s.memberships.isNotEmpty) s.scheduleRecalculate();
        }
      }),
    );
    void onTimeline(Event e) {
      if (e.type != kRtcMemberEventType &&
          e.type != kRtcMemberUnstableEventType) {
        return;
      }
      _sessionForId(e.room.id)?.addStickyEvent(
        RtcRawEvent(
          type: e.type,
          content: e.content,
          sender: e.senderId,
          originServerTs: e.originServerTs.millisecondsSinceEpoch,
          eventId: e.eventId,
        ),
      );
    }

    _subs
      ..add(client.onTimelineEvent.stream.listen(onTimeline))
      ..add(client.onDecryptedTimelineEvent.stream.listen(onTimeline))
      ..add(
        client.onSync.stream.listen((sync) {
          final now = _nowMs();
          _stickyCollector?.pruneExpired(now);
          // 新しく参加したルーム・退出したルームを反映する。
          final left = sync.rooms?.leave?.keys ?? const <String>[];
          for (final id in left) {
            _stickyCollector?.clearRoom(id);
            _stickySync.removeRoom(id);
            unawaited(_removeSession(id));
          }
          final joined = sync.rooms?.join?.keys ?? const <String>[];
          for (final id in joined) {
            if (_stickySync.hasPendingFor(id)) {
              unawaited(_stickySync.flushPendingForRoom(id));
            }
            if (!_sessions.containsKey(id)) _sessionForId(id)?.recalculate();
          }
          // to-device で Megolm 鍵が遅れて届いた場合、保留中の暗号化スティッキーイベントを再復号する。
          if ((sync.toDevice?.isNotEmpty ?? false) && _stickySync.hasPending) {
            for (final id in _stickySync.pendingRoomIds) {
              unawaited(_stickySync.flushPendingForRoom(id));
            }
          }
        }),
      );
    final stickyCollector = _stickyCollector;
    if (stickyCollector != null) {
      stickyCollector.pruneExpired(_nowMs());
      _subs.add(
        stickyCollector.onStickyEvent.listen(
          (ev) => unawaited(_stickySync.ingest(ev)),
        ),
      );
      for (final ev in stickyCollector.bufferedEvents) {
        unawaited(_stickySync.ingest(ev));
      }
    }
    for (final room in client.rooms) {
      if (room.membership != Membership.join) continue;
      if (room.states[kCallMemberEventType]?.isNotEmpty ?? false) {
        sessionFor(room).recalculate();
      }
    }
    unawaited(_stickySync.replayCachedTimelineEvents());
  }

  /// [room] のセッション（なければ作る）。
  MatrixRtcSession sessionFor(Room room) {
    final existing = _sessions[room.id];
    if (existing != null) return existing;
    final s = MatrixRtcSession._(
      room,
      nowMs: _nowMs,
      includeLegacyArrayFormat: includeLegacyArrayFormat,
    );
    _sessions[room.id] = s;
    _sessionSubs[room.id] = s.onMembershipsChanged.listen((_) {
      if (!_roomChanged.isClosed) _roomChanged.add(room.id);
    });
    s.recalculate();
    return s;
  }

  MatrixRtcSession? _sessionForId(String roomId) {
    final existing = _sessions[roomId];
    if (existing != null) return existing;
    final room = client.getRoomById(RoomId(roomId));
    if (room == null || room.membership != Membership.join) return null;
    return sessionFor(room);
  }

  /// [roomId] の現在の通話参加者（無ければ空）。
  List<RtcCallMembership> membershipsFor(String roomId) =>
      _sessions[roomId]?.memberships ?? const [];

  /// 通話が行われているルーム → 参加者。
  Map<String, List<RtcCallMembership>> get activeCalls => {
    for (final e in _sessions.entries)
      if (e.value.memberships.isNotEmpty) e.key: e.value.memberships,
  };

  Future<void> _removeSession(String roomId) async {
    final s = _sessions.remove(roomId);
    await _sessionSubs.remove(roomId)?.cancel();
    if (s != null) {
      final hadMembers = s.memberships.isNotEmpty;
      await s.dispose();
      if (hadMembers && !_roomChanged.isClosed) _roomChanged.add(roomId);
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _stickySync.clear();
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    for (final id in _sessions.keys.toList()) {
      await _removeSession(id);
    }
    await _roomChanged.close();
  }
}
