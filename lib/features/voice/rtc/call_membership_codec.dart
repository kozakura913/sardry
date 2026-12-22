// MatrixRTC のメンバーシップの生成・比較・ID 計算。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2025-2026 The Matrix.org Foundation C.I.C.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.

import 'call_membership_json.dart';
import 'call_membership_models.dart';

export 'call_membership_json.dart'
    show computeHashedBackendIdentity, deepEquals;

/// 自分のメンバーシップの state_key（MembershipManager.ts の makeMembershipStateKey）。
///
/// `${userId}_${deviceId}_${application}${slotId}`。`m.call#ROOM` は slotId を `""` に戻す。
/// ルームバージョンが MSC3757/MSC3779 のもの以外では先頭に `_` を付ける
/// （ユーザー ID で始まる state_key は所有者しか書けないという制約を避けるため）。
String buildCallMemberStateKey({
  required String userId,
  required String deviceId,
  String application = kCallApplication,
  String callId = '',
  String? roomVersion,
}) {
  final slot = (application == kCallApplication && callId == kRoomCallId)
      ? ''
      : callId;
  final key = '${userId}_${deviceId}_$application$slot';
  if (roomVersion != null &&
      RegExp(r'^org\.matrix\.msc(3757|3779)\b').hasMatch(roomVersion)) {
    return key;
  }
  return '_$key';
}

/// 送信用の `org.matrix.msc3401.call.member` の content
/// （MembershipManager.ts の makeMyMembership。従来方式）。
///
/// - [transports] の LiveKit トランスポートは、Ruma 系クライアントが `m.livekit` を
///   解析できないため、常に `livekit` 型で送る（js-sdk と同じ）。
/// - [createdTs] は更新時だけ指定する（最初の参加では省略し、受信側は
///   origin_server_ts を使う）。
Map<String, Object?> buildSessionMembershipContent({
  required String userId,
  required String deviceId,
  required List<RtcTransport> transports,
  required int expires,
  int? createdTs,
  String application = kCallApplication,
  String callId = '',
  String? callIntent = 'audio',
  List<String>? capabilities,
  Map<String, Object?>? applicationData,
}) {
  final slot = (application == kCallApplication && callId == kRoomCallId)
      ? ''
      : callId;
  return {
    ...?applicationData,
    'application': application,
    'call_id': slot,
    'scope': 'm.room',
    'device_id': deviceId,
    'membershipID': '$userId:$deviceId',
    'expires': expires,
    'm.call.intent': ?callIntent,
    'capabilities': ?capabilities,
    'focus_active': {'type': 'livekit', 'focus_selection': 'multi_sfu'},
    'foci_preferred': [
      for (final t in transports)
        t.isLivekit ? t.copyWithType(kLegacyLivekitTransportType).json : t.json,
    ],
    'created_ts': ?createdTs,
  };
}

/// 送信用の `m.rtc.member` の content（StickyEventMembershipManager.makeMyMembership）。
///
/// matrix.org は sticky events（MSC4354）が無効なので現状は使わない。
/// サーバーが対応したときのためのインターフェースとして用意している。
Map<String, Object?> buildRtcMembershipContent({
  required String userId,
  required String deviceId,
  required String memberId,
  required List<RtcTransport> transports,
  String application = kCallApplication,
  String callId = kRoomCallId,
  String? intent = 'm.audio',
  Map<String, Object?>? applicationData,
}) {
  final published = <Map<String, Object?>>[];
  for (final t in transports) {
    final j = t.isLivekit ? t.copyWithType(kLivekitTransportType).json : t.json;
    if (!published.any((p) => deepEquals(p, j))) published.add(j);
  }
  return {
    ...?applicationData,
    'application': {'type': application, 'intent': ?intent},
    'slot_id': '$application#$callId',
    'transports': {
      'published': published,
      'can_subscribe': [kLivekitTransportType],
    },
    'member': {
      'device_id': deviceId,
      'user_id': userId,
      'id': memberId,
      'membership': 'join',
    },
    'msc4354_sticky_key': memberId,
  };
}

/// 退出用の `m.rtc.member` の content（makeMyLeftMembership）。
Map<String, Object?> buildRtcLeftMembershipContent({
  required String memberId,
  String application = kCallApplication,
  String callId = kRoomCallId,
}) => {
  'slot_id': '$application#$callId',
  'member': {'id': memberId, 'membership': 'leave'},
  'msc4354_sticky_key': memberId,
};

/// テストや変更検知で使う content の深い比較。
bool rtcContentEquals(Object? a, Object? b) => deepEquals(a, b);
