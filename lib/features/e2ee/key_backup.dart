// 暗号化アイデンティティ（クロス署名 + 鍵バックアップ + SSSS）の状態と操作。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';

import '../../core/client_manager.dart';
import '../../l10n/generated/app_localizations.dart';

enum CryptoSetupStatus {
  /// E2EE が使えない（vodozemac の読み込みに失敗した等）。
  unavailable,

  /// アカウントにクロス署名・鍵バックアップがない（新規アカウントなど）。
  notInitialized,

  /// アカウントには既存の暗号化アイデンティティがあるが、このデバイスはまだ未検証・未復元。
  needsRestore,

  /// このデバイスは検証済みで利用可能。
  ready,
}

/// 状態判定に必要な暗号化アイデンティティのスナップショット。
class CryptoIdentitySnapshot {
  const CryptoIdentitySnapshot({
    required this.encryptionEnabled,
    required this.initialized,
    required this.connected,
    required this.crossSigningEnabled,
    required this.keyBackupEnabled,
    required this.hasServerCrossSigning,
    required this.hasSsss,
    required this.hasOtherDevices,
    required this.isSelfSigned,
    required this.crossSigningCached,
    required this.keyBackupCached,
  });

  final bool encryptionEnabled;
  final bool initialized;
  final bool connected;
  final bool crossSigningEnabled;
  final bool keyBackupEnabled;
  final bool hasServerCrossSigning;
  final bool hasSsss;
  final bool hasOtherDevices;
  final bool isSelfSigned;
  final bool crossSigningCached;
  final bool keyBackupCached;
}

/// UI 表示に必要な暗号化セットアップ情報。
class CryptoSetupInfo {
  const CryptoSetupInfo({
    required this.status,
    required this.hasSsss,
    required this.hasKeyBackup,
    required this.hasOtherDevices,
  });

  final CryptoSetupStatus status;
  final bool hasSsss;
  final bool hasKeyBackup;
  final bool hasOtherDevices;
}

/// スナップショットからセットアップ状態を分類する純粋関数。
///
/// SDK の `getCryptoIdentityState().initialized` は「クロス署名と鍵バックアップの両方が
/// SSSS にあること」を要求するため、クロス署名のみ有効（鍵バックアップ未設定や SSSS 未設定）
/// の既存アカウントでも `false` になる。そのまま新規扱いすると既存鍵の上書きリセットを
/// 引き起こすため、サーバー上のクロス署名公開鍵や部分的な SSSS も考慮して判定する。
CryptoSetupStatus classifyCryptoSetupStatus(CryptoIdentitySnapshot s) {
  if (!s.encryptionEnabled) return CryptoSetupStatus.unavailable;

  final hasExistingIdentity =
      s.initialized ||
      s.crossSigningEnabled ||
      s.keyBackupEnabled ||
      s.hasServerCrossSigning;

  if (!hasExistingIdentity) return CryptoSetupStatus.notInitialized;

  if (s.initialized && s.connected) return CryptoSetupStatus.ready;

  final needsCrossSigning = s.crossSigningEnabled || s.hasServerCrossSigning;
  final crossSigningReady =
      !needsCrossSigning || s.isSelfSigned || s.crossSigningCached;
  final keyBackupReady = !s.keyBackupEnabled || s.keyBackupCached;

  if (crossSigningReady && keyBackupReady) {
    return CryptoSetupStatus.ready;
  }
  return CryptoSetupStatus.needsRestore;
}

const _cryptoAccountDataTypes = [
  EventTypes.MegolmBackup,
  EventTypes.CrossSigningSelfSigning,
  EventTypes.CrossSigningUserSigning,
  EventTypes.CrossSigningMasterKey,
  'm.secret_storage.default_key',
];

bool _hasMissingCryptoAccountData(Client client) =>
    _cryptoAccountDataTypes.any((type) => client.accountData[type] == null);

