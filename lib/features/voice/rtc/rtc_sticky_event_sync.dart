// MatrixRTC の sticky イベント（m.rtc.member）同期とキャッシュ再生の補助。
//
// MatrixRtcSessionManager から切り出した、スティッキーイベントの保留・再復号・
// ローカル DB キャッシュのリプレイ処理。

import 'dart:async';

import 'package:matrix/matrix.dart';

import 'call_membership.dart';
import 'rtc_raw_event.dart';
import 'sticky_events.dart';

/// MatrixRtcSessionManager の sticky イベント同期を担当する。
class RtcStickyEventSync {
  RtcStickyEventSync({
    required this.client,
    required this.nowMs,
    required this.addStickyEvent,
    required this.isDisposed,
  });

  final Client client;
  final int Function() nowMs;
  final void Function(Room room, RtcRawEvent event) addStickyEvent;
  final bool Function() isDisposed;

  /// ルーム未登録または復号鍵未到着で保留中のスティッキーイベント（roomId → イベント一覧）。
  final Map<String, List<StickySyncEvent>> _pending = {};

  bool get hasPending => _pending.isNotEmpty;

  bool hasPendingFor(String roomId) => _pending.containsKey(roomId);

  List<String> get pendingRoomIds => _pending.keys.toList();

  void removeRoom(String roomId) {
    _pending.remove(roomId);
  }

  void clear() {
    _pending.clear();
  }

  static bool _isRtcMemberType(String? type) =>
      type == kRtcMemberEventType || type == kRtcMemberUnstableEventType;

  void _enqueuePendingSticky(StickySyncEvent ev) {
    final list = _pending.putIfAbsent(ev.roomId, () => []);
    final id = ev.eventId;
    if (id != null && list.any((e) => e.eventId == id)) return;
    list.add(ev);
    if (list.length > 100) {
      list.removeAt(0);
    }
  }

  Future<void> flushPendingForRoom(String roomId) async {
    final pending = _pending.remove(roomId);
    if (pending == null || pending.isEmpty) return;
    for (final ev in pending) {
      if (isDisposed()) return;
      await ingest(ev);
    }
  }

  Future<void> ingest(StickySyncEvent ev) async {
    if (isDisposed()) return;
    final ts = ev.originServerTs;
    if (ts != null && ts + kStickyDurationMs <= nowMs()) return;

    final type = ev.type;
    if (!_isRtcMemberType(type) && type != EventTypes.Encrypted) return;

    final room = client.getRoomById(RoomId(ev.roomId));
    if (room == null) {
      // HTTP 層が handleSync より先に発火した場合、onSync 到着後にリプレイする。
      _enqueuePendingSticky(ev);
      return;
    }
    if (room.membership != Membership.join) return;

    if (_isRtcMemberType(type)) {
      final sender = ev.sender;
      if (sender == null || ts == null) return;
      addStickyEvent(
        room,
        RtcRawEvent(
          type: type!,
          content: ev.content,
          sender: sender,
          originServerTs: ts,
          eventId: ev.eventId,
        ),
      );
      return;
    }

    final encryption = client.encryption;
    if (encryption == null) return;
    try {
      final encrypted = Event.fromJson(ev.eventJson, room);
      final decrypted = await encryption.decryptRoomEvent(encrypted);
      if (isDisposed()) return;
      if (decrypted.type == EventTypes.Encrypted) {
        // 鍵未到着で復号できなかった場合は保留し、後続の to-device 同期で再試行する。
        _enqueuePendingSticky(ev);
        return;
      }
      if (!_isRtcMemberType(decrypted.type)) return;
      addStickyEvent(
        room,
        RtcRawEvent(
          type: decrypted.type,
          content: decrypted.content,
          sender: decrypted.senderId,
          originServerTs: decrypted.originServerTs.millisecondsSinceEpoch,
          eventId: decrypted.eventId,
        ),
      );
    } on Object {
      _enqueuePendingSticky(ev);
    }
  }

  /// `start()` より前にローカル DB へ保存されていた `m.rtc.member` イベントをリプレイする。
  Future<void> replayCachedTimelineEvents() async {
    final now = nowMs();
    for (final room in List.of(client.rooms)) {
      if (isDisposed()) return;
      if (room.membership != Membership.join) continue;
      final List<Event> events;
      try {
        events = await client.database.getEventList(room, limit: 50);
      } on Object {
        continue;
      }
      if (isDisposed()) return;
      // getEventList は降順（新しい順）なので、古い順に適用して同一 ms の上書き逆転を防ぐ。
      for (final e in events.reversed) {
        if (isDisposed()) return;
        final ts = e.originServerTs.millisecondsSinceEpoch;
        if (ts + kStickyDurationMs <= now) continue;
        Event resolved = e;
        if (e.type == EventTypes.Encrypted) {
          final encryption = client.encryption;
          if (encryption == null) continue;
          try {
            resolved = await encryption.decryptRoomEvent(e);
          } on Object {
            continue;
          }
          if (isDisposed()) return;
        }
        if (_isRtcMemberType(resolved.type)) {
          addStickyEvent(
            room,
            RtcRawEvent(
              type: resolved.type,
              content: resolved.content,
              sender: resolved.senderId,
              originServerTs: resolved.originServerTs.millisecondsSinceEpoch,
              eventId: resolved.eventId,
            ),
          );
        }
      }
    }
  }
}
