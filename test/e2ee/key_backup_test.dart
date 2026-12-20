import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/encryption/cross_signing.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/e2ee/key_backup.dart';

class _FakeDb extends Fake implements DatabaseApi {}

class _MockClient extends Mock implements Client {}

class _MockEncryption extends Mock implements Encryption {}

class _MockKeyManager extends Mock implements KeyManager {}

class _MockCrossSigning extends Mock implements CrossSigning {}

class _MockSsss extends Mock implements SSSS {}

class _MockDeviceKeysList extends Mock implements DeviceKeysList {}

class _MockCrossSigningKey extends Mock implements CrossSigningKey {}

class _MockDeviceKeys extends Mock implements DeviceKeys {}

({
  _MockClient client,
  _MockEncryption encryption,
  _MockKeyManager keyManager,
  _MockCrossSigning crossSigning,
  _MockSsss ssss,
  Client realClient,
  Map<String, BasicEvent> accountData,
  Map<String, DeviceKeysList> userDeviceKeys,
})
_createCryptoMocks({
  bool encryptionEnabled = true,
  bool keyBackupEnabled = false,
  bool crossSigningEnabled = false,
  bool keyBackupCached = false,
  bool crossSigningCached = false,
  bool isSelfSigned = false,
  String? defaultSsssKeyId,
  Future<void>? accountDataLoading,
  Future<void>? userDeviceKeysLoading,
  Future<void>? firstSyncReceived,
}) {
  final client = _MockClient();
  final encryption = _MockEncryption();
  final keyManager = _MockKeyManager();
  final crossSigning = _MockCrossSigning();
  final ssss = _MockSsss();
  final realClient = Client('test_key_backup', database: _FakeDb());
  final accountData = <String, BasicEvent>{};
  final userDeviceKeys = <String, DeviceKeysList>{};

  when(() => client.encryptionEnabled).thenReturn(encryptionEnabled);
  when(() => client.encryption).thenReturn(encryption);
  when(() => client.userID).thenReturn(const UserId('@alice:example.org'));
  when(() => client.deviceID).thenReturn(const DeviceId('DEV1'));
  when(() => client.accountData).thenReturn(accountData);
  when(() => client.userDeviceKeys).thenReturn(userDeviceKeys);
  when(() => client.accountDataLoading).thenAnswer((_) => accountDataLoading);
  when(() => client.userDeviceKeysLoading)
      .thenAnswer((_) => userDeviceKeysLoading);
  when(() => client.firstSyncReceived).thenAnswer((_) => firstSyncReceived);
  when(() => client.onSync).thenReturn(realClient.onSync);
  when(
    () => client.updateUserDeviceKeys(
      additionalUsers: any(named: 'additionalUsers'),
    ),
  ).thenAnswer((_) async {});

  when(() => encryption.keyManager).thenReturn(keyManager);
  when(() => encryption.crossSigning).thenReturn(crossSigning);
  when(() => encryption.ssss).thenReturn(ssss);

  when(() => keyManager.enabled).thenReturn(keyBackupEnabled);
  when(() => keyManager.isCached()).thenAnswer((_) async => keyBackupCached);
  when(() => crossSigning.enabled).thenReturn(crossSigningEnabled);
  when(() => crossSigning.isCached())
      .thenAnswer((_) async => crossSigningCached);
  when(() => crossSigning.isSelfSigned).thenReturn(isSelfSigned);
  when(() => ssss.defaultKeyId).thenReturn(defaultSsssKeyId);

  return (
    client: client,
    encryption: encryption,
    keyManager: keyManager,
    crossSigning: crossSigning,
    ssss: ssss,
    realClient: realClient,
    accountData: accountData,
    userDeviceKeys: userDeviceKeys,
  );
}