/// `queryKeys` のレスポンスから自ユーザー分の鍵を `client.userDeviceKeys[userId]` に
/// 同期的に反映する。
///
/// `updateUserDeviceKeys()` は他の outdated な連合ユーザーを巻き込んで最大 10 秒かかるため
/// 非同期で走らせるが、その完了を待たずに直後の `crossSigning.isSelfSigned` 判定や
/// 設定画面のデバイス一覧が最新の自ユーザー鍵を参照できるようにしておく。
void _applyOwnQueryKeysToCache(
  Client client,
  UserId userId,
  QueryKeysResponse response,
) {
  final rawDevices = response.deviceKeys?[userId];
  final crossSigningEntries = <String, MatrixCrossSigningKey?>{
    'master': response.masterKeys?[userId],
    'self_signing': response.selfSigningKeys?[userId],
    'user_signing': response.userSigningKeys?[userId],
  };
  final hasAnyCrossSigning = crossSigningEntries.values.any((k) => k != null);
  if ((rawDevices == null || rawDevices.isEmpty) && !hasAnyCrossSigning) {
    return;
  }

  final userKeys = client.userDeviceKeys[userId] ??= DeviceKeysList(
    userId,
    client,
  );

  if (rawDevices != null) {
    final oldDevices = Map<String, DeviceKeys>.from(userKeys.deviceKeys);
    for (final rawEntry in rawDevices.entries) {
      final deviceId = DeviceId(rawEntry.key);
      try {
        final entry = DeviceKeys.fromMatrixDeviceKeys(
          rawEntry.value,
          client,
          oldDevices[deviceId]?.lastActive,
        );
        if (!entry.isValid ||
            entry.deviceId != deviceId ||
            entry.ed25519Key == null ||
            entry.curve25519Key == null) {
          continue;
        }
        final oldKey = oldDevices[deviceId];
        if (oldKey == null ||
            (oldKey.ed25519Key == entry.ed25519Key &&
                oldKey.curve25519Key == entry.curve25519Key)) {
          if (oldKey != null) {
            entry.validSignatures = oldKey.validSignatures;
          }
          userKeys.deviceKeys[deviceId] = entry;
        }
      } catch (_) {}
    }
  }

  for (final csEntry in crossSigningEntries.entries) {
    final rawKey = csEntry.value;
    if (rawKey == null) continue;
    try {
      final entry = CrossSigningKey.fromMatrixCrossSigningKey(rawKey, client);
      final publicKey = entry.publicKey;
      if (!entry.isValid || publicKey == null) continue;
      final oldKey = userKeys.crossSigningKeys[publicKey];
      if (oldKey == null || oldKey.ed25519Key == entry.ed25519Key) {
        if (oldKey != null) {
          entry.validSignatures = oldKey.validSignatures;
        }
        userKeys.crossSigningKeys[publicKey] = entry;
      }
    } catch (_) {}
  }
}

/// 初回 `/sync` のアカウントデータ反映（`onSync`）または `firstSyncReceived` の完了を待つ。
///
/// SDK の `firstSyncReceived` は `/sync` 受信・DB 反映後に走る `updateUserDeviceKeys()`
/// （連合先の `/keys/query` で最大 10 秒かかり得る）まで含めて待つため、`onSync` が先に
/// 発火した時点で切り上げる。
///
/// [initialSyncValue] は処理開始前の `client.onSync.value`。ローカル読み込みの `await` 中に
/// すでに新しい `onSync` が発火していた場合の取りこぼしを防ぐために比較する。
Future<void> _waitForInitialSyncApply(
  Client client,
  Duration timeout,
  SyncUpdate? initialSyncValue,
) async {
  final firstSync = client.firstSyncReceived;
  if (firstSync == null) return;
  if (!identical(client.onSync.value, initialSyncValue)) return;

  final done = Completer<void>();
  void complete() {
    if (!done.isCompleted) done.complete();
  }

  unawaited(
    firstSync.then((_) => complete(), onError: (Object _) => complete()),
  );
  final sub = client.onSync.stream.listen(
    (_) => complete(),
    onError: (Object _) => complete(),
    onDone: complete,
  );
  try {
    await done.future.timeout(timeout, onTimeout: () {});
  } finally {
    await sub.cancel();
  }
}

