// LiveKit SFU の JWT の取得。
//
// OpenID フロー（lk-jwt-service）:
//   1. `POST /_matrix/client/v3/user/{userId}/openid/request_token` で OpenID トークンを得る
//   2. lk-jwt-service に渡して `{url, jwt}` を受け取る
//      - `/get_token`（MSC4195。ID は sha256 でハッシュ化される）
//      - `/sfu/get`（旧。ID は `<user_id>:<device_id>`）
//
// CS API フロー（MSC4195、トランスポートが `url` だけを持つ場合）:
//   `POST /_matrix/client/v1/rtc/livekit/get_token`
//   （未対応なら `/_matrix/client/unstable/io.element.msc4195/rtc/livekit/get_token`）
//
// リクエスト本文は Element Call の
//   sdk/src/media-backend/livekit/auth/openID.ts（getLiveKitJWT / getLiveKitJWTLegacy）
//   sdk/src/media-backend/livekit/auth/csApi.ts
// と matrix-js-sdk src/matrixrtc/LivekitTransport.ts（LivekitGetTokenRequest）に合わせた。
//
// 参考にした実装とライセンス:
// - matrix-js-sdk src/matrixrtc/LivekitTransport.ts
//   Copyright 2025 New Vector Ltd.
//   Apache License 2.0（LICENSES/Apache-2.0.txt、帰属表示は NOTICE）
// - Element Call sdk/src/media-backend/livekit/auth/{openID,csApi}.ts
//   Copyright 2023, 2024 New Vector Ltd. (openID.ts)
//   Copyright 2026 Element Creations Ltd. (openID.ts, csApi.ts)
//   SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
//   （Element Call の LICENSE-AGPL-3.0 / LICENSE-COMMERCIAL。
//     AGPL-3.0 の全文は LICENSE、帰属表示は NOTICE）
//
// 注意（相互運用）: Element Call は「送信者（publisher）」としては `/sfu/get` を使う。
// 従来方式のメンバーシップ（`livekit_service_url` だけのトランスポート）を見た
// 他のクライアントは、LiveKit 上の参加者を `<user_id>:<device_id>` で探すため、
// `/get_token` のハッシュ化 ID で接続すると相手から自分のメディアが紐付かない。
// そのため [LivekitTokenProvider] は取得順を指定できるようにしてあり、
// VoiceController は `/sfu/get` → `/get_token` の順で使う。
//
// Flutter に依存しない純粋な Dart。

import 'dart:convert';

import 'package:http/http.dart' as http;

/// lk-jwt-service のエンドポイント。
enum LivekitTokenEndpoint {
  /// `/get_token`（MSC4195）。
  getToken,

  /// `/sfu/get`（旧）。
  sfuGet,
}

/// OpenID トークン（matrix SDK の OpenIdCredentials と同じ形）。
class RtcOpenIdToken {
  const RtcOpenIdToken({
    required this.accessToken,
    required this.tokenType,
    required this.matrixServerName,
    required this.expiresIn,
  });

  final String accessToken;
  final String tokenType;
  final String matrixServerName;
  final int expiresIn;

  Map<String, Object?> toJson() => {
    'access_token': accessToken,
    'token_type': tokenType,
    'matrix_server_name': matrixServerName,
    'expires_in': expiresIn,
  };
}

/// SFU への接続情報。
class LivekitSfuConfig {
  const LivekitSfuConfig({
    required this.url,
    required this.jwt,
    required this.identity,
    required this.livekitRoom,
    required this.endpoint,
  });

  /// SFU の WebSocket URL。
  final String url;
  final String jwt;

  /// JWT の `sub`（LiveKit 上の自分の参加者 ID）。
  final String identity;

  /// JWT の `video.room`（LiveKit のルーム名）。
  final String livekitRoom;

  /// どのエンドポイントで取得したか（CS API フローの場合は null）。
  final LivekitTokenEndpoint? endpoint;
}

/// [LivekitTokenException] の失敗理由（UI 側で文言に変換する）。
enum LivekitTokenErrorCode {
  /// OpenID トークンを取得できなかった。
  openIdFailed,

  /// JWT を取得できなかった。
  jwtUnavailable,

  /// ホームサーバーの URL が設定されていない。
  homeserverUrlMissing,

  /// サーバーの応答が想定の形式ではない。
  invalidResponse,

  /// サーバーへのリクエストに失敗した。
  requestFailed,

  /// 利用できるエンドポイントがなかった。
  endpointUnsupported,

  /// HTTP エラーが返った。
  httpError,
}

