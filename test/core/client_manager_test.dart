// ClientManager のファイルストレージディレクトリ初期化と MatrixSdkDatabase.storeFile の単体テスト。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:sardry/core/client_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

class _MockClient extends Mock implements Client {}

class _MockDatabase extends Mock implements DatabaseApi {}

class _FakeDb extends Fake implements DatabaseApi {}

void main() {
  setUpAll(() {
    ffi.sqfliteFfiInit();
    registerFallbackValue(SessionClearReason.unspecified);
  });

  group('handleSoftLogout', () {
    late _MockClient client;
    late _MockDatabase database;

    setUp(() {
      client = _MockClient();
      database = _MockDatabase();
      when(() => client.database).thenReturn(database);
      when(() => client.clientName).thenReturn('sardry');
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.userID).thenReturn(const UserId('@a:example.org'));
      when(() => client.deviceID).thenReturn(const DeviceId('DEVICE'));
      when(() => database.getClient(any())).thenAnswer(
        (_) async => <String, dynamic>{'refresh_token': 'refresh-token'},
      );
      when(() => client.clear(reason: any(named: 'reason')))
          .thenAnswer((_) async {});
    });

    void verifyCleared() {
      verify(
        () => client.clear(reason: SessionClearReason.softLogoutRefreshFailed),
      ).called(1);
    }

    test('リフレッシュトークンが無い場合は clear して loggedOut に遷移させる', () async {
      when(() => database.getClient(any()))
          .thenAnswer((_) async => <String, dynamic>{'token': 'access-token'});

      await handleSoftLogout(client);

      verifyCleared();
      verifyNever(() => client.refreshAccessToken());
    });

    test('ログイン情報が欠けている場合は clear して loggedOut に遷移させる', () async {
      when(() => client.userID).thenReturn(null);

      await handleSoftLogout(client);

      verifyCleared();
      verifyNever(() => client.refreshAccessToken());
    });

    test('clear が例外を投げた場合は再試行させるためそのまま投げる', () async {
      when(() => database.getClient(any())).thenAnswer((_) async => null);
      final error = Exception('clear failed');
      when(() => client.clear(reason: any(named: 'reason'))).thenThrow(error);

      await expectLater(handleSoftLogout(client), throwsA(same(error)));

      verifyCleared();
    });

    test('恒久的な OIDC エラーでは clear して loggedOut に遷移させる', () async {
      when(() => client.refreshAccessToken()).thenThrow(
        OidcException(
          error: 'invalid_client',
          errorDescription: 'client is not allowed',
        ),
      );

      await handleSoftLogout(client);

      verifyCleared();
    });

    for (final error in <Object>[
      const SocketException('network down'),
      const HttpException('connection closed'),
      const HandshakeException('tls handshake failed'),
      TimeoutException('timeout'),
      http.ClientException('connection reset'),
      const FormatException('http error response'),
      Exception('http error response'),
    ]) {
      test('一時的な失敗 ${error.runtimeType} は再試行のため投げ、clear しない', () async {
        when(() => client.refreshAccessToken()).thenThrow(error);

        await expectLater(handleSoftLogout(client), throwsA(same(error)));

        verifyNever(() => client.clear(reason: any(named: 'reason')));
      });
    }

    for (final error in <String>['server_error', 'temporarily_unavailable']) {
      test('一時的な OIDC エラー $error は再試行のため投げ、clear しない', () async {
        final exception = OidcException(
          error: error,
          errorDescription: 'temporary failure',
        );
        when(() => client.refreshAccessToken()).thenThrow(exception);

        await expectLater(handleSoftLogout(client), throwsA(same(exception)));

        verifyNever(() => client.clear(reason: any(named: 'reason')));
      });
    }

    test('MatrixException は SDK に任せるためそのまま投げ、clear しない', () async {
      final error = MatrixException.fromJson({
        'errcode': 'M_LIMIT_EXCEEDED',
        'error': 'Too Many Requests',
      });
      when(() => client.refreshAccessToken()).thenThrow(error);

      await expectLater(handleSoftLogout(client), throwsA(same(error)));

      verifyNever(() => client.clear(reason: any(named: 'reason')));
    });

    test('OidcException(invalid_grant) は SDK に任せるためそのまま投げ、clear しない', () async {
      final error = OidcException(
        error: 'invalid_grant',
        errorDescription: 'refresh token expired',
      );
      when(() => client.refreshAccessToken()).thenThrow(error);

      await expectLater(handleSoftLogout(client), throwsA(same(error)));

      verifyNever(() => client.clear(reason: any(named: 'reason')));
    });
  });

  test('prepareFileStorageDir は files ディレクトリを作成し MatrixSdkDatabase.storeFile が成功する', () async {
    final tmpDir = await Directory.systemTemp.createTemp('mv_client_mgr_test_');
    addTearDown(() async {
      if (await tmpDir.exists()) {
        await tmpDir.delete(recursive: true);
      }
    });

    final filesDir = await ClientManager.prepareFileStorageDir(tmpDir);
    expect(filesDir.path, p.join(tmpDir.path, 'files'));
    expect(await filesDir.exists(), isTrue);

    final sqliteDb = await ffi.databaseFactoryFfi.openDatabase(
      p.join(tmpDir.path, 'test.sqlite'),
    );
    final sdkDb = await MatrixSdkDatabase.init(
      'test_db',
      database: sqliteDb,
      fileStorageLocation: filesDir.uri,
      deleteFilesAfterDuration: const Duration(days: 30),
    );
    addTearDown(() async {
      await sdkDb.close();
    });

    final uri = Uri(scheme: 'cache', host: 'file', path: 'Sardry-1-12345');
    final payload = Uint8List.fromList([1, 2, 3, 4, 5]);

    await sdkDb.storeFile(uri, payload, DateTime.now().millisecondsSinceEpoch);

    final loaded = await sdkDb.getFile(uri);
    expect(loaded, payload);

    final deleted = await sdkDb.deleteFile(uri);
    expect(deleted, isTrue);
    expect(await sdkDb.getFile(uri), isNull);
  });

  test('syncTickProvider は roomsLoading 完了と onSync の両方で tick を進める', () async {
    final client = _MockClient();
    final realClient = Client('test_sync_tick', database: _FakeDb());
    final roomsLoading = Completer<void>();

    when(() => client.onSync).thenReturn(realClient.onSync);
    when(() => client.roomsLoading).thenAnswer((_) => roomsLoading.future);

    final container = ProviderContainer(
      overrides: [clientProvider.overrideWithValue(client)],
    );
    addTearDown(container.dispose);

    final ticks = <int>[];
    final sub = container.listen(syncTickProvider, (_, next) {
      final v = next.value;
      if (v != null) ticks.add(v);
    }, fireImmediately: true);
    addTearDown(sub.close);

    await Future<void>.delayed(Duration.zero);
    expect(ticks, [0]);

    roomsLoading.complete();
    await Future<void>.delayed(Duration.zero);
    expect(ticks, [0, 1]);

    realClient.onSync.add(SyncUpdate(nextBatch: 's1'));
    await Future<void>.delayed(Duration.zero);
    expect(ticks, [0, 1, 2]);
  });

  test('syncTickProvider は roomsLoading エラーや完了前 dispose でも例外を出さない', () async {
    final client = _MockClient();
    final realClient = Client('test_sync_tick_edge', database: _FakeDb());
    final roomsLoading = Completer<void>();

    when(() => client.onSync).thenReturn(realClient.onSync);
    when(() => client.roomsLoading).thenAnswer((_) => roomsLoading.future);

    final container = ProviderContainer(
      overrides: [clientProvider.overrideWithValue(client)],
    );
    final sub = container.listen(syncTickProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);

    // 完了前に dispose されても後から完了した roomsLoading で落ちない。
    sub.close();
    container.dispose();
    roomsLoading.completeError(Exception('db error'));
    await Future<void>.delayed(Duration.zero);
  });
}