/// 不足している暗号化関連アカウントデータを並列取得する。
///
/// Synapse #15500 のワークアラウンド（SDK の `getCryptoIdentityState()` と同等）を
/// 直列ではなく並列で実行する。`M_NOT_FOUND` 以外のエラーはそのまま投げ、通信障害時に
/// 既存アカウントを `notInitialized` と誤判定しないようにする。
Future<void> _syncMissingCryptoAccountData(
  Client client,
  Duration timeout,
) async {
  final userId = client.userID;
  if (userId == null) return;

  final missing = [
    for (final type in _cryptoAccountDataTypes)
      if (client.accountData[type] == null) type,
  ];
  if (missing.isEmpty) return;

  await Future.wait(
    missing.map((type) async {
      try {
        final content = await client
            .getAccountData(userId, type)
            .timeout(timeout);
        client.accountData[type] ??= BasicEvent(content: content, type: type);
      } on MatrixException catch (e) {
        if (e.error != MatrixError.M_NOT_FOUND) rethrow;
      }
    }),
  );
}

Future<CryptoSetupInfo> _buildCryptoSetupInfo(
  Client client, {
  bool queriedServerCrossSigning = false,
  bool queriedOtherDevices = false,
}) async {
  final encryption = client.encryption;
  final keyBackupEnabled = encryption?.keyManager.enabled ?? false;
  final crossSigningEnabled = encryption?.crossSigning.enabled ?? false;
  final (crossSigningCached, keyBackupCached) = await (
    encryption?.crossSigning.isCached() ?? Future<bool>.value(false),
    encryption?.keyManager.isCached() ?? Future<bool>.value(false),
  ).wait;

  final userId = client.userID;
  final userKeys = userId != null ? client.userDeviceKeys[userId] : null;
  final hasServerCrossSigning =
      (userKeys?.masterKey != null) || queriedServerCrossSigning;
  final hasOtherDevices =
      (userKeys?.deviceKeys.keys.any((id) => id != client.deviceID) ?? false) ||
      queriedOtherDevices;
  final hasSsss =
      crossSigningEnabled ||
      keyBackupEnabled ||
      (encryption?.ssss.defaultKeyId != null);
  final isSelfSigned = encryption?.crossSigning.isSelfSigned ?? false;

  final snapshot = CryptoIdentitySnapshot(
    encryptionEnabled: client.encryptionEnabled,
    initialized: keyBackupEnabled && crossSigningEnabled,
    connected: keyBackupCached && crossSigningCached,
    crossSigningEnabled: crossSigningEnabled,
    keyBackupEnabled: keyBackupEnabled,
    hasServerCrossSigning: hasServerCrossSigning,
    hasSsss: hasSsss,
    hasOtherDevices: hasOtherDevices,
    isSelfSigned: isSelfSigned,
    crossSigningCached: crossSigningCached,
    keyBackupCached: keyBackupCached,
  );

  return CryptoSetupInfo(
    status: classifyCryptoSetupStatus(snapshot),
    hasSsss: hasSsss,
    hasKeyBackup: keyBackupEnabled,
    hasOtherDevices: hasOtherDevices,
  );
}

