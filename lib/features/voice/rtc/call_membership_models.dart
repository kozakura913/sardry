// MatrixRTC のメンバーシップのモデル・定数・例外。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2023-2026 The Matrix.org Foundation C.I.C.
// Copyright 2025 New Vector Ltd.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.

import 'package:meta/meta.dart';

import 'call_membership_json.dart';

/// 従来方式（ルームごとの state event）のメンバーシップのイベント型。
/// js-sdk の `EventType.GroupCallMemberPrefix`。
const kCallMemberEventType = 'org.matrix.msc3401.call.member';

/// sticky event 方式（MSC4143 / MSC4354）のメンバーシップのイベント型。
/// js-sdk の `EventType.RTCMembershipStable`。
const kRtcMemberEventType = 'm.rtc.member';

/// 旧い unstable 名。js-sdk では deprecated だが、受信だけは受け付ける。
const kRtcMemberUnstableEventType = 'org.matrix.msc4143.rtc.member';

/// 通話アプリケーションの識別子。
const kCallApplication = 'm.call';

/// ルーム全体の通話のスロット ID（js-sdk の INFO_SLOT_ID_LEGACY_CASE）。
/// state event では `call_id: ""` として送るが、内部では `ROOM` として扱う。
const kRoomCallId = 'ROOM';

/// `expires` が無いメンバーシップの有効期間（js-sdk の DEFAULT_EXPIRE_DURATION = 4 時間）。
const kDefaultExpireDurationMs = 1000 * 60 * 60 * 4;

/// sticky event の有効期間（js-sdk の MEMBERSHIP_STICKY_DURATION_MS = 60 分）。
const kStickyDurationMs = 60 * 60 * 1000;

/// LiveKit のトランスポート種別（js-sdk の LivekitTransport.ts）。
const kLivekitTransportType = 'm.livekit';
const kLegacyLivekitTransportType = 'livekit';

/// Sable 互換: ライブ配信中（画面共有・カメラ配信）フラグ。
const kSableScreenSharingField = 'org.sable.screen_sharing';

/// Sable 互換: スピーカーミュートフラグ。
const kSableDeafenedField = 'org.sable.deafened';

/// Sardry 独自: マイクミュートフラグ。
const kSardryMutedField = 'com.tomadoi.app.sardry.muted';

/// メンバーシップに載せる音声・配信状態フラグ（未参加ルーム表示用）。
@immutable
class RtcVoiceMemberFlags {
  const RtcVoiceMemberFlags({
    this.isMuted = false,
    this.isDeafened = false,
    this.isStreaming = false,
  });

  final bool isMuted;
  final bool isDeafened;
  final bool isStreaming;

  /// false のキーは省略する（Sable の規約と同じ）。
  Map<String, Object?> toApplicationData() => {
    if (isMuted) kSardryMutedField: true,
    if (isDeafened) kSableDeafenedField: true,
    if (isStreaming) kSableScreenSharingField: true,
  };

  @override
  bool operator ==(Object other) =>
      other is RtcVoiceMemberFlags &&
      other.isMuted == isMuted &&
      other.isDeafened == isDeafened &&
      other.isStreaming == isStreaming;

  @override
  int get hashCode => Object.hash(isMuted, isDeafened, isStreaming);
}

/// メンバーシップの元になったイベントの形式。
enum RtcMembershipKind {
  /// `org.matrix.msc3401.call.member` のデバイスごとの content（現行の従来方式）。
  session,

  /// `org.matrix.msc3401.call.member` の `memberships: [...]` 配列（廃止済みの旧形式）。
  legacyArray,

  /// `m.rtc.member`（sticky event 方式）。
  rtc,
}

/// MatrixRTC のトランスポート（js-sdk の `Transport`）。
///
/// 未知のキーも保持したまま往復できるように、元の JSON をそのまま持つ。
@immutable
class RtcTransport {
  RtcTransport(Map<String, Object?> json) : json = Map.unmodifiable(json);

  /// lk-jwt-service を使う従来の LiveKit トランスポート。
  factory RtcTransport.livekit({
    required String livekitServiceUrl,
    String? livekitAlias,
  }) => RtcTransport({
    'type': kLegacyLivekitTransportType,
    'livekit_service_url': livekitServiceUrl,
    'livekit_alias': ?livekitAlias,
  });

  final Map<String, Object?> json;

  String? get type => json['type'] is String ? json['type'] as String : null;

  /// lk-jwt-service のベース URL（OpenID フローで JWT を取得する）。
  String? get livekitServiceUrl => json['livekit_service_url'] is String
      ? json['livekit_service_url'] as String
      : null;

  /// SFU の WebSocket URL（MSC4195 の CS API フロー）。
  String? get url => json['url'] is String ? json['url'] as String : null;

