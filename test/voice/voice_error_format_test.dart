// RTC・音声まわりの例外がユーザー向け文言へ変換されることのテスト。

import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/audio_backend.dart';
import 'package:sardry/features/voice/rtc/livekit_token.dart';
import 'package:sardry/features/voice/rtc/transport_discovery.dart';
import 'package:sardry/features/voice/voice_error_format.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  test('LivekitTokenErrorCode をすべて文言へ変換する', () {
    String format(LivekitTokenErrorCode code, {int? statusCode}) =>
        formatVoiceError(
          LivekitTokenException(
            'diagnostic',
            code: code,
            statusCode: statusCode,
          ),
          l10n,
        );

    expect(
      format(LivekitTokenErrorCode.openIdFailed),
      l10n.voiceErrorOpenIdFailed,
    );
    expect(
      format(LivekitTokenErrorCode.jwtUnavailable),
      l10n.voiceErrorJwtUnavailable,
    );
    expect(
      format(LivekitTokenErrorCode.homeserverUrlMissing),
      l10n.voiceErrorHomeserverUrlMissing,
    );
    expect(
      format(LivekitTokenErrorCode.invalidResponse),
      l10n.voiceErrorInvalidResponse,
    );
    expect(
      format(LivekitTokenErrorCode.requestFailed),
      l10n.voiceErrorRequestFailed,
    );
    expect(
      format(LivekitTokenErrorCode.endpointUnsupported),
      l10n.voiceErrorEndpointUnsupported,
    );
    expect(
      format(LivekitTokenErrorCode.httpError, statusCode: 503),
      l10n.voiceErrorHttp(503),
    );
  });

  test('トランスポート探索のエラーを変換する', () {
    expect(
      formatVoiceError(
        RtcTransportDiscoveryException(
          'diagnostic',
          code: RtcTransportDiscoveryErrorCode.noLivekitTransport,
        ),
        l10n,
      ),
      l10n.voiceErrorNoTransport,
    );
  });

  test('音声バックエンド・未ログインのエラーを変換する', () {
    expect(
      formatVoiceError(const NoAudioBackendException(), l10n),
      l10n.voiceErrorNoAudioBackend,
    );
    expect(
      formatVoiceError(const VoiceNotLoggedInException(), l10n),
      'ログインしていません',
    );
  });

  test('未知の例外は文字列化して返す', () {
    expect(formatVoiceError(StateError('boom'), l10n), 'Bad state: boom');
  });

  test('画面共有のエラーコードをすべて文言へ変換する', () {
    String format(VoiceScreenShareErrorCode code) => formatVoiceError(
      VoiceScreenShareException(code, StateError('diagnostic')),
      l10n,
    );

    expect(
      format(VoiceScreenShareErrorCode.cancelled),
      l10n.voiceErrorScreenShareCancelled,
    );
    expect(
      format(VoiceScreenShareErrorCode.permissionDenied),
      l10n.voiceErrorScreenSharePermissionDenied,
    );
    expect(
      format(VoiceScreenShareErrorCode.sourceNotFound),
      l10n.voiceErrorScreenShareSourceNotFound,
    );
    expect(
      format(VoiceScreenShareErrorCode.unavailable),
      l10n.voiceErrorScreenShareUnavailable,
    );
    expect(
      format(VoiceScreenShareErrorCode.publishFailed),
      l10n.voiceErrorScreenSharePublishFailed,
    );
  });

  group('formatVoiceError カメラ', () {
    test('5 種類のカメラエラーを文言へ変換する', () {
      String format(VoiceCameraErrorCode code) => formatVoiceError(
        VoiceCameraException(code, StateError('detail')),
        l10n,
      );

      expect(
        format(VoiceCameraErrorCode.disabled),
        l10n.voiceErrorCameraDisabled,
      );
      expect(
        format(VoiceCameraErrorCode.permissionDenied),
        l10n.voiceErrorCameraPermissionDenied,
      );
      expect(
        format(VoiceCameraErrorCode.unavailable),
        l10n.voiceErrorCameraUnavailable,
      );
      expect(
        format(VoiceCameraErrorCode.publishFailed),
        l10n.voiceErrorCameraPublishFailed,
      );
      expect(
        format(VoiceCameraErrorCode.switchFailed),
        l10n.voiceErrorCameraSwitchFailed,
      );
    });

    test('detail は文言に出さない', () {
      final message = formatVoiceError(
        const VoiceCameraException(VoiceCameraErrorCode.unavailable, 'secret'),
        l10n,
      );
      expect(message, isNot(contains('secret')));
    });
  });

  test('画面共有のエラーは詳細を含む文字列として診断できる', () {
    const error = VoiceScreenShareException(
      VoiceScreenShareErrorCode.unavailable,
    );
    expect(error.toString(), 'VoiceScreenShareException(unavailable)');
    expect(
      VoiceScreenShareException(
        VoiceScreenShareErrorCode.publishFailed,
        StateError('boom'),
      ).toString(),
      contains('publishFailed'),
    );
  });
}
