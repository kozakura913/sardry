// カメラ配信まわりの純粋ロジック（ミラー判定・エラー文言・ライフサイクル判定）のテスト。

import 'dart:ui' show Locale;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:sardry/features/voice/ui/video_view_helpers.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_error_format.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sardry/platform/platform_init.dart';

void main() {
  group('resolveVideoMirrorMode', () {
    VoiceVideoStream stream({
      required bool isLocal,
      VoiceCameraFacing? facing,
      VoiceVideoSource source = VoiceVideoSource.camera,
    }) => VoiceVideoStream(
      streamId: 'stream',
      userId: '@user:example.org',
      deviceId: 'DEV',
      displayName: 'User',
      source: source,
      isLocal: isLocal,
      cameraFacing: facing,
    );

    test('ローカルフロントはミラー', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, facing: VoiceCameraFacing.front),
        ),
        lk.VideoViewMirrorMode.mirror,
      );
    });

    test('ローカルリアは正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, facing: VoiceCameraFacing.back),
        ),
        lk.VideoViewMirrorMode.off,
      );
    });

    test('リモートはカメラ向きや向き不明でも正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: false, facing: VoiceCameraFacing.front),
        ),
        lk.VideoViewMirrorMode.off,
      );
      expect(
        resolveVideoMirrorMode(stream(isLocal: false)),
        lk.VideoViewMirrorMode.off,
      );
    });

    test('ローカル画面共有はカメラ向きがあっても正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(
            isLocal: true,
            source: VoiceVideoSource.screenShare,
            facing: VoiceCameraFacing.front,
          ),
        ),
        lk.VideoViewMirrorMode.off,
      );
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, source: VoiceVideoSource.screenShare),
        ),
        lk.VideoViewMirrorMode.off,
      );
    });
  });

  group('formatVoiceError カメラ', () {
    final l10n = lookupAppLocalizations(const Locale('ja'));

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

  group('isCameraPermissionDenied', () {
    test('PlatformException の message に NotAllowedError があれば拒否', () {
      expect(
        VoiceController.isCameraPermissionDenied(
          PlatformException(
            code: 'CameraAccessDenied',
            message: 'Unable to getUserMedia: DOMException, NotAllowedError',
          ),
        ),
        isTrue,
      );
    });

    test('flutter_webrtc が throw する String 例外も拒否として扱う', () {
      expect(
        VoiceController.isCameraPermissionDenied(
          'Unable to getUserMedia: DOMException, NotAllowedError',
        ),
        isTrue,
      );
    });

    test('権限拒否以外の例外は false', () {
      expect(
        VoiceController.isCameraPermissionDenied(
          PlatformException(code: 'CameraAccess', message: 'NotFoundError'),
        ),
        isFalse,
      );
      expect(
        VoiceController.isCameraPermissionDenied(StateError('camera busy')),
        isFalse,
      );
    });
  });

  group('shouldStopCameraOnLifecycle', () {
    test('Android / iOS の paused でカメラ配信中なら停止する', () {
      expect(
        shouldStopCameraOnLifecycle(
          AppLifecycleState.paused,
          isMobile: true,
          cameraActive: true,
        ),
        isTrue,
      );
    });

    test('inactive / resumed / detached では停止しない', () {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
        AppLifecycleState.detached,
        AppLifecycleState.hidden,
      ]) {
        expect(
          shouldStopCameraOnLifecycle(
            state,
            isMobile: true,
            cameraActive: true,
          ),
          isFalse,
          reason: state.name,
        );
      }
    });

    test('カメラ停止中は何もしない', () {
      expect(
        shouldStopCameraOnLifecycle(
          AppLifecycleState.paused,
          isMobile: true,
          cameraActive: false,
        ),
        isFalse,
      );
    });

    test('モバイル以外では停止しない', () {
      expect(
        shouldStopCameraOnLifecycle(
          AppLifecycleState.paused,
          isMobile: false,
          cameraActive: true,
        ),
        isFalse,
      );
    });
  });
}