  /// MSC4195 の `server_name`（CS API フローの `get_token` に渡す）。
  String? get serverName =>
      json['server_name'] is String ? json['server_name'] as String : null;

  /// 旧い Element Call が使っていた LiveKit ルーム名（現行は未使用）。
  String? get livekitAlias =>
      json['livekit_alias'] is String ? json['livekit_alias'] as String : null;

  /// 同じ SFU への重複接続を避けるための正規化キー。LiveKit でなければ null。
  String? get endpointKey {
    if (!isLivekit) return null;
    final svc = livekitServiceUrl;
    if (svc != null) {
      final norm = trimTrailingSlash(svc);
      if (norm.isNotEmpty) return 'service:$norm';
    }
    final u = url;
    if (u != null) {
      final norm = trimTrailingSlash(u);
      if (norm.isNotEmpty) return 'url:$norm';
    }
    return null;
  }

  /// このトランスポートが指し得る正規化キー集合（`service:` と `url:` の両方）。
  Set<String> get endpointKeys {
    if (!isLivekit) return const {};
    final keys = <String>{};
    final svc = livekitServiceUrl;
    if (svc != null) {
      final norm = trimTrailingSlash(svc);
      if (norm.isNotEmpty) keys.add('service:$norm');
    }
    final u = url;
    if (u != null) {
      final norm = trimTrailingSlash(u);
      if (norm.isNotEmpty) keys.add('url:$norm');
    }
    return keys;
  }

  /// js-sdk の isUnstableLivekitTransport と同じ判定。
  bool get isLivekit {
    final t = type;
    if (t != kLivekitTransportType && t != kLegacyLivekitTransportType) {
      return false;
    }
    if (!json.containsKey('url') && !json.containsKey('livekit_service_url')) {
      return false;
    }
    if (json.containsKey('url') && url == null) return false;
    if (json.containsKey('livekit_service_url') && livekitServiceUrl == null) {
      return false;
    }
    if (json.containsKey('server_name') &&
        (json['server_name'] is! String || !json.containsKey('url'))) {
      return false;
    }
    return true;
  }

  RtcTransport copyWithType(String newType) =>
      RtcTransport({...json, 'type': newType});

  @override
  bool operator ==(Object other) =>
      other is RtcTransport && deepEquals(other.json, json);

  @override
  int get hashCode => Object.hashAll(json.keys);

  @override
  String toString() => 'RtcTransport($json)';
}

/// js-sdk の selectLivekitTransport: `m.livekit` を優先し、なければ `livekit`。
RtcTransport? selectLivekitTransport(Iterable<RtcTransport> transports) {
  final lk = transports.where((t) => t.isLivekit).toList();
  for (final t in lk) {
    if (t.type == kLivekitTransportType) return t;
  }
  return lk.isEmpty ? null : lk.first;
}

/// 1 人（1 デバイス）の通話メンバーシップ。
@immutable
class RtcCallMembership {
  const RtcCallMembership({
    required this.kind,
    required this.userId,
    required this.deviceId,
    required this.application,
    required this.callId,
    required this.eventTs,
    required this.content,
    this.roomId,
    this.eventId,
    this.stateKey,
    this.createdTsField,
    this.expires,
    this.expiresTs,
    this.transports = const [],
    this.membershipIdField,
    this.scope,
    this.callIntent,
    this.isMuted = false,
    this.isDeafened = false,
    this.isStreaming = false,
  });

  final RtcMembershipKind kind;
  final String userId;
  final String deviceId;
  final String? roomId;
  final String? eventId;
  final String? stateKey;

  /// `application`（例: `m.call`）。
  final String application;

  /// state event の `call_id`。ルーム全体の通話は `""`。
  /// m.rtc.member の場合は slot_id の `#` 以降。
  final String callId;

  /// イベントの origin_server_ts（ミリ秒）。
  final int eventTs;

  /// content の `created_ts`（あれば）。
  final int? createdTsField;

  /// content の `expires`（created_ts からの相対ミリ秒）。
  final int? expires;

  /// 旧形式の `expires_ts`（絶対時刻）。
  final int? expiresTs;

  /// `foci_preferred`（session）/ `foci_active`（旧形式）/ `transports.published`（rtc）。
  final List<RtcTransport> transports;

  /// `membershipID`（session）/ `member.id`（rtc）。
  final String? membershipIdField;
  final String? scope;

  /// `m.call.intent`（`audio` / `video`）または m.rtc.member の intent。
  final String? callIntent;

  /// マイクミュート（`com.tomadoi.app.sardry.muted`）。
  final bool isMuted;

  /// スピーカーミュート（`org.sable.deafened`）。
  final bool isDeafened;

