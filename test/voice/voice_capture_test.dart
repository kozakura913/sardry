// 音声キャプチャオプション・ノイズ抑制モード・発話判定の単体テスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/vad_gate.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';

bool? _findOptionalFlag(Map<String, dynamic> constraints, String key) {
  final optional = (constraints['optional'] as List)
      .cast<Map<String, dynamic>>();
  for (final entry in optional) {
    if (entry.containsKey(key)) return entry[key] as bool?;
  }
  return null;
}

void main() {
  group('AudioSettings noiseSuppressionMode', () {
    test('全モードを JSON 往復できる', () {
      for (final mode in NoiseSuppressionMode.values) {
        final s = AudioSettings(noiseSuppressionMode: mode);
        final restored = AudioSettings.fromJson(s.toJson());
        expect(restored.noiseSuppressionMode, mode);
      }
    });

    test('旧形式（bool / webrtc）から互換読み込みできる', () {
      expect(
        AudioSettings.fromJson(const {'noiseSuppression': true})
            .noiseSuppressionMode,
        NoiseSuppressionMode.rnnoise,
      );
      expect(
        AudioSettings.fromJson(const {'noiseSuppression': false})
            .noiseSuppressionMode,
        NoiseSuppressionMode.off,
      );
      expect(
        AudioSettings.fromJson(const {'noiseSuppressionMode': 'webrtc'})
            .noiseSuppressionMode,
        NoiseSuppressionMode.rnnoise,
      );
    });

    test('inputGainDb を -24〜+24 dB にクランプして JSON 往復できる', () {
      expect(clampMicInputGainDb(double.nan), 0.0);
      expect(clampMicInputGainDb(-40.0), -24.0);
      expect(clampMicInputGainDb(36.0), 24.0);
      expect(clampMicInputGainDb(6.5), 6.5);

      final s = const AudioSettings().copyWith(inputGainDb: 12.5);
      final restored = AudioSettings.fromJson(s.toJson());
      expect(restored.inputGainDb, 12.5);

      final over = AudioSettings.fromJson(const {'inputGainDb': 99.0});
      expect(over.inputGainDb, 24.0);

      final abnormal = AudioSettings.fromJson(const {
        'inputGainDb': null,
        'noiseSuppressionMode': 'unknown_mode',
      });
      expect(abnormal.inputGainDb, 0.0);
      expect(abnormal.noiseSuppressionMode, NoiseSuppressionMode.rnnoise);

      final nanGain = AudioSettings.fromJson(const {'inputGainDb': double.nan});
      expect(nanGain.inputGainDb, 0.0);
    });
  });

  group('buildMeterCaptureOptions', () {
    test('デスクトップでは NS オフ・ゲイン 0 dB でもカスタムキャプチャ（RNNoise）を使う', () {
      const settings = AudioSettings(
        inputDeviceId: 'mic-1',
        noiseSuppressionMode: NoiseSuppressionMode.off,
        echoCancellation: true,
        autoGainControl: false,
      );
      // 送信用は WebRTC 標準の取り込み。
      expect(
        buildAudioCaptureOptions(
          settings,
          rnnoiseAvailable: true,
        ).usesCustomCapturer,
        isFalse,
      );
      final opts = buildMeterCaptureOptions(settings, rnnoiseAvailable: true);
      expect(opts.usesCustomCapturer, isTrue);
      expect(opts.rnnoise, isTrue);
      expect(opts.deviceId, 'mic-1');
      expect(opts.autoGainControl, isFalse);
      expect(opts.toMediaConstraintsMap()['rnnoise'], isTrue);
    });

    test('デスクトップで送信用が既にカスタムキャプチャなら同じオプションを使う', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.off,
        inputGainDb: 6,
      );
      final send = buildAudioCaptureOptions(settings, rnnoiseAvailable: true);
      final meter = buildMeterCaptureOptions(settings, rnnoiseAvailable: true);
      expect(meter.rnnoise, send.rnnoise);
      expect(meter.inputGainDb, send.inputGainDb);
      expect(meter.toMediaConstraintsMap(), send.toMediaConstraintsMap());
    });

    test('カスタムキャプチャがない環境（非対応 OS 等）では送信用と同じ', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.off,
      );
      final send = buildAudioCaptureOptions(settings, rnnoiseAvailable: false);
      final meter = buildMeterCaptureOptions(settings, rnnoiseAvailable: false);
      expect(meter.usesCustomCapturer, isFalse);
      expect(meter.toMediaConstraintsMap(), send.toMediaConstraintsMap());
    });

    test('Android（AEC 併用型 RNNoise）では NS オフ時にメータートラックで RNNoise を強制しない', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.off,
        echoCancellation: true,
      );
      final send = buildAudioCaptureOptions(
        settings,
        rnnoiseAvailable: true,
        disablesAec: false,
      );
      final meter = buildMeterCaptureOptions(
        settings,
        rnnoiseAvailable: true,
        disablesAec: false,
      );
      expect(meter.rnnoise, isFalse);
      expect(meter.echoCancellation, isTrue);
      expect(meter.toMediaConstraintsMap(), send.toMediaConstraintsMap());
    });
  });

  group('buildAudioCaptureOptions', () {
    test('off 時は NS・voiceIsolation・typingNoiseDetection・rnnoise がすべて無効', () {
      const settings = AudioSettings(
        inputDeviceId: 'mic-1',
        noiseSuppressionMode: NoiseSuppressionMode.off,
        echoCancellation: true,
        autoGainControl: false,
      );
      final opts = buildAudioCaptureOptions(settings, rnnoiseAvailable: true);
      expect(opts.deviceId, 'mic-1');
      expect(opts.rnnoise, isFalse);
      expect(opts.noiseSuppression, isFalse);
      expect(opts.voiceIsolation, isFalse);
      expect(opts.typingNoiseDetection, isFalse);
      expect(opts.echoCancellation, isTrue);
      expect(opts.autoGainControl, isFalse);

      final constraints = opts.toMediaConstraintsMap();
      expect(constraints.containsKey('rnnoise'), isFalse);
      expect(_findOptionalFlag(constraints, 'noiseSuppression'), isFalse);
      expect(_findOptionalFlag(constraints, 'googNoiseSuppression'), isFalse);
      expect(_findOptionalFlag(constraints, 'googNoiseSuppression2'), isFalse);
      expect(_findOptionalFlag(constraints, 'voiceIsolation'), isFalse);
      expect(
        _findOptionalFlag(constraints, 'googTypingNoiseDetection'),
        isFalse,
      );
      expect(_findOptionalFlag(constraints, 'echoCancellation'), isTrue);
      expect(_findOptionalFlag(constraints, 'autoGainControl'), isFalse);
    });

    test('rnnoise 時（デスクトップ）は rnnoise=true になり WebRTC NS/AEC は無効', () {
      const settings = AudioSettings(
        inputDeviceId: 'mic-1',
        noiseSuppressionMode: NoiseSuppressionMode.rnnoise,
        echoCancellation: true,
        autoGainControl: true,
      );
      final opts = buildAudioCaptureOptions(
        settings,
        rnnoiseAvailable: true,
        disablesAec: true,
      );
      expect(opts.rnnoise, isTrue);
      expect(opts.noiseSuppression, isFalse);
      expect(opts.echoCancellation, isFalse);
      expect(opts.autoGainControl, isTrue);

      final constraints = opts.toMediaConstraintsMap();
      expect(constraints['rnnoise'], isTrue);
      expect(_findOptionalFlag(constraints, 'noiseSuppression'), isFalse);
      expect(_findOptionalFlag(constraints, 'echoCancellation'), isFalse);
    });

    test(
      'rnnoise 時（Android: disablesAec=false）は WebRTC AEC を維持しつつ rnnoise=true',
      () {
        const settings = AudioSettings(
          noiseSuppressionMode: NoiseSuppressionMode.rnnoise,
          echoCancellation: true,
          autoGainControl: true,
          inputGainDb: 6.0,
        );
        final opts = buildAudioCaptureOptions(
          settings,
          rnnoiseAvailable: true,
          disablesAec: false,
        );
        expect(opts.rnnoise, isTrue);
        expect(opts.noiseSuppression, isFalse);
        expect(opts.echoCancellation, isTrue);
        expect(opts.inputGainDb, 6.0);

        final constraints = opts.toMediaConstraintsMap();
        expect(constraints['rnnoise'], isTrue);
        expect(constraints['inputGainDb'], 6.0);
        expect(_findOptionalFlag(constraints, 'noiseSuppression'), isFalse);
        expect(_findOptionalFlag(constraints, 'echoCancellation'), isTrue);
      },
    );

    test('rnnoise 時（非対応環境）は WebRTC NS にフォールバックする', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.rnnoise,
        echoCancellation: true,
      );
      final opts = buildAudioCaptureOptions(settings, rnnoiseAvailable: false);
      expect(opts.rnnoise, isFalse);
      expect(opts.noiseSuppression, isTrue);
      expect(opts.voiceIsolation, isTrue);
      expect(opts.typingNoiseDetection, isTrue);
      expect(opts.echoCancellation, isTrue);
      expect(opts.toMediaConstraintsMap().containsKey('rnnoise'), isFalse);
    });

    test('全モードで runtimeType が一致する（restartTrack 互換）', () {
      final a = buildAudioCaptureOptions(
        const AudioSettings(noiseSuppressionMode: NoiseSuppressionMode.off),
        rnnoiseAvailable: true,
      );
      final b = buildAudioCaptureOptions(
        const AudioSettings(noiseSuppressionMode: NoiseSuppressionMode.rnnoise),
        rnnoiseAvailable: true,
      );
      expect(a.runtimeType, b.runtimeType);
    });

    test('RNNoise オフでも inputGainDb != 0 ならカスタムキャプチャ制約が付く', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.off,
        inputGainDb: 6.0,
        echoCancellation: true,
      );
      final opts = buildAudioCaptureOptions(settings, rnnoiseAvailable: true);
      expect(opts.rnnoise, isFalse);
      expect(opts.inputGainDb, 6.0);
      expect(opts.usesCustomCapturer, isTrue);
      expect(opts.echoCancellation, isFalse);
      final constraints = opts.toMediaConstraintsMap();
      expect(constraints.containsKey('rnnoise'), isFalse);
      expect(constraints['inputGainDb'], 6.0);
    });

    test('inputGainDb の ±0.05 境界と非対応環境でのフォールバック', () {
      expect(
        buildAudioCaptureOptions(
          const AudioSettings(
            noiseSuppressionMode: NoiseSuppressionMode.off,
            inputGainDb: 0.05,
          ),
          rnnoiseAvailable: true,
        ).usesCustomCapturer,
        isFalse,
      );
      expect(
        buildAudioCaptureOptions(
          const AudioSettings(
            noiseSuppressionMode: NoiseSuppressionMode.off,
            inputGainDb: 0.06,
          ),
          rnnoiseAvailable: true,
        ).usesCustomCapturer,
        isTrue,
      );
      expect(
        buildAudioCaptureOptions(
          const AudioSettings(
            noiseSuppressionMode: NoiseSuppressionMode.off,
            inputGainDb: -0.5,
          ),
          rnnoiseAvailable: true,
        ).usesCustomCapturer,
        isTrue,
      );

      final unsupported = buildAudioCaptureOptions(
        const AudioSettings(
          noiseSuppressionMode: NoiseSuppressionMode.off,
          inputGainDb: 12.0,
          echoCancellation: true,
        ),
        rnnoiseAvailable: false,
      );
      expect(unsupported.inputGainDb, 0.0);
      expect(unsupported.usesCustomCapturer, isFalse);
      expect(unsupported.echoCancellation, isTrue);
    });
  });

  group('resolveLocalSpeaking', () {
    test('送信していないときは音声があっても false', () {
      expect(
        resolveLocalSpeaking(
          transmitting: false,
          livekitSpeaking: true,
          lastLevelDb: -10,
          vadThresholdDb: -42,
        ),
        isFalse,
      );
    });

    test('送信中でも無音（しきい値未満かつ livekitSpeaking=false）なら false', () {
      expect(
        resolveLocalSpeaking(
          transmitting: true,
          livekitSpeaking: false,
          lastLevelDb: kSilenceDb,
          vadThresholdDb: -42,
        ),
        isFalse,
      );
      expect(
        resolveLocalSpeaking(
          transmitting: true,
          livekitSpeaking: false,
          lastLevelDb: -60,
          vadThresholdDb: -42,
        ),
        isFalse,
      );
    });

    test('送信中かつしきい値以上または livekitSpeaking=true のときだけ true', () {
      expect(
        resolveLocalSpeaking(
          transmitting: true,
          livekitSpeaking: false,
          lastLevelDb: -42,
          vadThresholdDb: -42,
        ),
        isTrue,
      );
      expect(
        resolveLocalSpeaking(
          transmitting: true,
          livekitSpeaking: true,
          lastLevelDb: kSilenceDb,
          vadThresholdDb: -42,
        ),
        isTrue,
      );
    });
  });

  group('VoiceController.resolveIdentityKey', () {
    test('レガシー ID と MSC4195 ハッシュ化 ID の両方を userId|deviceId に解決できる', () {
      final m = parseRtcMembershipsStrict(
        type: kCallMemberEventType,
        content: buildSessionMembershipContent(
          userId: '@alice:matrix.org',
          deviceId: 'ALICE1',
          transports: [
            RtcTransport.livekit(
              livekitServiceUrl: 'https://livekit-jwt.call.matrix.org',
            ),
          ],
          expires: 600000,
        ),
        sender: '@alice:matrix.org',
        originServerTs: 1000,
      ).single;

      expect(
        VoiceController.resolveIdentityKey('@alice:matrix.org:ALICE1', [m]),
        '@alice:matrix.org|ALICE1',
      );
      expect(
        VoiceController.resolveIdentityKey(m.hashedBackendIdentity, [m]),
        '@alice:matrix.org|ALICE1',
      );
      // メンバーシップ未到着でもレガシー形式なら解決できる。
      expect(
        VoiceController.resolveIdentityKey('@bob:other.org:BOB2', const []),
        '@bob:other.org|BOB2',
      );
    });
  });
}
