// MatrixRTC のトランスポート（LiveKit SFU）の探索。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2015-2023 The Matrix.org Foundation C.I.C.
// Transport selection is based on Element Call
// (https://github.com/element-hq/element-call)
// sdk/src/matrixrtc/TransportAutoDiscovery.ts,
// Copyright 2026 Element Creations Ltd.,
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// (see NOTICE and LICENSE for the AGPL-3.0 text).
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.
//
// 1. `GET /_matrix/client/v1/rtc/transports`（MSC4143 stable。応答は `transports`）
// 2. `GET /_matrix/client/unstable/org.matrix.msc4143/rtc/transports`（応答は `rtc_transports`）
// 3. `/.well-known/matrix/client` の `org.matrix.msc4143.rtc_foci`
//
// 移植元（Apache-2.0）: matrix-js-sdk src/client.ts の getRTCTransports。
// 選び方は Element Call sdk/src/matrixrtc/TransportAutoDiscovery.ts を参考にした
// （好みの型の順に最初の 1 件を選ぶ）。well-known へのフォールバックは
// 旧い Element Call の挙動（現行 EC はホスト側の設定にフォールバックする）。
//
// Flutter に依存しない純粋な Dart。

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'call_membership.dart';

/// well-known で LiveKit の設定を探すキー。
const kWellKnownRtcFociKey = 'org.matrix.msc4143.rtc_foci';

class RtcTransportDiscoveryException implements Exception {
  RtcTransportDiscoveryException(
    this.message, {
    this.code = RtcTransportDiscoveryErrorCode.noLivekitTransport,
    this.detail,
  });
  final String message;
  final RtcTransportDiscoveryErrorCode code;
  final String? detail;
  @override
  String toString() => 'RtcTransportDiscoveryException: $message';
}

/// [RtcTransportDiscoveryException] の失敗理由（UI 側で文言に変換する）。
enum RtcTransportDiscoveryErrorCode { noLivekitTransport }

/// トランスポートの探索結果。
class RtcTransportDiscoveryResult {
  const RtcTransportDiscoveryResult(this.transports, this.source);

  /// サーバーが広告している順のトランスポート。
  final List<RtcTransport> transports;

  /// どこから見つけたか（ログ・デバッグ用）。
  final RtcTransportSource source;

  bool get isEmpty => transports.isEmpty;
}

enum RtcTransportSource { stableEndpoint, unstableEndpoint, wellKnown, none }

class RtcTransportDiscovery {
  RtcTransportDiscovery({
    required this.homeserver,
    required this.accessToken,
    required this.serverName,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null;

  /// ホームサーバーのベース URL（例: https://matrix-client.matrix.org）。
  final Uri homeserver;

  /// アクセストークン（`/rtc/transports` は認証が必要）。
  final String? Function() accessToken;

  /// ユーザー ID のドメイン部分（well-known の取得先）。
  final String serverName;

  final Duration timeout;
  final http.Client _http;
  final bool _ownsHttp;

  /// 好みの型の順（js-sdk の LIVEKIT_TRANSPORT_TYPE / LEGACY_LIVEKIT_TRANSPORT_TYPE）。
  /// このクライアントは lk-jwt-service（OpenID フロー）を使うので、
  /// `livekit_service_url` を持つものを最優先にする。
  static bool _usable(RtcTransport t) => t.isLivekit;

  /// すべての情報源を順に試し、最初に LiveKit トランスポートが見つかったものを返す。
  Future<RtcTransportDiscoveryResult> discover() async {
    final stable = await _tryEndpoint(
      homeserver.resolve('_matrix/client/v1/rtc/transports'),
      'transports',
    );
    if (stable != null && stable.any(_usable)) {
      return RtcTransportDiscoveryResult(
        stable,
        RtcTransportSource.stableEndpoint,
      );
    }
    final unstable = await _tryEndpoint(
      homeserver.resolve(
        '_matrix/client/unstable/org.matrix.msc4143/rtc/transports',
      ),
      'rtc_transports',
    );
    if (unstable != null && unstable.any(_usable)) {
      return RtcTransportDiscoveryResult(
        unstable,
        RtcTransportSource.unstableEndpoint,
      );
    }
    final wk = await _tryWellKnown();
    if (wk != null && wk.any(_usable)) {
      return RtcTransportDiscoveryResult(wk, RtcTransportSource.wellKnown);
    }
    return const RtcTransportDiscoveryResult([], RtcTransportSource.none);
  }

  /// 自分がメディアを送信するトランスポートを 1 件選ぶ。
  ///
  /// `livekit_service_url` を持つもの（OpenID フローで JWT を取れるもの）を優先し、
  /// なければ `url` だけのもの（MSC4195 の CS API フロー）を返す。
  Future<RtcTransport> discoverPreferredLivekit() async {
    final result = await discover();
    final lk = result.transports.where((t) => t.isLivekit).toList();
    final withService = lk.where((t) => t.livekitServiceUrl != null);
    if (withService.isNotEmpty) return withService.first;
    if (lk.isNotEmpty) return lk.first;
    throw RtcTransportDiscoveryException('ホームサーバーが LiveKit トランスポートを広告していません');
  }

  Future<List<RtcTransport>?> _tryEndpoint(Uri uri, String key) async {
    try {
      final token = accessToken();
      final res = await _http
          .get(
            uri,
            headers: {
              if (token != null) 'authorization': 'Bearer $token',
              'accept': 'application/json',
            },
          )
          .timeout(timeout);
      if (res.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      if (json is! Map) return null;
      return _parseList(
        json[key] ?? json['transports'] ?? json['rtc_transports'],
      );
    } on Object {
      // 404 / M_UNRECOGNIZED / ネットワークエラーは「未対応」とみなして次を試す。
      return null;
    }
  }

  Future<List<RtcTransport>?> _tryWellKnown() async {
    try {
      final uri = Uri.https(serverName, '/.well-known/matrix/client');
      final res = await _http
          .get(uri, headers: {'accept': 'application/json'})
          .timeout(timeout);
      if (res.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      if (json is! Map) return null;
      return _parseList(json[kWellKnownRtcFociKey]);
    } on Object {
      return null;
    }
  }

  static List<RtcTransport>? _parseList(Object? raw) {
    if (raw is! List) return null;
    return [
      for (final t in raw)
        if (t is Map && t['type'] is String)
          RtcTransport(t.cast<String, Object?>()),
    ];
  }

  void close() {
    if (_ownsHttp) _http.close();
  }
}