class LivekitTokenException implements Exception {
  LivekitTokenException(
    this.message, {
    this.code = LivekitTokenErrorCode.requestFailed,
    this.detail,
    this.statusCode,
    this.errcode,
  });
  final String message;
  final LivekitTokenErrorCode code;

  /// 診断用の補足（例外の文字列など）。ログ・デバッグ用で UI には出さない。
  final String? detail;
  final int? statusCode;
  final String? errcode;
  @override
  String toString() =>
      'LivekitTokenException($statusCode${errcode != null ? ' $errcode' : ''}): $message';
}

/// JWT のペイロードを（署名を検証せずに）読む。
/// Element Call の auth/types.ts の decodeSFUJWTPayload。
Map<String, Object?> decodeJwtPayload(String jwt) {
  final parts = jwt.split('.');
  if (parts.length < 2) {
    throw const FormatException('JWT の形式が不正です');
  }
  var p = parts[1].replaceAll('-', '+').replaceAll('_', '/');
  while (p.length % 4 != 0) {
    p += '=';
  }
  final decoded = jsonDecode(utf8.decode(base64.decode(p)));
  if (decoded is! Map) throw const FormatException('JWT のペイロードが不正です');
  return decoded.cast<String, Object?>();
}

class LivekitTokenProvider {
  LivekitTokenProvider({
    required this.openIdToken,
    http.Client? httpClient,
    this.endpointOrder = const [
      LivekitTokenEndpoint.getToken,
      LivekitTokenEndpoint.sfuGet,
    ],
    this.homeserver,
    this.accessToken,
    this.timeout = const Duration(seconds: 20),
  }) : assert(endpointOrder.isNotEmpty),
       _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null;

  /// OpenID トークンを取得する関数（本番では client.requestOpenIdToken）。
  final Future<RtcOpenIdToken> Function() openIdToken;

  /// 試すエンドポイントの順番。先頭が失敗したら次を試す。
  final List<LivekitTokenEndpoint> endpointOrder;

  /// CS API フロー（[getSfuConfigViaHomeserver]）で使う。
  final Uri? homeserver;
  final String? Function()? accessToken;

  final Duration timeout;
  final http.Client _http;
  final bool _ownsHttp;

  /// lk-jwt-service（[serviceUrl]）から JWT を取得する。
  ///
  /// [endpointOrder] の順にエンドポイントを試し、すべて失敗したら最後の
  /// エラーを [LivekitTokenException] として投げる。OpenID トークンは 1 回だけ取得する。
  Future<LivekitSfuConfig> getSfuConfig({
    required String serviceUrl,
    required String roomId,
    required String userId,
    required String deviceId,
    String? memberId,
    String slotId = 'm.call#ROOM',
  }) async {
    final RtcOpenIdToken token;
    try {
      token = await openIdToken();
    } on Object catch (e) {
      throw LivekitTokenException(
        'OpenID トークンの取得に失敗しました: $e',
        code: LivekitTokenErrorCode.openIdFailed,
        detail: '$e',
      );
    }
    final base = serviceUrl.endsWith('/')
        ? serviceUrl.substring(0, serviceUrl.length - 1)
        : serviceUrl;
    final errors = <LivekitTokenException>[];
    for (final endpoint in endpointOrder) {
      try {
        switch (endpoint) {
          case LivekitTokenEndpoint.getToken:
            return await _post(Uri.parse('$base/get_token'), {
              'room_id': roomId,
              'slot_id': slotId,
              'openid_token': token.toJson(),
              'member': {
                'id': memberId ?? '$userId:$deviceId',
                'claimed_user_id': userId,
                'claimed_device_id': deviceId,
              },
            }, endpoint);
          case LivekitTokenEndpoint.sfuGet:
            return await _post(Uri.parse('$base/sfu/get'), {
              // 旧エンドポイントは Matrix のルーム ID だけから LiveKit のルーム名を決める。
              'room': roomId,
              'openid_token': token.toJson(),
              'device_id': deviceId,
            }, endpoint);
        }
      } on LivekitTokenException catch (e) {
        errors.add(e);
        // 403（参加権限なし）はエンドポイントを変えても結果は同じなので打ち切る。
        if (e.statusCode == 403) break;
      }
    }
    final last = errors.isNotEmpty
        ? errors.last
        : LivekitTokenException(
            'JWT を取得できませんでした',
            code: LivekitTokenErrorCode.jwtUnavailable,
          );
    throw LivekitTokenException(
      errors.map((e) => e.message).join(' / '),
      code: last.code,
      detail: last.detail,
      statusCode: last.statusCode,
      errcode: last.errcode,
    );
  }

