// メディア E2EE の鍵の配送（暗号化 to-device）と、鍵のローテーション管理。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2023-2026 The Matrix.org Foundation C.I.C.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.
//
// 移植元（Apache-2.0）:
// - matrix-js-sdk src/matrixrtc/ToDeviceKeyTransport.ts（送受信・検証）
// - matrix-js-sdk src/matrixrtc/RTCEncryptionManager.ts（鍵の生成・配布・ローテーション）
// - matrix-js-sdk src/matrixrtc/utils.ts（OutdatedKeyFilter）
// - matrix-js-sdk src/matrixrtc/types.ts（EncryptionKeysToDeviceEventContent）
//
// 送る内容（従来方式のメンバー宛て。`io.element.call.encryption_keys`）:
// {
//   "room_id": "!room:server",
//   "member_id": "@me:server:DEVICE",            // 自分の memberId
//   "media_key": {"index": 0, "key": "<base64>"},
//   "keys":      {"index": 0, "key": "<base64>"}, // 互換のため（deprecated）
//   "member": {"claimed_device_id": "DEVICE", "id": "@me:server:DEVICE"}
// }
// sticky event 方式のメンバーには `m.rtc.encryption_key`（keys / member.id なし）を送る。
//
// 鍵は 32 バイトの乱数、インデックスは 0〜255 を循環する。
// - 新しい参加者: 鍵が 10 秒以内に作られたものならそのまま配る。古ければ新しい鍵にする。
// - 退出者がいる: 必ず新しい鍵にして全員に配り、1 秒待ってから自分の送信に使う。
//
// Flutter に依存しない純粋な Dart（matrix SDK にも依存しない）。

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'call_membership.dart';

/// 従来方式の鍵イベント（js-sdk の EventType.CallEncryptionKeysPrefix）。
const kCallEncryptionKeysEventType = 'io.element.call.encryption_keys';

/// sticky event 方式の鍵イベント（js-sdk の EventType.RTCEncryptionKey）。
const kRtcEncryptionKeyEventType = 'm.rtc.encryption_key';

/// 鍵の送り先。
class RtcKeyTarget {
  const RtcKeyTarget({
    required this.userId,
    required this.deviceId,
    required this.membershipTs,
    this.isSticky = false,
  });

  factory RtcKeyTarget.fromMembership(RtcCallMembership m) => RtcKeyTarget(
    userId: m.userId,
    deviceId: m.deviceId,
    membershipTs: m.createdTs,
    isSticky: m.isSticky,
  );

  final String userId;
  final String deviceId;

  /// メンバーシップの createdTs（js-sdk の membershipTs。参加し直すと変わる）。
  final int membershipTs;
  final bool isSticky;

  bool sameDevice(RtcKeyTarget o) =>
      o.userId == userId && o.deviceId == deviceId;

  bool sameMembership(RtcKeyTarget o) =>
      sameDevice(o) && o.membershipTs == membershipTs;

  @override
  String toString() => '$userId:$deviceId@$membershipTs';
}

/// 受信した鍵。
class RtcReceivedKey {
  const RtcReceivedKey({
    required this.userId,
    required this.deviceId,
    required this.memberId,
    required this.keyBase64,
    required this.index,
    required this.receivedAtMs,
  });

  final String userId;
  final String deviceId;
  final String memberId;
  final String keyBase64;
  final int index;
  final int receivedAtMs;
}

/// 暗号化 to-device の送信 API。本番は matrix_rtc_api.dart の実装を使う。
abstract class RtcToDeviceApi {
  /// [targets] の各デバイスに Olm で暗号化して送る。
  Future<void> sendEncryptedToDevice(
    String eventType,
    List<RtcKeyTarget> targets,
    Map<String, Object?> content,
  );
}

/// 鍵 content の生成（ToDeviceKeyTransport.sendKey の legacyContent / stableContent）。
Map<String, Object?> buildEncryptionKeysContent({
  required String roomId,
  required String memberId,
  required String deviceId,
  required String keyBase64,
  required int index,
  bool stable = false,
}) {
  final mediaKey = {'index': index, 'key': keyBase64};
  if (stable) {
    return {
      'room_id': roomId,
      'member_id': memberId,
      'media_key': mediaKey,
      'member': {'claimed_device_id': deviceId},
    };
  }
  return {
    'room_id': roomId,
    'member_id': memberId,
    'media_key': mediaKey,
    'keys': mediaKey,
    'member': {'claimed_device_id': deviceId, 'id': memberId},
  };
}

