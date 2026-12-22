// MatrixRTC の Multi-SFU サブスクライバ選択。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2023-2026 The Matrix.org Foundation C.I.C.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.

import 'package:meta/meta.dart';

import 'call_membership_json.dart';
import 'call_membership_models.dart';

/// Multi-SFU でサブスクライブ接続するリモート SFU の情報。
@immutable
class RtcSubscriberTarget {
  const RtcSubscriberTarget({
    required this.key,
    required this.transports,
    this.ownerServerName,
  });

  /// 重複接続を防ぐための正規化キー（[RtcTransport.endpointKey]）。
  final String key;

  /// 試す順の LiveKit トランスポート（優先トランスポート＋同一メンバーが広告する代替）。
  final List<RtcTransport> transports;

  /// メンバーシップ送信者のホームサーバー名（MSC4195 `get_token` の `server_name` 用）。
  final String? ownerServerName;
}

/// Matrix ユーザー ID（`@localpart:server_name`）からサーバー名を取り出す。
String? extractMatrixServerName(String userId) {
  final i = userId.indexOf(':');
  if (!userId.startsWith('@') || i <= 1 || i + 1 >= userId.length) return null;
  return userId.substring(i + 1);
}

/// LiveKit SFU の WebSocket URL から正規化キー（`url:...`）を作る。空なら null。
String? livekitUrlEndpointKey(String? url) {
  if (url == null) return null;
  final norm = trimTrailingSlash(url);
  return norm.isEmpty ? null : 'url:$norm';
}

/// Multi-SFU で追加のサブスクライブ接続が必要なリモート SFU を抽出する。
///
/// 自分自身のメンバーシップと、自分の送信先 SFU（[ownTransportKeys]）と同じ SFU は
/// 除外し、同じ SFU を使う複数参加者は 1 件にまとめる。
/// 各ターゲットにはメンバーシップ送信者のサーバー名（[RtcSubscriberTarget.ownerServerName]）と
/// 代替トランスポート（例: CS API 失敗時の `livekit_service_url` フォールバック）を保持する。
Map<String, RtcSubscriberTarget> selectSubscriberTransports({
  required Iterable<RtcCallMembership> memberships,
  required String ownUserId,
  required String ownDeviceId,
  required Set<String> ownTransportKeys,
}) {
  final result = <String, RtcSubscriberTarget>{};
  for (final m in memberships) {
    if (m.userId == ownUserId && m.deviceId == ownDeviceId) continue;
    final lk = m.transports.where((t) => t.isLivekit).toList();
    if (lk.isEmpty) continue;
    // いずれかのトランスポートが自分の送信先 SFU と一致する場合は重複接続しない。
    if (ownTransportKeys.isNotEmpty &&
        lk.any((t) => t.endpointKeys.any(ownTransportKeys.contains))) {
      continue;
    }
    final primary = selectLivekitTransport(lk);
    final key = primary?.endpointKey;
    if (primary == null || key == null) continue;
    final ordered = <RtcTransport>[
      primary,
      for (final t in lk)
        if (t != primary) t,
    ];
    final explicitServer = primary.serverName;
    final inferredServer = explicitServer ?? extractMatrixServerName(m.userId);
    final existing = result[key];
    if (existing == null) {
      result[key] = RtcSubscriberTarget(
        key: key,
        transports: List.unmodifiable(ordered),
        ownerServerName: inferredServer,
      );
    } else {
      final merged = List<RtcTransport>.of(existing.transports);
      for (final t in ordered) {
        if (!merged.contains(t)) merged.add(t);
      }
      // 明示的な server_name を持つ後続メンバーがあればそれを優先して補完する。
      final nextServer =
          explicitServer ?? existing.ownerServerName ?? inferredServer;
      result[key] = RtcSubscriberTarget(
        key: key,
        transports: List.unmodifiable(merged),
        ownerServerName: nextServer,
      );
    }
  }
  return result;
}