Future<CryptoSetupInfo> loadCryptoSetupInfo(
  Client client, {
  Duration syncWaitTimeout = const Duration(seconds: 5),
  Duration networkTimeout = const Duration(seconds: 5),
}) async {
  if (!client.encryptionEnabled) {
    return const CryptoSetupInfo(
      status: CryptoSetupStatus.unavailable,
      hasSsss: false,
      hasKeyBackup: false,
      hasOtherDevices: false,
    );
  }

  // ローカル読み込み中に onSync が先に発火しても取りこぼさないよう、開始時の値を記録する。
  final initialSyncValue = client.onSync.value;

  // まずローカル DB とキーストアのキャッシュだけで判定する。
  // 既に検証済み（ready）なら初回ネットワーク同期の完了を待たずに即座にシェルを表示する。
  try {
    await Future.wait<Object?>([
      ?client.accountDataLoading,
      ?client.userDeviceKeysLoading,
    ]);
  } catch (_) {
    // ローカル DB 読み込みに失敗しても、スローパスでサーバーから確認する。
  }
  final localInfo = await _buildCryptoSetupInfo(client);
  if (localInfo.status == CryptoSetupStatus.unavailable) {
    return localInfo;
  }
  if (localInfo.status == CryptoSetupStatus.ready) {
    if (!_hasMissingCryptoAccountData(client)) {
      return localInfo;
    }
    // ローカルに欠落している暗号化アカウントデータがある場合（Synapse #15500 等）は、
    // 鍵バックアップやクロス署名の見落としを防ぐため欠落分だけ並列補完して再分類する。
    await _syncMissingCryptoAccountData(client, networkTimeout);
    final refreshed = await _buildCryptoSetupInfo(client);
    if (refreshed.status == CryptoSetupStatus.ready ||
        refreshed.status == CryptoSetupStatus.unavailable) {
      return refreshed;
    }
  }

  // ローカルだけでは ready と確定できない場合（新規ログイン・未復元など）は
  // 初回同期の反映と不足しているアカウントデータ・自ユーザーの鍵を確認する。
  await _waitForInitialSyncApply(client, syncWaitTimeout, initialSyncValue);
  await _syncMissingCryptoAccountData(client, networkTimeout);

  var queriedServerCrossSigning = false;
  var queriedOtherDevices = false;
  final userId = client.userID;
  if (userId != null &&
      (client.userDeviceKeys[userId] == null ||
          client.userDeviceKeys[userId]?.masterKey == null)) {
    final hasAccountDataIdentity =
        (client.encryption?.crossSigning.enabled ?? false) ||
        (client.encryption?.keyManager.enabled ?? false);
    try {
      // updateUserDeviceKeys() は他の outdated な連合ユーザー全員の /keys/query を
      // 巻き込んで最大 10 秒待たされるため、ここでは自ユーザーのみを問い合わせる。
      final response = await client
          .queryKeys({userId: []}, timeout: networkTimeout.inMilliseconds)
          .timeout(networkTimeout);
      _applyOwnQueryKeysToCache(client, userId, response);
      queriedServerCrossSigning = response.masterKeys?[userId] != null;
      queriedOtherDevices =
          response.deviceKeys?[userId]?.keys.any(
            (id) => id != client.deviceID,
          ) ??
          false;
      // DB 永続化と seen チェックは SDK 標準処理に任せるため非同期で更新する。
      unawaited(
        client
            .updateUserDeviceKeys(additionalUsers: {userId})
            .catchError((Object _) {}),
      );
    } catch (_) {
      // アカウントデータ側に暗号化アイデンティティが見当たらない状態で queryKeys も
      // 失敗した場合、握りつぶすと既存アカウントを notInitialized と誤判定して
      // 新規作成ウィザードを出してしまうためエラーを伝播させる。
      if (!hasAccountDataIdentity) rethrow;
    }
  }

  return _buildCryptoSetupInfo(
    client,
    queriedServerCrossSigning: queriedServerCrossSigning,
    queriedOtherDevices: queriedOtherDevices,
  );
}

Future<CryptoSetupStatus> loadCryptoSetupStatus(Client client) async =>
    (await loadCryptoSetupInfo(client)).status;

/// 現在の暗号化セットアップ情報。操作のあとは ref.invalidate(cryptoSetupInfoProvider) する。
///
/// ログアウト時に `_E2eeGate` がアンマウントされたら前回アカウントの状態を破棄するため
/// `autoDispose` にする（ログイン中は `_E2eeGate` が常に watch しているため破棄されない）。
final cryptoSetupInfoProvider = FutureProvider.autoDispose<CryptoSetupInfo>((
  ref,
) {
  final client = ref.watch(clientProvider);
  return loadCryptoSetupInfo(client);
});

