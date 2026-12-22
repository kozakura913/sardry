// MatrixRTC のメンバーシップの解析（state event / sticky event）。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2023-2026 The Matrix.org Foundation C.I.C.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.

import 'call_membership_models.dart';

/// 1 件のイベントからメンバーシップを取り出す。
///
/// - 退出済み・不正な content・未知の型は空リストを返す（例外は投げない）。
///   不正な理由を知りたいときは [parseRtcMembershipsStrict] を使う。
/// - 旧形式の配列は要素ごとに 1 件ずつ返す。
/// - 読み取りは state_key の書式に依存せず、content と sender で判定する。
List<RtcCallMembership> parseRtcMemberships({
  required String type,
  required Map<String, Object?> content,
  required String sender,
  required int originServerTs,
  String? stateKey,
  String? eventId,
  String? roomId,
}) {
  try {
    return parseRtcMembershipsStrict(
      type: type,
      content: content,
      sender: sender,
      originServerTs: originServerTs,
      stateKey: stateKey,
      eventId: eventId,
      roomId: roomId,
    );
  } on RtcMembershipParseException {
    return const [];
  }
}

/// [parseRtcMemberships] と同じだが、不正な content は例外にする。
/// 退出済みの content は空リスト。
List<RtcCallMembership> parseRtcMembershipsStrict({
  required String type,
  required Map<String, Object?> content,
  required String sender,
  required int originServerTs,
  String? stateKey,
  String? eventId,
  String? roomId,
}) {
  if (isLeftMembershipContent(content)) return const [];
  if (type == kCallMemberEventType) {
    final memberships = content['memberships'];
    // MatrixRTCSession.ts の quickFilterNonRelevantContents と同じく、
    // `memberships` だけを持つものを旧形式とみなす。
    if (memberships is List && !content.containsKey('application')) {
      return _parseLegacyArray(
        memberships,
        sender: sender,
        originServerTs: originServerTs,
        stateKey: stateKey,
        eventId: eventId,
        roomId: roomId,
      );
    }
    return [
      _parseSession(
        content,
        sender: sender,
        originServerTs: originServerTs,
        stateKey: stateKey,
        eventId: eventId,
        roomId: roomId,
      ),
    ];
  }
  if (type == kRtcMemberEventType || type == kRtcMemberUnstableEventType) {
    return [
      _parseRtc(
        content,
        sender: sender,
        originServerTs: originServerTs,
        stateKey: stateKey,
        eventId: eventId,
        roomId: roomId,
      ),
    ];
  }
  throw RtcMembershipParseException(type, ['unknown membership event type']);
}

List<RtcTransport> _parseTransports(
  Object? raw,
  List<String> errors,
  String n,
) {
  if (raw == null) return const [];
  if (raw is! List) {
    errors.add('$n must be an array of transport objects');
    return const [];
  }
  final out = <RtcTransport>[];
  for (final t in raw) {
    if (t is Map && t['type'] is String) {
      out.add(RtcTransport(t.cast<String, Object?>()));
    } else {
      errors.add('$n must be an array of transport objects');
      return const [];
    }
  }
  return out;
}

int? _int(Object? v) => v is int ? v : (v is num ? v.toInt() : null);

bool _boolFlag(Map<String, Object?> data, String key) => data[key] == true;

/// membershipData/session.ts の checkSessionsMembershipData。
RtcCallMembership _parseSession(
  Map<String, Object?> data, {
  required String sender,
  required int originServerTs,
  String? stateKey,
  String? eventId,
  String? roomId,
}) {
  final errors = <String>[];
  if (data['device_id'] is! String) errors.add('device_id must be string');
  if (data['call_id'] is! String) errors.add('call_id must be string');
  if (data['application'] is! String) {
    errors.add('application must be a string');
  }
  final focusActive = data['focus_active'];
  if (focusActive is! Map || focusActive['type'] is! String) {
    errors.add('focus_active.type must be a string');
  }
  final transports = _parseTransports(
    data['foci_preferred'],
    errors,
    'foci_preferred',
  );
  if (data['created_ts'] != null && data['created_ts'] is! num) {
    errors.add('created_ts must be number');
  }
  if (data['scope'] != null && data['scope'] is! String) {
    errors.add('scope must be string');
  }
  if (data['expires'] != null && data['expires'] is! num) {
    errors.add('expires must be number');
  }
  if (errors.isNotEmpty) {
    throw RtcMembershipParseException('SessionMembership', errors);
  }
  return RtcCallMembership(
    kind: RtcMembershipKind.session,
    userId: sender,
    deviceId: data['device_id']! as String,
    application: data['application']! as String,
    callId: data['call_id']! as String,
    eventTs: originServerTs,
    content: Map.unmodifiable(data),
    roomId: roomId,
    eventId: eventId,
    stateKey: stateKey,
    createdTsField: _int(data['created_ts']),
    expires: _int(data['expires']),
    transports: List.unmodifiable(transports),
    membershipIdField: data['membershipID'] is String
        ? data['membershipID'] as String
        : null,
    scope: data['scope'] as String?,
    callIntent: data['m.call.intent'] is String
        ? data['m.call.intent'] as String
        : null,
    isMuted: _boolFlag(data, kSardryMutedField),
    isDeafened: _boolFlag(data, kSableDeafenedField),
    isStreaming: _boolFlag(data, kSableScreenSharingField),
  );
}