void main() {
  CryptoIdentitySnapshot snap({
    bool encryptionEnabled = true,
    bool initialized = false,
    bool connected = false,
    bool crossSigningEnabled = false,
    bool keyBackupEnabled = false,
    bool hasServerCrossSigning = false,
    bool hasSsss = false,
    bool hasOtherDevices = false,
    bool isSelfSigned = false,
    bool crossSigningCached = false,
    bool keyBackupCached = false,
  }) => CryptoIdentitySnapshot(
    encryptionEnabled: encryptionEnabled,
    initialized: initialized,
    connected: connected,
    crossSigningEnabled: crossSigningEnabled,
    keyBackupEnabled: keyBackupEnabled,
    hasServerCrossSigning: hasServerCrossSigning,
    hasSsss: hasSsss,
    hasOtherDevices: hasOtherDevices,
    isSelfSigned: isSelfSigned,
    crossSigningCached: crossSigningCached,
    keyBackupCached: keyBackupCached,
  );

  test('暗号化が無効なら unavailable', () {
    expect(
      classifyCryptoSetupStatus(snap(encryptionEnabled: false)),
      CryptoSetupStatus.unavailable,
    );
  });

  test('クロス署名もバックアップもない新規アカウントは notInitialized', () {
    expect(classifyCryptoSetupStatus(snap()), CryptoSetupStatus.notInitialized);
  });

  test('フル構成で未接続なら needsRestore、接続済みなら ready', () {
    expect(
      classifyCryptoSetupStatus(
        snap(
          initialized: true,
          crossSigningEnabled: true,
          keyBackupEnabled: true,
          hasServerCrossSigning: true,
          hasSsss: true,
        ),
      ),
      CryptoSetupStatus.needsRestore,
    );
    expect(
      classifyCryptoSetupStatus(
        snap(
          initialized: true,
          connected: true,
          crossSigningEnabled: true,
          keyBackupEnabled: true,
          hasServerCrossSigning: true,
          hasSsss: true,
          isSelfSigned: true,
          crossSigningCached: true,
          keyBackupCached: true,
        ),
      ),
      CryptoSetupStatus.ready,
    );
  });

  test('クロス署名のみ有効（鍵バックアップ未設定）の既存アカウントは needsRestore になり検証後は ready', () {
    // 従来は initialized == false のため notInitialized と誤判定されていた。
    expect(
      classifyCryptoSetupStatus(
        snap(
          crossSigningEnabled: true,
          hasServerCrossSigning: true,
          hasSsss: true,
          hasOtherDevices: true,
        ),
      ),
      CryptoSetupStatus.needsRestore,
    );
    expect(
      classifyCryptoSetupStatus(
        snap(
          crossSigningEnabled: true,
          hasServerCrossSigning: true,
          hasSsss: true,
          hasOtherDevices: true,
          isSelfSigned: true,
        ),
      ),
      CryptoSetupStatus.ready,
    );
  });

  test('SSSS なし・サーバー上にクロス署名公開鍵のみある場合も needsRestore になり自己署名後は ready', () {
    expect(
      classifyCryptoSetupStatus(
        snap(hasServerCrossSigning: true, hasOtherDevices: true),
      ),
      CryptoSetupStatus.needsRestore,
    );
    expect(
      classifyCryptoSetupStatus(
        snap(
          hasServerCrossSigning: true,
          hasOtherDevices: true,
          isSelfSigned: true,
        ),
      ),
      CryptoSetupStatus.ready,
    );
  });

  test('フル構成で自己署名済みでも鍵バックアップが未キャッシュなら needsRestore', () {
    expect(
      classifyCryptoSetupStatus(
        snap(
          initialized: true,
          crossSigningEnabled: true,
          keyBackupEnabled: true,
          hasServerCrossSigning: true,
          hasSsss: true,
          isSelfSigned: true,
          crossSigningCached: true,
          keyBackupCached: false,
        ),
      ),
      CryptoSetupStatus.needsRestore,
    );
  });

  test('鍵バックアップのみ有効なアカウントは未キャッシュなら needsRestore、キャッシュ済みなら ready', () {
    expect(
      classifyCryptoSetupStatus(snap(keyBackupEnabled: true, hasSsss: true)),
      CryptoSetupStatus.needsRestore,
    );
    expect(
      classifyCryptoSetupStatus(
        snap(keyBackupEnabled: true, hasSsss: true, keyBackupCached: true),
      ),
      CryptoSetupStatus.ready,
    );
  });

  group('shouldRefreshCryptoState', () {
    const toDevice = CryptoStateChange(toDevice: true);
    test('検証済みになったあとは to-device だけでは読み直さない', () {
      expect(
        shouldRefreshCryptoState(toDevice, CryptoSetupStatus.ready),
        isFalse,
      );
    });
    test('未検証・未取得のあいだは to-device（シークレット共有）で読み直す', () {
      expect(
        shouldRefreshCryptoState(toDevice, CryptoSetupStatus.needsRestore),
        isTrue,
      );
      expect(shouldRefreshCryptoState(toDevice, null), isTrue);
    });
    test('アカウントデータや自分のデバイス一覧の変化は常に読み直す', () {
      const accountData = CryptoStateChange(accountData: true);
      const deviceList = CryptoStateChange(ownDeviceList: true);
      expect(
        shouldRefreshCryptoState(accountData, CryptoSetupStatus.ready),
        isTrue,
      );
      expect(
        shouldRefreshCryptoState(deviceList, CryptoSetupStatus.ready),
        isTrue,
      );
    });
  });

  group('loadCryptoSetupInfo', () {
    test(
      'ローカルキャッシュで全アカウントデータが揃い ready と確定できる場合は firstSyncReceived やネットワークを待たない',
      () async {
        final neverCompletes = Completer<void>();
        final m = _createCryptoMocks(
          keyBackupEnabled: true,
          crossSigningEnabled: true,
          keyBackupCached: true,
          crossSigningCached: true,
          isSelfSigned: true,
          defaultSsssKeyId: 'key1',
          firstSyncReceived: neverCompletes.future,
        );
        for (final type in const [
          EventTypes.MegolmBackup,
          EventTypes.CrossSigningSelfSigning,
          EventTypes.CrossSigningUserSigning,
          EventTypes.CrossSigningMasterKey,
          'm.secret_storage.default_key',
        ]) {
          m.accountData[type] = BasicEvent(type: type, content: const {});
        }

        final userKeys = _MockDeviceKeysList();
        when(() => userKeys.masterKey).thenReturn(_MockCrossSigningKey());
        when(() => userKeys.deviceKeys)
            .thenReturn({'DEV1': _MockDeviceKeys(), 'DEV2': _MockDeviceKeys()});
        m.userDeviceKeys['@alice:example.org'] = userKeys;

        final info = await loadCryptoSetupInfo(m.client);

        expect(info.status, CryptoSetupStatus.ready);
        expect(info.hasSsss, isTrue);
        expect(info.hasKeyBackup, isTrue);
        expect(info.hasOtherDevices, isTrue);
        verifyNever(() => m.client.getAccountData(any(), any()));
        verifyNever(
          () => m.client.queryKeys(any(), timeout: any(named: 'timeout')),
        );
        verifyNever(
          () => m.client.updateUserDeviceKeys(
            additionalUsers: any(named: 'additionalUsers'),
          ),
        );
      },
    );

    test('ローカルで ready でも欠落アカウントデータがある場合は補完して再分類する', () async {
      final m = _createCryptoMocks(
        crossSigningEnabled: true,
        crossSigningCached: true,
        isSelfSigned: true,
        defaultSsssKeyId: 'key1',
        firstSyncReceived: Future<void>.value(),
      );
      // クロス署名と SSSS はあるが m.megolm_backup.v1 がローカルに欠落している状態。
      for (final type in const [
        EventTypes.CrossSigningSelfSigning,
        EventTypes.CrossSigningUserSigning,
        EventTypes.CrossSigningMasterKey,
        'm.secret_storage.default_key',
      ]) {
        m.accountData[type] = BasicEvent(type: type, content: const {});
      }
      final userKeys = _MockDeviceKeysList();
      when(() => userKeys.masterKey).thenReturn(_MockCrossSigningKey());
      when(() => userKeys.deviceKeys).thenReturn({'DEV1': _MockDeviceKeys()});
      m.userDeviceKeys['@alice:example.org'] = userKeys;

      // サーバーから m.megolm_backup.v1 が補完されたら keyManager.enabled が true になる挙動を模倣。
      when(
        () => m.keyManager.enabled,
      ).thenAnswer((_) => m.accountData.containsKey(EventTypes.MegolmBackup));
      when(
        () => m.client.getAccountData(
          const UserId('@alice:example.org'),
          EventTypes.MegolmBackup,
        ),
      ).thenAnswer((_) async => const {'encrypted': {}});

      final info = await loadCryptoSetupInfo(m.client);

      expect(info.status, CryptoSetupStatus.needsRestore);
      expect(info.hasKeyBackup, isTrue);
      verify(
        () => m.client.getAccountData(
          const UserId('@alice:example.org'),
          EventTypes.MegolmBackup,
        ),
      ).called(1);
    });

    test(
      'queryKeys 後に client.userDeviceKeys が同期更新されてから isSelfSigned が評価される',
      () async {
        final m = _createCryptoMocks(firstSyncReceived: Future<void>.value());

        final notFound = MatrixException.fromJson({
          'errcode': 'M_NOT_FOUND',
          'error': 'Account data not found',
        });
        when(() => m.client.getAccountData(any(), any())).thenThrow(notFound);
        when(() => m.client.queryKeys(any(), timeout: any(named: 'timeout')))
            .thenAnswer(
              (_) async => QueryKeysResponse(
                masterKeys: {
                  '@alice:example.org': MatrixCrossSigningKey.fromJson({
                    'user_id': '@alice:example.org',
                    'usage': ['master'],
                    'keys': {'ed25519:masterPub': 'masterPub'},
                  }),
                },
                selfSigningKeys: {
                  '@alice:example.org': MatrixCrossSigningKey.fromJson({
                    'user_id': '@alice:example.org',
                    'usage': ['self_signing'],
                    'keys': {'ed25519:selfPub': 'selfPub'},
                  }),
                },
              ),
            );
        // isSelfSigned が呼ばれた時点で client.userDeviceKeys['@alice:example.org'] に
        // masterKey と selfSigningKey が反映済みであれば true を返す。
        when(() => m.crossSigning.isSelfSigned).thenAnswer((_) {
          final keys = m.userDeviceKeys['@alice:example.org'];
          return keys?.masterKey != null && keys?.selfSigningKey != null;
        });

        final info = await loadCryptoSetupInfo(m.client);

        expect(info.status, CryptoSetupStatus.ready);
        expect(m.userDeviceKeys['@alice:example.org']?.masterKey, isNotNull);
        expect(
          m.userDeviceKeys['@alice:example.org']?.selfSigningKey,
          isNotNull,
        );
      },
    );

    test(
      '未検証デバイスでは firstSyncReceived が未完了でも onSync 発火で進み、自ユーザーの queryKeys で判定する',
      () async {
        final firstSync = Completer<void>();
        final m = _createCryptoMocks(firstSyncReceived: firstSync.future);

        final notFound = MatrixException.fromJson({
          'errcode': 'M_NOT_FOUND',
          'error': 'Account data not found',
        });
        when(() => m.client.getAccountData(any(), any())).thenThrow(notFound);
        when(() => m.client.queryKeys(any(), timeout: any(named: 'timeout')))
            .thenAnswer(
              (_) async => QueryKeysResponse(
                masterKeys: {
                  '@alice:example.org': MatrixCrossSigningKey.fromJson({
                    'user_id': '@alice:example.org',
                    'usage': ['master'],
                    'keys': {'ed25519:abc': 'abc'},
                  }),
                },
                deviceKeys: {
                  '@alice:example.org': {
                    'DEV1': MatrixDeviceKeys.fromJson({
                      'user_id': '@alice:example.org',
                      'device_id': 'DEV1',
                      'algorithms': <String>[],
                      'keys': <String, String>{},
                    }),
                    'OTHER_DEV': MatrixDeviceKeys.fromJson({
                      'user_id': '@alice:example.org',
                      'device_id': 'OTHER_DEV',
                      'algorithms': <String>[],
                      'keys': <String, String>{},
                    }),
                  },
                },
              ),
            );

        final future = loadCryptoSetupInfo(
          m.client,
          syncWaitTimeout: const Duration(seconds: 5),
        );

        // firstSyncReceived（updateUserDeviceKeys 待ち）が完了していなくても onSync で進む。
        await Future<void>.delayed(Duration.zero);
        m.realClient.onSync.add(SyncUpdate(nextBatch: 's1'));

        final info = await future;
        expect(info.status, CryptoSetupStatus.needsRestore);
        expect(info.hasOtherDevices, isTrue);
        verify(
          () => m.client.queryKeys({
            '@alice:example.org': const <String>[],
          }, timeout: any(named: 'timeout')),
        ).called(1);
        // 完了をブロックせずにバックグラウンドで SDK の鍵キャッシュも更新する。
        verify(
          () => m.client.updateUserDeviceKeys(
            additionalUsers: {'@alice:example.org'},
          ),
        ).called(1);
      },
    );

    test('ローカル読み込み中に onSync が先に発火しても取りこぼさずタイムアウト待ちしない', () async {
      final accountDataLoading = Completer<void>();
      final firstSync = Completer<void>();
      final m = _createCryptoMocks(
        accountDataLoading: accountDataLoading.future,
        firstSyncReceived: firstSync.future,
      );

      final notFound = MatrixException.fromJson({
        'errcode': 'M_NOT_FOUND',
        'error': 'Account data not found',
      });
      when(() => m.client.getAccountData(any(), any())).thenThrow(notFound);
      when(() => m.client.queryKeys(any(), timeout: any(named: 'timeout')))
          .thenAnswer((_) async => QueryKeysResponse());

      final future = loadCryptoSetupInfo(
        m.client,
        syncWaitTimeout: const Duration(seconds: 30),
      );

      // ローカル読み込み完了前に初回 onSync が発火する競合を再現。
      m.realClient.onSync.add(SyncUpdate(nextBatch: 's1'));
      accountDataLoading.complete();

      final info = await future.timeout(const Duration(seconds: 2));
      expect(info.status, CryptoSetupStatus.notInitialized);
    });

    test('accountDataLoading が失敗してもスローパスへフォールバックする', () async {
      final m = _createCryptoMocks(
        accountDataLoading: Future<void>.error(Exception('db error')),
        firstSyncReceived: Future<void>.value(),
      );

      final notFound = MatrixException.fromJson({
        'errcode': 'M_NOT_FOUND',
        'error': 'Account data not found',
      });
      when(() => m.client.getAccountData(any(), any())).thenThrow(notFound);
      when(() => m.client.queryKeys(any(), timeout: any(named: 'timeout')))
          .thenAnswer((_) async => QueryKeysResponse());

      final info = await loadCryptoSetupInfo(m.client);
      expect(info.status, CryptoSetupStatus.notInitialized);
    });

    test(
      '不足している accountData（m.secret_storage.default_key 含む）のみを取得する',
      () async {
        final m = _createCryptoMocks(firstSyncReceived: Future<void>.value());
        m.accountData[EventTypes.MegolmBackup] = BasicEvent(
          type: EventTypes.MegolmBackup,
          content: const {'encrypted': {}},
        );

        final requested = <String>[];
        when(() => m.client.getAccountData(any(), any()))
            .thenAnswer((inv) async {
              final type = inv.positionalArguments[1] as String;
              requested.add(type);
              throw MatrixException.fromJson({
                'errcode': 'M_NOT_FOUND',
                'error': 'not found',
              });
            });
        when(() => m.client.queryKeys(any(), timeout: any(named: 'timeout')))
            .thenAnswer((_) async => QueryKeysResponse());

        await loadCryptoSetupInfo(m.client);

        expect(requested, isNot(contains(EventTypes.MegolmBackup)));
        expect(
          requested,
          containsAll([
            EventTypes.CrossSigningSelfSigning,
            EventTypes.CrossSigningUserSigning,
            EventTypes.CrossSigningMasterKey,
            'm.secret_storage.default_key',
          ]),
        );
      },
    );

    test(
      'アカウントデータが空のときに queryKeys が失敗すると notInitialized と誤判定せず rethrow する',
      () async {
        final m = _createCryptoMocks(firstSyncReceived: Future<void>.value());
        final notFound = MatrixException.fromJson({
          'errcode': 'M_NOT_FOUND',
          'error': 'Account data not found',
        });
        when(() => m.client.getAccountData(any(), any())).thenThrow(notFound);
        final queryError = TimeoutException('queryKeys timeout');
        when(() => m.client.queryKeys(any(), timeout: any(named: 'timeout')))
            .thenThrow(queryError);

        await expectLater(
          loadCryptoSetupInfo(m.client),
          throwsA(same(queryError)),
        );
      },
    );

    test('getAccountData が M_NOT_FOUND 以外のエラーなら rethrow する', () async {
      final m = _createCryptoMocks(firstSyncReceived: Future<void>.value());

      final error = MatrixException.fromJson({
        'errcode': 'M_UNKNOWN',
        'error': 'server error',
      });
      when(() => m.client.getAccountData(any(), any())).thenThrow(error);

      await expectLater(loadCryptoSetupInfo(m.client), throwsA(same(error)));
    });
  });
}
