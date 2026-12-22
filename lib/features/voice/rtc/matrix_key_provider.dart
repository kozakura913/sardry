// Element Call 互換の LiveKit 鍵プロバイダ（参加者ごとの鍵）。
//
// 移植元: Element Call sdk/src/media-backend/livekit/MatrixKeyProvider.ts
//   Copyright 2023, 2024 New Vector Ltd.
//   SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
//   （Element Call の LICENSE-AGPL-3.0 / LICENSE-COMMERCIAL。
//     AGPL-3.0 の全文は LICENSE、帰属表示は NOTICE）
//   `new BaseKeyProvider({ ratchetWindowSize: 10, keyringSize: 256 })`
//   鍵は `crypto.subtle.importKey("raw", key, "HKDF", ...)` で取り込まれる。
// livekit client-sdk-js src/e2ee/constants.ts の KEY_PROVIDER_DEFAULTS:
//   sharedKey: false, ratchetSalt: 'LKFrameEncryptionKey', ratchetWindowSize: 8（EC は 10）,
//   failureTolerance: 10（DECRYPTION_FAILURE_TOLERANCE）, keyringSize: 16（EC は 256）,
//   keySize: 128
// livekit client-sdk-js src/e2ee/utils.ts の deriveKeys: HKDF 鍵は
//   HKDF(SHA-256, salt = ratchetSalt, info = 128 バイトのゼロ) → AES-GCM 128bit。
//
// Flutter 版 livekit_client の BaseKeyProvider.create() は鍵導出アルゴリズムを指定できず、
// 既定は PBKDF2 になる（flutter_webrtc の KeyProviderOptions.keyDerivationAlgorithm）。
// Element Call（Web）は HKDF なので、ここでは KeyProviderOptions を直接組み立てて
// HKDF を指定する。
//
// このファイルだけは livekit_client / flutter_webrtc に依存してよい。

import 'dart:typed_data';

// flutter_webrtc は livekit_client 経由の推移的依存。pubspec.yaml に直接の依存として
// 追加するまでの間、lint を抑止している。
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;

/// Element Call の MatrixKeyProvider と同じパラメータ。
abstract final class MatrixKeyProviderParams {
  static const ratchetSalt = 'LKFrameEncryptionKey';
  static const ratchetWindowSize = 10;
  static const failureTolerance = 10;
  static const keyRingSize = 256;
}

/// 参加者ごとの鍵を LiveKit に渡すためのラッパー。
class MatrixKeyProvider {
  MatrixKeyProvider._(this.keyProvider);

  /// LiveKit の Room に渡す鍵プロバイダ（`E2EEOptions(keyProvider: ...)`）。
  final lk.BaseKeyProvider keyProvider;

  static Future<MatrixKeyProvider> create() async {
    final options = rtc.KeyProviderOptions(
      sharedKey: false,
      ratchetSalt: Uint8List.fromList(
        MatrixKeyProviderParams.ratchetSalt.codeUnits,
      ),
      ratchetWindowSize: MatrixKeyProviderParams.ratchetWindowSize,
      uncryptedMagicBytes: Uint8List.fromList(lk.defaultMagicBytes.codeUnits),
      failureTolerance: MatrixKeyProviderParams.failureTolerance,
      keyRingSize: MatrixKeyProviderParams.keyRingSize,
      discardFrameWhenCryptorNotReady: false,
      keyDerivationAlgorithm: rtc.KeyDerivationAlgorithm.kHKDF,
    );
    final native = await rtc.frameCryptorFactory.createDefaultKeyProvider(
      options,
    );
    return MatrixKeyProvider._(lk.BaseKeyProvider(native, options));
  }

  /// [participantIdentity]（LiveKit の参加者 ID）の [index] 番目の鍵を設定する。
  Future<void> setKey({
    required String participantIdentity,
    required int index,
    required Uint8List key,
  }) => keyProvider.setRawKey(
    key,
    participantId: participantIdentity,
    keyIndex: index,
  );
}