/// js-sdk v34 CallMembership.ts の checkCallMembershipDataLegacy。
List<RtcCallMembership> _parseLegacyArray(
  List<Object?> memberships, {
  required String sender,
  required int originServerTs,
  String? stateKey,
  String? eventId,
  String? roomId,
}) {
  final out = <RtcCallMembership>[];
  for (final raw in memberships) {
    if (raw is! Map) continue;
    final data = raw.cast<String, Object?>();
    final errors = <String>[];
    if (!data.containsKey('expires') && !data.containsKey('expires_ts')) {
      errors.add('expires_ts or expires must be present');
    }
    if (data.containsKey('expires') && data['expires'] is! num) {
      errors.add('expires must be numeric');
    }
    if (data.containsKey('expires_ts') && data['expires_ts'] is! num) {
      errors.add('expires_ts must be numeric');
    }
    if (data['device_id'] is! String) errors.add('device_id must be string');
    if (data['call_id'] is! String) errors.add('call_id must be string');
    if (data['application'] is! String) {
      errors.add('application must be a string');
    }
    if (data['membershipID'] is! String) {
      errors.add('membershipID must be a string');
    }
    final transports = _parseTransports(
      data['foci_active'],
      errors,
      'foci_active',
    );
    if (errors.isNotEmpty) continue; // 1 件の不正で全体を捨てない。
    out.add(
      RtcCallMembership(
        kind: RtcMembershipKind.legacyArray,
        userId: sender,
        deviceId: data['device_id']! as String,
        application: data['application']! as String,
        callId: data['call_id']! as String,
        eventTs: originServerTs,
        content: Map.unmodifiable(data),
        roomId: roomId,
        eventId: eventId,
        stateKey: stateKey,
        createdTsField: _int(data['created_ts']),
        expires: _int(data['expires']),
        expiresTs: _int(data['expires_ts']),
        transports: List.unmodifiable(transports),
        membershipIdField: data['membershipID'] as String?,
        scope: data['scope'] is String ? data['scope'] as String : null,
        isMuted: _boolFlag(data, kSardryMutedField),
        isDeafened: _boolFlag(data, kSableDeafenedField),
        isStreaming: _boolFlag(data, kSableScreenSharingField),
      ),
    );
  }
  return out;
}

final _mxidPattern = RegExp(r'^@[^:\s]+:\S+$');

/// membershipData/rtc.ts の checkRtcMembershipData。
RtcCallMembership _parseRtc(
  Map<String, Object?> data, {
  required String sender,
  required int originServerTs,
  String? stateKey,
  String? eventId,
  String? roomId,
}) {
  final errors = <String>[];
  final application = data['application'];
  final appType = application is Map ? application['type'] : null;
  final slotId = data['slot_id'];
  String? callId;
  if (slotId is! String) {
    errors.add('slot_id must be string');
  } else if (!slotId.startsWith('$appType#')) {
    errors.add('slot_id must start with $appType#');
  } else {
    final parts = slotId.split('#');
    if (parts.length != 2) {
      errors.add('slot_id was badly formed');
    } else {
      callId = parts[1];
    }
  }
  final member = data['member'];
  if (member is! Map) {
    errors.add('member must be an object');
  } else {
    final uid = member['user_id'];
    if (uid is! String) {
      errors.add('member.user_id must be string');
    } else if (!_mxidPattern.hasMatch(uid)) {
      errors.add('member.user_id must be a valid mxid');
    } else if (uid != sender) {
      errors.add('member.user_id must match the sender');
    }
    if (member['device_id'] is! String) {
      errors.add('member.device_id must be string');
    }
    if (member['id'] is! String) errors.add('member.id must be string');
    if (member['membership'] != 'join') {
      errors.add('member.membership must be join');
    }
  }
  if (application is! Map) {
    errors.add('application must be an object');
  } else if (appType is! String) {
    errors.add('application.type must be a string');
  } else if (appType.contains('#')) {
    errors.add('application.type must not include "#"');
  }
  final transportsObj = data['transports'];
  var transports = const <RtcTransport>[];
  if (transportsObj is! Map || transportsObj['published'] is! List) {
    errors.add('transports.published must be an array');
  } else {
    transports = _parseTransports(
      transportsObj['published'],
      errors,
      'transports.published',
    );
    final canSub = transportsObj['can_subscribe'];
    if (canSub is! List || !canSub.every((e) => e is String)) {
      errors.add('transports.can_subscribe must be an array of strings');
    }
  }
  final sticky = data['sticky_key'] ?? data['msc4354_sticky_key'];
  if (sticky == null) {
    errors.add('sticky_key or msc4354_sticky_key must be a defined');
  } else if (sticky is! String) {
    errors.add('sticky_key must be a string');
  }
  if (errors.isNotEmpty) {
    throw RtcMembershipParseException('RtcMembership', errors);
  }
  final m = (member! as Map).cast<String, Object?>();
  final app = (application! as Map).cast<String, Object?>();
  final intent = app['intent'] ?? app['m.call.intent'];
  return RtcCallMembership(
    kind: RtcMembershipKind.rtc,
    userId: sender,
    deviceId: m['device_id']! as String,
    application: appType! as String,
    callId: callId!,
    eventTs: originServerTs,
    content: Map.unmodifiable(data),
    roomId: roomId,
    eventId: eventId,
    stateKey: stateKey,
    transports: List.unmodifiable(transports),
    membershipIdField: m['id'] as String?,
    callIntent: intent is String ? intent : null,
    isMuted: _boolFlag(data, kSardryMutedField),
    isDeafened: _boolFlag(data, kSableDeafenedField),
    isStreaming: _boolFlag(data, kSableScreenSharingField),
  );
}