/// 受信した鍵 content の検証（ToDeviceKeyTransport.getValidEventContent）。
/// 不正なら null。
({String keyBase64, int index, String? memberId, String deviceId})?
parseEncryptionKeysContent({
  required String type,
  required Map<String, Object?> content,
  required String expectedRoomId,
}) {
  final isStable = type == kRtcEncryptionKeyEventType;
  if (!isStable && type != kCallEncryptionKeysEventType) return null;
  if (content['room_id'] != expectedRoomId) return null;
  ({String key, int index})? mediaKey(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['key'];
    final index = raw['index'];
    if (key is! String || key.isEmpty || index is! num) return null;
    return (key: key, index: index.toInt());
  }

  final mk =
      mediaKey(content['media_key']) ??
      (isStable ? null : mediaKey(content['keys']));
  if (mk == null) return null;
  final member = content['member'];
  final memberIdRaw =
      content['member_id'] ??
      (isStable || member is! Map ? null : member['id']);
  if (isStable && memberIdRaw == null) return null;
  if (memberIdRaw != null && memberIdRaw is! String) return null;
  final deviceId = member is Map ? member['claimed_device_id'] : null;
  if (deviceId is! String || deviceId.isEmpty) return null;
  return (
    keyBase64: mk.key,
    index: mk.index,
    memberId: memberIdRaw as String?,
    deviceId: deviceId,
  );
}

/// base64（標準・URL セーフ、パディングの有無を問わない）を復号する。
Uint8List decodeKeyBase64(String s) {
  var t = s.replaceAll('-', '+').replaceAll('_', '/').trim();
  while (t.length % 4 != 0) {
    t += '=';
  }
  return base64.decode(t);
}

/// to-device で鍵を送受信する（js-sdk の ToDeviceKeyTransport）。
class ToDeviceKeyTransport {
  ToDeviceKeyTransport({
    required this.api,
    required this.roomId,
    required this.userId,
    required this.deviceId,
    required this.memberId,
    int Function()? nowMs,
  }) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final RtcToDeviceApi api;
  final String roomId;
  final String userId;
  final String deviceId;
  final String memberId;
  final int Function() _nowMs;

  final _keys = StreamController<RtcReceivedKey>.broadcast();

  /// 受信した（検証済みの）鍵。
  Stream<RtcReceivedKey> get onKey => _keys.stream;

  int keysSent = 0;
  int keysReceived = 0;

  /// [members] に鍵を送る（自分は除く）。
  Future<void> sendKey(
    String keyBase64,
    int index,
    List<RtcKeyTarget> members,
  ) async {
    final legacy = <RtcKeyTarget>[];
    final stable = <RtcKeyTarget>[];
    for (final m in members) {
      if (m.userId == userId && m.deviceId == deviceId) continue;
      (m.isSticky ? stable : legacy).add(m);
    }
    if (legacy.isEmpty && stable.isEmpty) return;
    await Future.wait([
      if (legacy.isNotEmpty)
        api.sendEncryptedToDevice(
          kCallEncryptionKeysEventType,
          legacy,
          buildEncryptionKeysContent(
            roomId: roomId,
            memberId: memberId,
            deviceId: deviceId,
            keyBase64: keyBase64,
            index: index,
          ),
        ),
      if (stable.isNotEmpty)
        api.sendEncryptedToDevice(
          kRtcEncryptionKeyEventType,
          stable,
          buildEncryptionKeysContent(
            roomId: roomId,
            memberId: memberId,
            deviceId: deviceId,
            keyBase64: keyBase64,
            index: index,
            stable: true,
          ),
        ),
    ]);
    keysSent++;
  }

  /// 受信した to-device イベントを処理する。採用したら true。
  ///
  /// [wasEncrypted] が false（平文で届いた鍵）は無視する（js-sdk と同じ）。
  /// [senderCurve25519Key] と [knownDeviceCurve25519Key] が両方分かる場合は、
  /// 自称のデバイス ID と実際に暗号化したデバイスが一致するかも確認する
  /// （js-sdk はしていない追加の検査）。
  bool handleToDeviceEvent({
    required String type,
    required String sender,
    required Map<String, Object?> content,
    required bool wasEncrypted,
    String? senderCurve25519Key,
    String? Function(String userId, String deviceId)? knownDeviceCurve25519Key,
  }) {
    if (type != kCallEncryptionKeysEventType &&
        type != kRtcEncryptionKeyEventType) {
      return false;
    }
    if (!wasEncrypted) return false;
    final parsed = parseEncryptionKeysContent(
      type: type,
      content: content,
      expectedRoomId: roomId,
    );
    if (parsed == null) return false;
    if (senderCurve25519Key != null && knownDeviceCurve25519Key != null) {
      final known = knownDeviceCurve25519Key(sender, parsed.deviceId);
      if (known != null && known != senderCurve25519Key) return false;
    }
    keysReceived++;
    if (!_keys.isClosed) {
      _keys.add(
        RtcReceivedKey(
          userId: sender,
          deviceId: parsed.deviceId,
          memberId: parsed.memberId ?? '$sender:${parsed.deviceId}',
          keyBase64: parsed.keyBase64,
          index: parsed.index,
          receivedAtMs: _nowMs(),
        ),
      );
    }
    return true;
  }

  Future<void> dispose() => _keys.close();
}
