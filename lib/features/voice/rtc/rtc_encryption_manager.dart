// メディア E2EE の鍵のローテーション管理（matrix-js-sdk RTCEncryptionManager の移植）。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2025-2026 The Matrix.org Foundation C.I.C.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.
//
// 鍵は 32 バイトの乱数、インデックスは 0〜255 を循環する。
// - 新しい参加者: 鍵が 10 秒以内に作られたものならそのまま配る。古ければ新しい鍵にする。
// - 退出者がいる: 必ず新しい鍵にして全員に配り、1 秒待ってから自分の送信に使う。
//
// Flutter に依存しない純粋な Dart（matrix SDK にも依存しない）。

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'call_membership.dart';
import 'rtc_key_transport.dart';

/// LiveKit に渡す鍵の更新。
class RtcMediaKeyUpdate {
  const RtcMediaKeyUpdate({
    required this.key,
    required this.index,
    required this.userId,
    required this.deviceId,
    required this.backendIdentity,
    required this.isLocal,
  });

  final Uint8List key;
  final int index;
  final String userId;
  final String deviceId;

  /// LiveKit の参加者 ID（従来方式では `<user_id>:<device_id>`）。
  final String backendIdentity;
  final bool isLocal;
}

class _OutboundSession {
  _OutboundSession(this.key, this.keyId, this.creationTs);
  final Uint8List key;
  final int keyId;
  final int creationTs;
  final List<RtcKeyTarget> sharedWith = [];
}

/// js-sdk の RTCEncryptionManager の移植。
class RtcEncryptionManager {
  RtcEncryptionManager({
    required this.userId,
    required this.deviceId,
    required this.memberId,
    required this.ownBackendIdentities,
    required this.getMemberships,
    required this.transport,
    required this.onMediaKey,
    this.onDistributionError,
    int Function()? nowMs,
    this.useKeyDelayMs = 1000,
    this.keyRotationGracePeriodMs = 10000,
    Random? random,
  }) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       _random = random ?? Random.secure();

  final String userId;
  final String deviceId;
  final String memberId;

  /// LiveKit 上の自分の参加者 ID（JWT の `sub`）。
  final List<String> ownBackendIdentities;
  final List<RtcCallMembership> Function() getMemberships;
  final ToDeviceKeyTransport transport;
  final void Function(RtcMediaKeyUpdate update) onMediaKey;
  final void Function(Object error, StackTrace stackTrace)? onDistributionError;

  /// 新しい鍵を配ってから自分の送信に使い始めるまでの待ち時間
  /// （js-sdk の join() での既定値 1000ms）。
  final int useKeyDelayMs;

  /// 新しい参加者が来ても、鍵がこれより新しければローテーションしない。
  final int keyRotationGracePeriodMs;

  final int Function() _nowMs;
  final Random _random;

  _OutboundSession? _outbound;
  int _nextKeyId = 0;
  Future<void>? _distribution;
  bool _needAgain = false;
  bool _joined = false;
  StreamSubscription<RtcReceivedKey>? _sub;

  /// [allKeys] に残す、参加者（デバイス）ごとの鍵インデックスの数（新しい順）。
  /// 遅れて届くフレームは直前の数世代の鍵で足りるので、それより古いものは捨てる。
  static const maxKeyIndexesPerParticipant = 16;

  /// メンバーシップ待ちで保留する鍵の上限（超えたら古いものから捨てる）。
  static const maxPendingKeys = 256;

  /// OutdatedKeyFilter で参加者ごとに覚えるインデックスの上限。
  static const _maxTsPerParticipant = 256;

  /// OutdatedKeyFilter で覚える送信元（user|device|member）の上限。
  /// 送信元の deviceId・memberId は相手が自由に決められるので、
  /// メンバーシップの更新を待たずに、最近使われていないものから忘れる。
  static const maxTrackedKeySenders = 512;

  /// OutdatedKeyFilter: 参加者 → インデックス → 受信時刻。
  /// 挿入順を最近使った順に保つ（先頭がいちばん古い）。
  final Map<String, Map<int, int>> _tsBuffer = {};

  /// OutdatedKeyFilter が覚えている送信元の数（テスト用）。
  int get trackedKeySenderCount => _tsBuffer.length;
  final List<RtcReceivedKey> _pending = [];