  /// ライブ配信中（`org.sable.screen_sharing`。画面共有・カメラ配信）。
  final bool isStreaming;

  /// 元の content（旧形式の場合は配列の要素）。
  final Map<String, Object?> content;

  /// 同じ人の同じデバイスを指すキー（VoiceParticipant.key と同じ書式）。
  String get key => '$userId|$deviceId';

  /// js-sdk の CallMembership.memberId。
  /// session 形式で membershipID が無いときは `${sender}:${device_id}`。
  String get memberId => membershipIdField ?? '$userId:$deviceId';

  /// LiveKit の従来の参加者 ID（/sfu/get が割り当てる `<user_id>:<device_id>`）。
  String get legacyBackendIdentity => '$userId:$deviceId';

  /// js-sdk の slotId（`application#id`）。`m.call` の `""` は `ROOM` に読み替える。
  String get slotId {
    final id = (application == kCallApplication && callId.isEmpty)
        ? kRoomCallId
        : callId;
    return '$application#$id';
  }

  bool get isSticky => kind == RtcMembershipKind.rtc;

  /// 参加時刻。`created_ts` が無ければイベントの時刻。
  int get createdTs =>
      kind == RtcMembershipKind.rtc ? eventTs : (createdTsField ?? eventTs);

  /// 失効する絶対時刻（ミリ秒）。
  /// sticky event は送信から [kStickyDurationMs] で消える。
  int get absoluteExpiryTs {
    switch (kind) {
      case RtcMembershipKind.rtc:
        return eventTs + kStickyDurationMs;
      case RtcMembershipKind.legacyArray:
        if (expiresTs != null) return expiresTs!;
        return createdTs + (expires ?? kDefaultExpireDurationMs);
      case RtcMembershipKind.session:
        return createdTs + (expires ?? kDefaultExpireDurationMs);
    }
  }

  int msUntilExpiry(int nowMs) => absoluteExpiryTs - nowMs;

  /// js-sdk の isExpired（`getMsUntilExpiry() <= 0`）。
  bool isExpired(int nowMs) => msUntilExpiry(nowMs) <= 0;

  /// 媒体の送信に使うトランスポート（js-sdk の getTransport）。
  RtcTransport? get transport =>
      selectLivekitTransport(transports) ??
      (transports.isEmpty ? null : transports.first);

  /// この参加者が LiveKit で名乗り得る ID の一覧（js-sdk の backendIdentities）。
  ///
  /// - 従来方式（`/sfu/get`）: `<user_id>:<device_id>`
  /// - MSC4195 方式（`/get_token` / CS API）: ハッシュ化 ID
  /// 送信側がどちらのエンドポイントで接続していても復号鍵と参加者を紐付けられるよう、
  /// ハッシュ化 ID も常に候補に含める。
  List<String> get backendIdentities {
    final lk = transports.where((t) => t.isLivekit).toList();
    final ids = <String>[
      if (lk.any((t) => t.livekitServiceUrl != null) || lk.isEmpty)
        legacyBackendIdentity,
    ];
    final hashed = hashedBackendIdentity;
    if (!ids.contains(hashed)) ids.add(hashed);
    return ids;
  }

  /// MSC4195 の `/get_token` が割り当てるハッシュ化 ID。
  /// `unpaddedBase64(sha256(jsonEncode([userId, memberId])))`
  /// （js-sdk membershipData/rtc.ts の computeRtcIdentityRaw）。
  String get hashedBackendIdentity =>
      computeHashedBackendIdentity(userId, memberId);

  /// MSC4195 の `/get_token` が割り当てるハッシュ化 ID の入力。
  List<String> get hashedBackendIdentityInput => [userId, memberId];

  @override
  bool operator ==(Object other) =>
      other is RtcCallMembership &&
      other.kind == kind &&
      other.userId == userId &&
      other.stateKey == stateKey &&
      other.eventTs == eventTs &&
      deepEquals(other.content, content);

  @override
  int get hashCode => Object.hash(kind, userId, deviceId, stateKey, eventTs);

  @override
  String toString() =>
      'RtcCallMembership($userId/$deviceId $slotId kind=${kind.name})';
}

/// 退出済み（空の content、または m.rtc.member の membership: leave）か。
/// js-sdk membershipData/common.ts の isLeftMembershipContent。
bool isLeftMembershipContent(Map<String, Object?> content) {
  final member = content['member'];
  if (member is Map && member['membership'] == 'leave') return true;
  return content.isEmpty;
}

/// メンバーシップの解析に失敗したときの例外。
class RtcMembershipParseException implements Exception {
  RtcMembershipParseException(this.type, this.errors);
  final String type;
  final List<String> errors;
  @override
  String toString() =>
      'RtcMembershipParseException($type): ${errors.join(', ')}';
}