  /// MSC4195 の CS API フローで JWT を取得する（トランスポートが `url` を持つ場合）。
  Future<LivekitSfuConfig> getSfuConfigViaHomeserver({
    required String sfuUrl,
    required String roomId,
    required String memberId,
    String slotId = 'm.call#ROOM',
    String? serverName,
  }) async {
    final hs = homeserver;
    if (hs == null) {
      throw LivekitTokenException(
        'ホームサーバーの URL が設定されていません',
        code: LivekitTokenErrorCode.homeserverUrlMissing,
      );
    }
    final body = {
      'url': sfuUrl,
      'room_id': roomId,
      'slot_id': slotId,
      'member_id': memberId,
      'server_name': ?serverName,
    };
    LivekitTokenException? lastError;
    for (final path in const [
      '_matrix/client/v1/rtc/livekit/get_token',
      '_matrix/client/unstable/io.element.msc4195/rtc/livekit/get_token',
    ]) {
      try {
        final token = accessToken?.call();
        final res = await _http
            .post(
              hs.resolve(path),
              headers: {
                'content-type': 'application/json',
                if (token != null) 'authorization': 'Bearer $token',
              },
              body: jsonEncode(body),
            )
            .timeout(timeout);
        if (res.statusCode != 200) {
          lastError = _errorFrom(res, path);
          if (res.statusCode == 404) continue;
          throw lastError;
        }
        final json = jsonDecode(utf8.decode(res.bodyBytes));
        if (json is! Map || json['jwt'] is! String) {
          throw LivekitTokenException(
            'get_token の応答が不正です',
            code: LivekitTokenErrorCode.invalidResponse,
            detail: 'missing jwt',
          );
        }
        return _configFrom(sfuUrl, json['jwt']! as String, null);
      } on LivekitTokenException {
        rethrow;
      } on Object catch (e) {
        throw LivekitTokenException(
          'get_token の呼び出しに失敗しました: $e',
          code: LivekitTokenErrorCode.requestFailed,
          detail: '$e',
        );
      }
    }
    throw lastError ??
        LivekitTokenException(
          'get_token に対応していません',
          code: LivekitTokenErrorCode.endpointUnsupported,
        );
  }

  Future<LivekitSfuConfig> _post(
    Uri uri,
    Map<String, Object?> body,
    LivekitTokenEndpoint endpoint,
  ) async {
    final http.Response res;
    try {
      res = await _http
          .post(
            uri,
            headers: {'content-type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on Object catch (e) {
      throw LivekitTokenException(
        '${uri.path}: $e',
        code: LivekitTokenErrorCode.requestFailed,
        detail: '$e',
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _errorFrom(res, uri.path);
    }
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      throw LivekitTokenException(
        '${uri.path}: 応答が JSON ではありません',
        code: LivekitTokenErrorCode.invalidResponse,
        detail: 'not json',
      );
    }
    if (json is! Map || json['url'] is! String || json['jwt'] is! String) {
      throw LivekitTokenException(
        '${uri.path}: 応答に url / jwt がありません',
        code: LivekitTokenErrorCode.invalidResponse,
        detail: 'missing url/jwt',
      );
    }
    return _configFrom(
      json['url']! as String,
      json['jwt']! as String,
      endpoint,
    );
  }

  LivekitSfuConfig _configFrom(
    String url,
    String jwt,
    LivekitTokenEndpoint? endpoint,
  ) {
    Map<String, Object?> payload;
    try {
      payload = decodeJwtPayload(jwt);
    } on Object {
      payload = const {};
    }
    final video = payload['video'];
    return LivekitSfuConfig(
      url: url,
      jwt: jwt,
      identity: payload['sub'] is String ? payload['sub']! as String : '',
      livekitRoom: video is Map && video['room'] is String
          ? video['room'] as String
          : '',
      endpoint: endpoint,
    );
  }

  LivekitTokenException _errorFrom(http.Response res, String path) {
    String? errcode;
    var message = '$path: HTTP ${res.statusCode}';
    try {
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      if (json is Map) {
        if (json['errcode'] is String) errcode = json['errcode'] as String;
        if (json['error'] is String) message = '$message ${json['error']}';
      }
    } on Object {
      // 本文が JSON でなくても、ステータスコードだけで十分。
    }
    return LivekitTokenException(
      message,
      code: LivekitTokenErrorCode.httpError,
      detail: errcode,
      statusCode: res.statusCode,
      errcode: errcode,
    );
  }

  void close() {
    if (_ownsHttp) _http.close();
  }
}