/// 現在の状態のみが必要な箇所向けのプロバイダ。
final cryptoSetupStatusProvider = FutureProvider.autoDispose<CryptoSetupStatus>(
  (ref) async {
    final info = await ref.watch(cryptoSetupInfoProvider.future);
    return info.status;
  },
);

/// 新規に暗号化アイデンティティを作り、リカバリーキーを返す。
/// 既存の設定がある場合は消して作り直す（リカバリーキーを失くした場合のリセット）。
Future<String> createCryptoIdentity(Client client, {String? passphrase}) =>
    client.initCryptoIdentity(passphrase: passphrase);

/// リカバリーキー（またはパスフレーズ）で鍵を復元し、このデバイスを自己署名する。
/// クロス署名のみ・バックアップ未設定など部分構成の SSSS にも対応する。
Future<void> restoreWithRecoveryKey(
  Client client,
  String keyOrPassphrase,
  AppLocalizations l10n,
) async {
  final trimmed = keyOrPassphrase.trim();
  if (trimmed.isEmpty) {
    throw Exception(l10n.e2eeRecoveryKeyRequired);
  }
  final s = await client.getCryptoIdentityState();
  if (s.initialized) {
    await client.restoreCryptoIdentity(trimmed);
  } else {
    final encryption = client.encryption;
    if (encryption == null) {
      throw Exception(l10n.e2eeEncryptionUnavailable);
    }
    final handle = encryption.ssss.open();
    await handle.unlock(keyOrPassphrase: trimmed, postUnlock: true);
    await handle.maybeCacheAll();
    if (encryption.crossSigning.enabled &&
        !encryption.crossSigning.isSelfSigned) {
      await encryption.crossSigning.selfSign(
        keyOrPassphrase: trimmed,
        openSsss: handle,
      );
    }
  }
  // バックアップ済みのルーム鍵をまとめて取得しておく（失敗しても個別に再要求される）。
  try {
    await client.encryption?.keyManager.loadAllKeys();
  } catch (_) {}
}

/// 暗号化状態に関係しそうな同期の中身。
class CryptoStateChange {
  const CryptoStateChange({
    this.accountData = false,
    this.toDevice = false,
    this.ownDeviceList = false,
  });

  /// クロス署名・SSSS・鍵バックアップのアカウントデータが変わった。
  final bool accountData;

  /// シークレット共有（m.secret.send）か、暗号化された to-device が届いた。
  /// シークレットは暗号化されて届くため、m.room.encrypted も含める。
  final bool toDevice;

  /// 自分のデバイス一覧（署名を含む）が変わった。
  final bool ownDeviceList;
}

/// 状態を読み直すべきか。
///
/// 暗号化された to-device はルーム鍵の共有や通話の鍵（io.element.call.encryption_keys）でも
/// 頻繁に届く。読み直すたびに getCryptoIdentityState がアカウントデータを GET するので、
/// 検証済み（ready）になったあとは to-device だけをきっかけに読み直さない。
bool shouldRefreshCryptoState(
  CryptoStateChange change,
  CryptoSetupStatus? current,
) {
  if (change.accountData || change.ownDeviceList) return true;
  return change.toDevice && current != CryptoSetupStatus.ready;
}

/// 他デバイスからの検証・シークレット共有・アカウントデータ更新などで
/// 暗号化状態が変わったことを検知するためのストリーム。
Stream<CryptoStateChange> cryptoStateChanges(Client client) => client
    .onSync
    .stream
    .map(
      (s) => CryptoStateChange(
        accountData:
            s.accountData?.any(
              (e) =>
                  e.type.startsWith('m.cross_signing') ||
                  e.type.startsWith('m.secret_storage') ||
                  e.type == EventTypes.MegolmBackup,
            ) ??
            false,
        toDevice:
            s.toDevice?.any(
              (e) =>
                  e.type == EventTypes.SecretSend ||
                  e.type == EventTypes.Encrypted,
            ) ??
            false,
        ownDeviceList:
            client.userID != null &&
            (s.deviceLists?.changed?.contains(client.userID) ?? false),
      ),
    )
    .where((c) => c.accountData || c.toDevice || c.ownDeviceList);
