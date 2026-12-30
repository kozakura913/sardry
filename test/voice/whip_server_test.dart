// OBS を受け付ける WHIP サーバーのテスト。
//
// 認証、メソッド、Content-Type、ボディサイズ、同時セッション数、
// 待受けの開始と停止、待受けアドレス (127.0.0.1 / 0.0.0.0)、
// トークンをログへ出さないことを確かめる。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:sardry/features/voice/whip/whip_server.dart';

class _FakeSession implements WhipServerSession {
  _FakeSession(this.answerSdp);

  @override
  final String answerSdp;

  final Completer<void> _done = Completer<void>();

  int closeCalls = 0;

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> close() async {
    closeCalls++;
    if (!_done.isCompleted) _done.complete();
  }

  void endFromClient() {
    if (!_done.isCompleted) _done.complete();
  }
}

class _FakeFactory implements WhipSessionFactory {
  final List<String> offers = [];
  final List<_FakeSession> sessions = [];

  @override
  Future<WhipServerSession> create(String offerSdp) async {
    offers.add(offerSdp);
    final session = _FakeSession('v=0\r\nanswer\r\n');
    sessions.add(session);
    return session;
  }
}

class _ThrowingFactory implements WhipSessionFactory {
  _ThrowingFactory(this.error);

  final Object error;

  @override
  Future<WhipServerSession> create(String offerSdp) async => throw error;
}

const _token = 'Zm9vYmFyLWJhc2U2NGxpa2UtdG9rZW4';

class _Client {
  _Client._(this._http, this._port);

  static Future<_Client> connect(int port) async =>
      _Client._(HttpClient(), port);

  final HttpClient _http;
  final int _port;

  Future<HttpClientResponse> request(
    String method,
    String path, {
    String? token,
    String contentType = 'application/sdp',
    String body = 'v=0\r\noffer\r\n',
  }) async {
    final request = await _http.openUrl(
      method,
      Uri.parse('http://127.0.0.1:$_port$path'),
    );
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (body.isNotEmpty) {
      request.headers.contentType = ContentType.parse(contentType);
      request.write(body);
    }
    return request.close();
  }

  Future<void> close() async => _http.close(force: true);
}

Future<String> _bodyOf(HttpClientResponse response) =>
    response.transform(utf8.decoder).join();

