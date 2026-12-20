// transport_discovery.dart のテスト（モック HTTP）。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sardry/features/voice/rtc/transport_discovery.dart';

const livekit = {
  'type': 'livekit',
  'livekit_service_url': 'https://livekit-jwt.call.matrix.org',
};

void main() {
  late List<String> requested;

  RtcTransportDiscovery discovery(http.Response Function(http.Request) h) {
    requested = [];
    return RtcTransportDiscovery(
      homeserver: Uri.parse('https://matrix-client.matrix.org/'),
      accessToken: () => 'tok',
      serverName: 'matrix.org',
      httpClient: MockClient((req) async {
        requested.add('${req.url.host}${req.url.path}');
        return h(req);
      }),
    );
  }

  test('stable の /v1/rtc/transports を使う（認証付き）', () async {
    final d = discovery((req) {
      expect(req.headers['authorization'], 'Bearer tok');
      return http.Response(
        jsonEncode({
          'transports': [
            {'type': 'other'},
            livekit,
          ],
        }),
        200,
      );
    });
    final r = await d.discover();
    expect(r.source, RtcTransportSource.stableEndpoint);
    expect(r.transports, hasLength(2));
    final t = await d.discoverPreferredLivekit();
    expect(t.livekitServiceUrl, 'https://livekit-jwt.call.matrix.org');
    expect(
      requested.first,
      'matrix-client.matrix.org/_matrix/client/v1/rtc/transports',
    );
  });

  test('stable が 404 なら unstable（rtc_transports）', () async {
    final d = discovery((req) {
      if (req.url.path.contains('/v1/')) {
        return http.Response(jsonEncode({'errcode': 'M_UNRECOGNIZED'}), 404);
      }
      return http.Response(
        jsonEncode({
          'rtc_transports': [livekit],
        }),
        200,
      );
    });
    final r = await d.discover();
    expect(r.source, RtcTransportSource.unstableEndpoint);
    expect(
      requested.last,
      'matrix-client.matrix.org/_matrix/client/unstable/org.matrix.msc4143/rtc/transports',
    );
  });

  test('どちらも使えなければ well-known の rtc_foci', () async {
    final d = discovery((req) {
      if (req.url.path == '/.well-known/matrix/client') {
        expect(req.url.host, 'matrix.org');
        return http.Response(
          jsonEncode({
            'm.homeserver': {'base_url': 'https://matrix-client.matrix.org'},
            'org.matrix.msc4143.rtc_foci': [livekit],
          }),
          200,
        );
      }
      return http.Response('', 401);
    });
    final r = await d.discover();
    expect(r.source, RtcTransportSource.wellKnown);
    expect(
      r.transports.single.livekitServiceUrl,
      livekit['livekit_service_url'],
    );
  });

  test('LiveKit を含まない応答は次の情報源を試す', () async {
    final d = discovery((req) {
      if (req.url.path.contains('/v1/')) {
        return http.Response(
          jsonEncode({
            'transports': [
              {'type': 'other'},
            ],
          }),
          200,
        );
      }
      if (req.url.path.contains('unstable')) return http.Response('x', 500);
      return http.Response(
        jsonEncode({
          'org.matrix.msc4143.rtc_foci': [livekit],
        }),
        200,
      );
    });
    expect((await d.discover()).source, RtcTransportSource.wellKnown);
  });

  test('url だけのトランスポート（m.livekit）も選べる', () async {
    final d = discovery(
      (req) => http.Response(
        jsonEncode({
          'transports': [
            {'type': 'm.livekit', 'url': 'wss://sfu.example'},
          ],
        }),
        200,
      ),
    );
    final t = await d.discoverPreferredLivekit();
    expect(t.url, 'wss://sfu.example');
    expect(t.livekitServiceUrl, isNull);
  });

  test('何も見つからなければ例外', () async {
    final d = discovery((req) => http.Response('', 404));
    expect((await d.discover()).isEmpty, isTrue);
    await expectLater(
      d.discoverPreferredLivekit(),
      throwsA(
        isA<RtcTransportDiscoveryException>().having(
          (e) => e.code,
          'code',
          RtcTransportDiscoveryErrorCode.noLivekitTransport,
        ),
      ),
    );
  });
}