  /// 受け取った鍵（参加者キー → 鍵の一覧）。LiveKit 側の準備が遅れたとき用。
  /// 参加者ごとに [maxKeyIndexesPerParticipant] 個のインデックスまで保持し、
  /// 退出した参加者の分は [onMembershipsUpdate] で捨てる。
  final Map<String, List<RtcMediaKeyUpdate>> _keyRings = {};

  /// 現在の送信鍵のインデックス（テスト用）。
  int? get currentKeyIndex => _outbound?.keyId;

  void join() {
    if (_joined) return;
    _joined = true;
    _sub = transport.onKey.listen(_onKeyReceived);
  }

  Future<void> leave() async {
    _joined = false;
    _needAgain = false;
    _outbound = null;
    await _sub?.cancel();
    _sub = null;
    _keyRings.clear();
    _pending.clear();
    _tsBuffer.clear();
  }

  /// これまでに受け取った鍵をすべて返す（LiveKit の再接続時などに再投入する）。
  Iterable<RtcMediaKeyUpdate> get allKeys => _keyRings.values.expand((e) => e);

  /// メンバーシップが変わるたびに呼ぶ（js-sdk の onMembershipsUpdate）。
  void onMembershipsUpdate() {
    if (!_joined) return;
    _dropLeftParticipants();
    _ensureKeyDistribution();
    final pending = List.of(_pending);
    _pending.clear();
    for (final k in pending) {
      _addKeyToParticipant(k);
    }
  }

  /// 配布が進行中なら終わるのを待つ（テスト用）。
  Future<void> get idle async {
    while (_distribution != null) {
      await _distribution;
    }
  }

  void _ensureKeyDistribution() {
    if (_distribution == null) {
      _distribution = _rollout().whenComplete(() {
        _distribution = null;
        if (_needAgain && _joined) {
          _needAgain = false;
          _ensureKeyDistribution();
        }
      });
    } else {
      _needAgain = true;
    }
  }

  Uint8List _randomKey() {
    final k = Uint8List(32);
    for (var i = 0; i < k.length; i++) {
      k[i] = _random.nextInt(256);
    }
    return k;
  }

  void _emitOwn(_OutboundSession s) {
    for (final id in ownBackendIdentities) {
      _emit(
        RtcMediaKeyUpdate(
          key: s.key,
          index: s.keyId,
          userId: userId,
          deviceId: deviceId,
          backendIdentity: id,
          isLocal: true,
        ),
      );
    }
  }

  void _emit(RtcMediaKeyUpdate u) {
    final ring = _keyRings['${u.userId}|${u.deviceId}'] ??= [];
    // 同じ参加者 ID・インデックスの古い鍵は上書きされるので残さない。
    ring
      ..removeWhere(
        (e) => e.index == u.index && e.backendIdentity == u.backendIdentity,
      )
      ..add(u);
    // 新しい順に maxKeyIndexesPerParticipant 個のインデックスだけ残す。
    final keep = <int>{};
    for (var i = ring.length - 1; i >= 0; i--) {
      if (keep.length >= maxKeyIndexesPerParticipant &&
          !keep.contains(ring[i].index)) {
        break;
      }
      keep.add(ring[i].index);
    }
    if (keep.length < ring.length) {
      ring.removeWhere((e) => !keep.contains(e.index));
    }
    onMediaKey(u);
  }

  /// セッションから居なくなった参加者の鍵を捨てる（自分の鍵は残す）。
  /// LiveKit 側に設定済みの鍵は消えない。参加し直した参加者は鍵を配り直す。
  void _dropLeftParticipants() {
    final active = <String>{'$userId|$deviceId'};
    for (final m in getMemberships()) {
      active.add('${m.userId}|${m.deviceId}');
    }
    _keyRings.removeWhere((k, _) => !active.contains(k));
    _tsBuffer.removeWhere((k, _) => !active.any((p) => k.startsWith('$p|')));
  }