void main() {
  WhipServer? server;
  _FakeFactory? factory;
  _Client? client;

  Future<_FakeFactory> startServer({
    WhipConfig config = const WhipConfig(port: 0, token: _token),
    WhipSessionFactory? whipFactory,
  }) async {
    final localFactory = _FakeFactory();
    final localServer = WhipServer(
      config: config,
      sessionFactory: whipFactory ?? localFactory,
    );
    await localServer.start();
    server = localServer;
    factory = localFactory;
    client = await _Client.connect(localServer.boundPort!);
    return localFactory;
  }

  tearDown(() async {
    await client?.close();
    client = null;
    await server?.stop();
    server = null;
    factory = null;
  });

  group('既定値', () {
    test('既定のポートは 15944', () {
      expect(kDefaultWhipPort, 15944);
    });
  });

  group('POST /whip', () {
    test('トークンが正しければ 201 と Location を返す', () async {
      await startServer();
      final response = await client!.request('POST', '/whip', token: _token);
      expect(response.statusCode, HttpStatus.created);
      expect(
        response.headers.value(HttpHeaders.locationHeader),
        startsWith('/whip/'),
      );
      expect(response.headers.contentType?.mimeType, 'application/sdp');
      expect(await _bodyOf(response), contains('answer'));
      expect(factory!.offers.single, contains('offer'));
    });

    test('トークン無しは 401', () async {
      await startServer();
      final response = await client!.request('POST', '/whip');
      expect(response.statusCode, HttpStatus.unauthorized);
      expect(
        response.headers.value(HttpHeaders.wwwAuthenticateHeader),
        contains('Bearer'),
      );
      expect(factory!.offers, isEmpty);
    });

    test('トークン違いと長さ違いは 401', () async {
      await startServer();
      for (final token in [_token.substring(0, 10), '${_token}XX', '']) {
        final response = await client!.request('POST', '/whip', token: token);
        expect(response.statusCode, HttpStatus.unauthorized, reason: token);
      }
      final scheme = await client!.request('POST', '/whip', token: null);
      expect(scheme.statusCode, HttpStatus.unauthorized);
      expect(factory!.offers, isEmpty);
    });

    test('Content-Type が application/sdp でなければ 415', () async {
      await startServer();
      final response = await client!.request(
        'POST',
        '/whip',
        token: _token,
        contentType: 'application/json',
      );
      expect(response.statusCode, HttpStatus.unsupportedMediaType);
      expect(factory!.offers, isEmpty);
    });

    test('ボディが 64 KiB を越えると 413', () async {
      await startServer();
      final response = await client!.request(
        'POST',
        '/whip',
        token: _token,
        body: 'a' * (kWhipMaxBodyBytes + 1),
      );
      expect(response.statusCode, HttpStatus.requestEntityTooLarge);
      expect(factory!.offers, isEmpty);
    });

    test('セッションが 1 つのとき 2 本目は 409', () async {
      await startServer();
      final first = await client!.request('POST', '/whip', token: _token);
      expect(first.statusCode, HttpStatus.created);
      await _bodyOf(first);
      final second = await client!.request('POST', '/whip', token: _token);
      expect(second.statusCode, HttpStatus.conflict);
      await _bodyOf(second);
      expect(factory!.offers.length, 1);
    });

    test('セッションが終わると再受け付けする', () async {
      await startServer();
      final first = await client!.request('POST', '/whip', token: _token);
      await _bodyOf(first);
      factory!.sessions.single.endFromClient();
      await factory!.sessions.single.done;
      await Future<void>.delayed(Duration.zero);
      final second = await client!.request('POST', '/whip', token: _token);
      expect(second.statusCode, HttpStatus.created);
      await _bodyOf(second);
    });

    test('不正なオファーは 400', () async {
      await startServer(
        whipFactory: _ThrowingFactory(const FormatException('bad sdp')),
      );
      final response = await client!.request('POST', '/whip', token: _token);
      expect(response.statusCode, HttpStatus.badRequest);
    });

    test('対応外コーデックのオファーは 406', () async {
      await startServer(
        whipFactory: _ThrowingFactory(
          WhipUnsupportedVideoCodecException(['vp8', 'red']),
        ),
      );
      final response = await client!.request('POST', '/whip', token: _token);
      expect(response.statusCode, HttpStatus.notAcceptable);
    });

    test('Location の ID で DELETE できる', () async {
      await startServer();
      final created = await client!.request('POST', '/whip', token: _token);
      final location = created.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(created);
      final deleted = await client!.request('DELETE', location, token: _token);
      expect(deleted.statusCode, HttpStatus.ok);
      await _bodyOf(deleted);
      expect(factory!.sessions.single.closeCalls, 1);
      final again = await client!.request('POST', '/whip', token: _token);
      expect(again.statusCode, HttpStatus.created);
      await _bodyOf(again);
    });
  });

  group('DELETE /whip/<id>', () {
    test('トークン無しは 401', () async {
      await startServer();
      final created = await client!.request('POST', '/whip', token: _token);
      final location = created.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(created);
      final deleted = await client!.request('DELETE', location);
      expect(deleted.statusCode, HttpStatus.unauthorized);
      await _bodyOf(deleted);
      expect(factory!.sessions.single.closeCalls, 0);
    });

    test('知らない ID は 404', () async {
      await startServer();
      final deleted = await client!.request(
        'DELETE',
        '/whip/deadbeef',
        token: _token,
      );
      expect(deleted.statusCode, HttpStatus.notFound);
    });
  });

  group('その他のメソッドとパス', () {
    test('PATCH は 405', () async {
      await startServer();
      final created = await client!.request('POST', '/whip', token: _token);
      final location = created.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(created);
      final patched = await client!.request('PATCH', location, token: _token);
      expect(patched.statusCode, HttpStatus.methodNotAllowed);
    });

    test('OPTIONS は 204 と Allow', () async {
      await startServer();
      final response = await client!.request('OPTIONS', '/whip', body: '');
      expect(response.statusCode, HttpStatus.noContent);
      expect(response.headers.value(HttpHeaders.allowHeader), contains('POST'));
    });

    test('不明なパスは 404', () async {
      await startServer();
      final response = await client!.request(
        'POST',
        '/whip/x/y',
        token: _token,
      );
      expect(response.statusCode, HttpStatus.notFound);
      await _bodyOf(response);
    });

    test('GET は 405', () async {
      await startServer();
      final response = await client!.request('GET', '/whip', body: '');
      expect(response.statusCode, HttpStatus.methodNotAllowed);
      await _bodyOf(response);
    });
  });

  group('待受けの開始と停止', () {
    test('既定ポートが使用中なら WhipPortInUseException', () async {
      final squatter = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => squatter.close());
      final whip = WhipServer(
        config: WhipConfig(port: squatter.port, token: _token),
        sessionFactory: _FakeFactory(),
      );
      addTearDown(() => whip.stop());
      await expectLater(whip.start(), throwsA(isA<WhipPortInUseException>()));
    });

    test('停止中は接続を拒否する', () async {
      await startServer();
      final port = server!.boundPort!;
      await server!.stop();
      expect(server!.boundPort, isNull);
      final probe = HttpClient();
      addTearDown(() => probe.close(force: true));
      await expectLater(
        probe
            .openUrl('POST', Uri.parse('http://127.0.0.1:$port/whip'))
            .then((request) => request.close()),
        throwsA(isA<SocketException>()),
      );
    });

    test('stop は接続中のセッションも閉じる', () async {
      await startServer();
      final created = await client!.request('POST', '/whip', token: _token);
      await _bodyOf(created);
      await server!.stop();
      expect(factory!.sessions.single.closeCalls, 1);
    });

    test('既定は 127.0.0.1 だけで待ち受ける', () async {
      await startServer();
      expect(
        server!.boundAddress?.address,
        InternetAddress.loopbackIPv4.address,
      );
    });

    test('他 PC 許可なら 0.0.0.0 で待ち受け、そのアドレスへ接続できる', () async {
      await startServer(
        config: const WhipConfig(port: 0, token: _token, allowRemote: true),
      );
      expect(server!.boundAddress?.address, InternetAddress.anyIPv4.address);
      final port = server!.boundPort!;
      final others = (await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      )).expand((i) => i.addresses).where((a) => !a.isLoopback).toList();
      if (others.isEmpty) return;
      final probe = HttpClient();
      probe.connectionTimeout = const Duration(seconds: 2);
      addTearDown(() => probe.close(force: true));
      for (final address in others) {
        final request = await probe.postUrl(
          Uri.parse('http://${address.address}:$port/whip'),
        );
        request.headers.contentType = ContentType.parse('application/sdp');
        request.write('v=0\r\noffer\r\n');
        final response = await request.close();
        // 待受けできていることだけ確かめる (セッションを作らず 401 で応答させる)。
        expect(
          response.statusCode,
          HttpStatus.unauthorized,
          reason: address.address,
        );
        await _bodyOf(response);
      }
    });

    test('localhost 以外では待ち受けない', () async {
      await startServer();
      final port = server!.boundPort!;
      final others = (await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      )).expand((i) => i.addresses).where((a) => !a.isLoopback).toList();
      if (others.isEmpty) return;
      final probe = HttpClient();
      probe.connectionTimeout = const Duration(seconds: 2);
      addTearDown(() => probe.close(force: true));
      for (final address in others) {
        await expectLater(
          probe
              .openUrl(
                'POST',
                Uri.parse('http://${address.address}:$port/whip'),
              )
              .then((request) => request.close()),
          throwsA(isA<SocketException>()),
        );
      }
    });
  });

  group('ログ', () {
    test('トークンはログへ出ない', () async {
      final records = <String>[];
      Logger.root.level = Level.ALL;
      final subscription = Logger.root.onRecord.listen((r) {
        records.add(
          '${r.level.name} ${r.loggerName}: ${r.message} ${r.error ?? ''}',
        );
      });
      addTearDown(subscription.cancel);
      await startServer();
      await client!.request('POST', '/whip');
      final created = await client!.request('POST', '/whip', token: _token);
      final location = created.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(created);
      await client!.request('DELETE', location, token: _token);
      await Future<void>.delayed(Duration.zero);
      await server!.stop();
      expect(records, isNotEmpty);
      expect(records.join('\n'), isNot(contains(_token)));
    });
  });
}
