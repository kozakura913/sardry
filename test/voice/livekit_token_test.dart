// livekit_token.dart のテスト（モック HTTP）。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sardry/features/voice/rtc/livekit_token.dart';

String fakeJwt({
  String sub = '@alice:matrix.org:ABCDEF',
  String room = 'lkroom',
}) {
  String part(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({
    'sub': sub,
    'video': {'room': room, 'canPublish': true},
  })}.signature';
}

const openId = RtcOpenIdToken(
  accessToken: 'oid-token',
  tokenType: 'Bearer',
  matrixServerName: 'matrix.org',
  expiresIn: 3600,
);

class Recorded {
  Recorded(this.path, this.body);
  final String path;
  final Map<String, Object?> body;
}

void main() {
  late List<Recorded> calls;
  late int openIdCalls;

  LivekitTokenProvider provider(
    http.Response Function(http.Request) handler, {
    List<LivekitTokenEndpoint>? order,
  }) {
    final client = MockClient((req) async {
      calls.add(
        Recorded(
          req.url.path,
          (jsonDecode(req.body) as Map).cast<String, Object?>(),
        ),
      );
      return handler(req);
    });
    return LivekitTokenProvider(
      openIdToken: () async {
        openIdCalls++;
        return openId;
      },
      httpClient: client,
      endpointOrder:
          order ??
          const [LivekitTokenEndpoint.getToken, LivekitTokenEndpoint.sfuGet],
      homeserver: Uri.parse('https://hs.example/'),
      accessToken: () => 'access',
    );
  }

  setUp(() {
    calls = [];
    openIdCalls = 0;
  });

  Future<LivekitSfuConfig> get(LivekitTokenProvider p) => p.getSfuConfig(
    serviceUrl: 'https://livekit-jwt.call.matrix.org/',
    roomId: '!room:matrix.org',
    userId: '@alice:matrix.org',
    deviceId: 'ABCDEF',
  );

  test('/get_token が成功すればそれを使う（MSC4195 の本文）', () async {
    final p = provider(
      (req) => http.Response(
        jsonEncode({'url': 'wss://sfu.example', 'jwt': fakeJwt(sub: 'hashed')}),
        200,
      ),
    );
    final cfg = await get(p);
    expect(cfg.endpoint, LivekitTokenEndpoint.getToken);
    expect(cfg.url, 'wss://sfu.example');
    expect(cfg.identity, 'hashed');
    expect(cfg.livekitRoom, 'lkroom');
    expect(calls.single.path, '/get_token');
    expect(calls.single.body, {
      'room_id': '!room:matrix.org',
      'slot_id': 'm.call#ROOM',
      'openid_token': openId.toJson(),
      'member': {
        'id': '@alice:matrix.org:ABCDEF',
        'claimed_user_id': '@alice:matrix.org',
        'claimed_device_id': 'ABCDEF',
      },
    });
  });

  test('/get_token が 404 なら /sfu/get に切り替える', () async {
    final p = provider((req) {
      if (req.url.path == '/get_token') {
        return http.Response('404 page not found', 404);
      }
      return http.Response(
        jsonEncode({'url': 'wss://sfu.example', 'jwt': fakeJwt()}),
        200,
      );
    });
    final cfg = await get(p);
    expect(cfg.endpoint, LivekitTokenEndpoint.sfuGet);
    expect(cfg.identity, '@alice:matrix.org:ABCDEF');
    expect(calls.map((c) => c.path), ['/get_token', '/sfu/get']);
    expect(calls.last.body, {
      'room': '!room:matrix.org',
      'openid_token': openId.toJson(),
      'device_id': 'ABCDEF',
    });
    // OpenID トークンは 1 回だけ取得する。
    expect(openIdCalls, 1);
  });

  test('/get_token が 500 でも /sfu/get に切り替える', () async {
    final p = provider((req) {
      if (req.url.path == '/get_token') return http.Response('oops', 500);
      return http.Response(
        jsonEncode({'url': 'wss://sfu.example', 'jwt': fakeJwt()}),
        200,
      );
    });
    expect((await get(p)).endpoint, LivekitTokenEndpoint.sfuGet);
  });

  test('応答に jwt が無ければ次を試す', () async {
    final p = provider((req) {
      if (req.url.path == '/get_token') {
        return http.Response(jsonEncode({'url': 'wss://x'}), 200);
      }
      return http.Response(
        jsonEncode({'url': 'wss://sfu.example', 'jwt': fakeJwt()}),
        200,
      );
    });
    expect((await get(p)).endpoint, LivekitTokenEndpoint.sfuGet);
  });

  test('両方失敗したら LivekitTokenException（最後のステータス）', () async {
    final p = provider((req) {
      if (req.url.path == '/get_token') return http.Response('nope', 404);
      return http.Response(
        jsonEncode({'errcode': 'M_UNKNOWN', 'error': 'boom'}),
        502,
      );
    });
    await expectLater(
      get(p),
      throwsA(
        isA<LivekitTokenException>()
            .having((e) => e.statusCode, 'statusCode', 502)
            .having((e) => e.errcode, 'errcode', 'M_UNKNOWN')
            .having((e) => e.code, 'code', LivekitTokenErrorCode.httpError)
            .having((e) => e.message, 'message', contains('/get_token')),
      ),
    );
    expect(calls, hasLength(2));
  });

  test('403（参加権限なし）なら切り替えずに失敗する', () async {
    final p = provider(
      (req) => http.Response(
        jsonEncode({'errcode': 'M_FORBIDDEN', 'error': 'not joined'}),
        403,
      ),
    );
    await expectLater(
      get(p),
      throwsA(
        isA<LivekitTokenException>().having(
          (e) => e.statusCode,
          'statusCode',
          403,
        ),
      ),
    );
    expect(calls, hasLength(1));
  });

  test('順番を指定できる（/sfu/get を先に使う）', () async {
    final p = provider(
      (req) => http.Response(
        jsonEncode({'url': 'wss://sfu.example', 'jwt': fakeJwt()}),
        200,
      ),
      order: const [LivekitTokenEndpoint.sfuGet, LivekitTokenEndpoint.getToken],
    );
    expect((await get(p)).endpoint, LivekitTokenEndpoint.sfuGet);
    expect(calls.single.path, '/sfu/get');
  });

  test('OpenID トークンの取得に失敗したら例外', () async {
    final p = LivekitTokenProvider(
      openIdToken: () async => throw Exception('no openid'),
      httpClient: MockClient((_) async => http.Response('', 200)),
    );
    await expectLater(
      get(p),
      throwsA(
        isA<LivekitTokenException>().having(
          (e) => e.code,
          'code',
          LivekitTokenErrorCode.openIdFailed,
        ),
      ),
    );
  });

  test('ネットワークエラーでも次のエンドポイントを試す', () async {
    var first = true;
    final p = LivekitTokenProvider(
      openIdToken: () async => openId,
      httpClient: MockClient((req) async {
        if (first) {
          first = false;
          throw http.ClientException('connection refused');
        }
        return http.Response(
          jsonEncode({'url': 'wss://sfu.example', 'jwt': fakeJwt()}),
          200,
        );
      }),
    );
    expect((await get(p)).endpoint, LivekitTokenEndpoint.sfuGet);
  });

  test(
    'CS API フロー（/_matrix/client/v1/rtc/livekit/get_token → unstable）',
    () async {
      final p = provider((req) {
        if (req.url.path.contains('/v1/')) {
          return http.Response(jsonEncode({'errcode': 'M_UNRECOGNIZED'}), 404);
        }
        expect(req.headers['authorization'], 'Bearer access');
        return http.Response(
          jsonEncode({'jwt': fakeJwt(sub: 'hashed-id')}),
          200,
        );
      });
      final cfg = await p.getSfuConfigViaHomeserver(
        sfuUrl: 'wss://sfu.example',
        roomId: '!room:matrix.org',
        memberId: 'mid',
        serverName: 'matrix.org',
      );
      expect(cfg.url, 'wss://sfu.example');
      expect(cfg.identity, 'hashed-id');
      expect(calls.map((c) => c.path), [
        '/_matrix/client/v1/rtc/livekit/get_token',
        '/_matrix/client/unstable/io.element.msc4195/rtc/livekit/get_token',
      ]);
      expect(calls.last.body, {
        'url': 'wss://sfu.example',
        'room_id': '!room:matrix.org',
        'slot_id': 'm.call#ROOM',
        'member_id': 'mid',
        'server_name': 'matrix.org',
      });
    },
  );

  test('JWT のペイロードを読める', () {
    final p = decodeJwtPayload(fakeJwt(sub: 'x', room: 'y'));
    expect(p['sub'], 'x');
    expect((p['video']! as Map)['room'], 'y');
    expect(() => decodeJwtPayload('garbage'), throwsFormatException);
  });
}