  Future<void> _rollout() async {
    if (_outbound == null) {
      final first = _createNextOutbound();
      _outbound = first;
      _emitOwn(first);
    }
    final toShareWith = getMemberships()
        .map(RtcKeyTarget.fromMembership)
        .toList();
    var alreadyShared = _outbound!.sharedWith;
    // 参加し直した人（同じデバイスで membershipTs が違う）は鍵を捨てている可能性がある。
    alreadyShared = alreadyShared
        .where(
          (x) => !toShareWith.any(
            (o) => x.sameDevice(o) && x.membershipTs != o.membershipTs,
          ),
        )
        .toList();
    final anyLeft = alreadyShared
        .where((x) => !toShareWith.any((o) => x.sameMembership(o)))
        .toList();
    final anyJoined = toShareWith
        .where((x) => !alreadyShared.any((o) => x.sameMembership(o)))
        .toList();

    var session = _outbound!;
    var changed = false;
    var distributeTo = <RtcKeyTarget>[];
    if (anyLeft.isNotEmpty) {
      session = _createNextOutbound();
      changed = true;
      distributeTo = toShareWith;
    } else if (anyJoined.isNotEmpty) {
      final age = _nowMs() - session.creationTs;
      if (age < keyRotationGracePeriodMs) {
        distributeTo = anyJoined;
      } else {
        session = _createNextOutbound();
        changed = true;
        distributeTo = toShareWith;
      }
    }
    if (distributeTo.isEmpty) return;
    try {
      await transport.sendKey(
        base64.encode(session.key),
        session.keyId,
        distributeTo,
      );
      if (!_joined) return;
      if (changed) {
        // 鍵が届く前に使い始めないように少し待つ。
        // 待機中に currentKeyIndex が未設定の新インデックスを返さないよう、
        // _outbound 更新と _emitOwn は待機完了後にまとめて行う。
        await Future<void>.delayed(Duration(milliseconds: useKeyDelayMs));
        if (!_joined) return;
        session.sharedWith.addAll(distributeTo);
        _outbound = session;
        _emitOwn(session);
      } else {
        session.sharedWith
          ..removeWhere((x) => distributeTo.any(x.sameDevice))
          ..addAll(distributeTo);
      }
    } on Object catch (e, s) {
      onDistributionError?.call(e, s);
      // 失敗した配布は次のメンバーシップ更新で再試行される（js-sdk と同じ）。
    }
  }

  _OutboundSession _createNextOutbound() {
    final keyId = _nextKeyId;
    _nextKeyId = (_nextKeyId + 1) % 256;
    return _OutboundSession(_randomKey(), keyId, _nowMs());
  }

  void _onKeyReceived(RtcReceivedKey k) {
    if (!_joined) return;
    final mapKey = '${k.userId}|${k.deviceId}|${k.memberId}';
    // 最近使った送信元を末尾に移し、上限を超えたら先頭（最も古い）から忘れる。
    final buf = _tsBuffer.remove(mapKey) ?? <int, int>{};
    _tsBuffer[mapKey] = buf;
    while (_tsBuffer.length > maxTrackedKeySenders) {
      _tsBuffer.remove(_tsBuffer.keys.first);
    }
    final latest = buf[k.index];
    if (latest != null && latest > k.receivedAtMs) return; // 古い鍵
    // 挿入順を新しさの順に保ち、上限を超えたら古いインデックスから忘れる。
    buf
      ..remove(k.index)
      ..[k.index] = k.receivedAtMs;
    while (buf.length > _maxTsPerParticipant) {
      buf.remove(buf.keys.first);
    }
    _addKeyToParticipant(k);
  }

  void _addKeyToParticipant(RtcReceivedKey k) {
    RtcCallMembership? member;
    for (final m in getMemberships()) {
      if (m.userId == k.userId && m.deviceId == k.deviceId) {
        member = m;
        if (m.memberId == k.memberId) break;
      }
    }
    if (member == null) {
      // メンバーシップがまだ届いていない。届いたら付け直す。
      _pending.add(k);
      if (_pending.length > maxPendingKeys) {
        _pending.removeRange(0, _pending.length - maxPendingKeys);
      }
      return;
    }
    final Uint8List bytes;
    try {
      bytes = decodeKeyBase64(k.keyBase64);
    } on FormatException {
      return;
    }
    for (final id in member.backendIdentities) {
      _emit(
        RtcMediaKeyUpdate(
          key: bytes,
          index: k.index,
          userId: k.userId,
          deviceId: k.deviceId,
          backendIdentity: id,
          isLocal: false,
        ),
      );
    }
  }
}
