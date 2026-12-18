// 配信設定（カメラの有効な向き・初期カメラ向き・画面共有）のモデルと JSON
// 後方互換、画面共有のキャプチャ／配信オプション構築のテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix_voice/features/voice/broadcast_settings.dart';
import 'package:matrix_voice/features/voice/voice_models.dart';
import 'package:matrix_voice/features/voice/whip/whip_models.dart';

void main() {
  group('BroadcastSettings カメラ既定値', () {
    test('既定ではリア・フロントとも有効で初期はリア', () {
      const s = BroadcastSettings();
      expect(s.backCameraEnabled, isTrue);
      expect(s.frontCameraEnabled, isTrue);
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
      expect(s.anyCameraEnabled, isTrue);
      expect(s.canSwitchCamera, isTrue);
      expect(s.effectiveDefaultCameraFacing, VoiceCameraFacing.back);
    });
  });

  group('BroadcastSettings カメラ getter の全組み合わせ', () {
    void expectCase({
      required bool back,
      required bool front,
      required VoiceCameraFacing defaultFacing,
      required bool any,
      required bool canSwitch,
      required VoiceCameraFacing? effective,
    }) {
      final s = BroadcastSettings(
        backCameraEnabled: back,
        frontCameraEnabled: front,
        defaultCameraFacing: defaultFacing,
      );
      expect(s.anyCameraEnabled, any, reason: 'any $back/$front');
      expect(s.canSwitchCamera, canSwitch, reason: 'switch $back/$front');
      expect(
        s.effectiveDefaultCameraFacing,
        effective,
        reason: 'effective $back/$front/$defaultFacing',
      );
      expect(s.isCameraFacingEnabled(VoiceCameraFacing.back), back);
      expect(s.isCameraFacingEnabled(VoiceCameraFacing.front), front);
    }

    test('両方有効', () {
      expectCase(
        back: true,
        front: true,
        defaultFacing: VoiceCameraFacing.front,
        any: true,
        canSwitch: true,
        effective: VoiceCameraFacing.front,
      );
    });

    test('リアのみ有効（初期がフロントでも実効はリア）', () {
      expectCase(
        back: true,
        front: false,
        defaultFacing: VoiceCameraFacing.front,
        any: true,
        canSwitch: false,
        effective: VoiceCameraFacing.back,
      );
    });

    test('フロントのみ有効（初期がリアでも実効はフロント）', () {
      expectCase(
        back: false,
        front: true,
        defaultFacing: VoiceCameraFacing.back,
        any: true,
        canSwitch: false,
        effective: VoiceCameraFacing.front,
      );
    });

    test('両方無効', () {
      expectCase(
        back: false,
        front: false,
        defaultFacing: VoiceCameraFacing.back,
        any: false,
        canSwitch: false,
        effective: null,
      );
    });
  });

  group('BroadcastSettings.copyWith のフォールバック', () {
    test('初期がリアのときフロントだけ無効にしてもリアのまま', () {
      final s = const BroadcastSettings().copyWith(frontCameraEnabled: false);
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });

    test('初期がフロントのときフロントを無効にするとリアへ寄せる', () {
      final s = const BroadcastSettings()
          .copyWith(defaultCameraFacing: VoiceCameraFacing.front)
          .copyWith(frontCameraEnabled: false);
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });

    test('初期がリアのときリアを無効にするとフロントへ寄せる', () {
      final s = const BroadcastSettings().copyWith(backCameraEnabled: false);
      expect(s.defaultCameraFacing, VoiceCameraFacing.front);
    });

    test('両方無効にしても最後の向きは保持する（UI では選択なし表示）', () {
      final s = const BroadcastSettings()
          .copyWith(defaultCameraFacing: VoiceCameraFacing.front)
          .copyWith(backCameraEnabled: false, frontCameraEnabled: false);
      expect(s.defaultCameraFacing, VoiceCameraFacing.front);
      expect(s.effectiveDefaultCameraFacing, isNull);
    });

    test('無効な向きを明示指定しても有効な側へ寄せる', () {
      final s = const BroadcastSettings().copyWith(
        backCameraEnabled: true,
        frontCameraEnabled: false,
        defaultCameraFacing: VoiceCameraFacing.front,
      );
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });
  });

  group('BroadcastSettings JSON', () {
    test('toJson / fromJson を往復できる', () {
      const s = BroadcastSettings(
        backCameraEnabled: false,
        frontCameraEnabled: true,
        defaultCameraFacing: VoiceCameraFacing.front,
      );
      final json = s.toJson();
      expect(json['backCameraEnabled'], isFalse);
      expect(json['frontCameraEnabled'], isTrue);
      expect(json['defaultCameraFacing'], 'front');
      expect(BroadcastSettings.fromJson(json), s);
    });

    test('未知の enum 名は既定値になる', () {
      final s = BroadcastSettings.fromJson(const {
        'defaultCameraFacing': 'sideways',
      });
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });

    test('不正な型のカメラ設定は既定値になる', () {
      final s = BroadcastSettings.fromJson(const {
        'backCameraEnabled': 'yes',
        'frontCameraEnabled': 1,
      });
      expect(s.backCameraEnabled, isTrue);
      expect(s.frontCameraEnabled, isTrue);
    });

    test('fromJson でも無効側の初期向きを有効な側へ正規化する', () {
      final s = BroadcastSettings.fromJson(const {
        'backCameraEnabled': true,
        'frontCameraEnabled': false,
        'defaultCameraFacing': 'front',
      });
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });
  });

  group('BroadcastSettings 画面共有の既定値', () {
    test('既定は 1080p / 30fps / 3000kbps / 音声なし / カーソルあり', () {
      const s = BroadcastSettings();
      expect(s.screenShareResolution, ScreenShareResolution.p1080);
      expect(s.screenShareFps, 30);
      expect(s.screenShareBitrateKbps, 3000);
      expect(s.screenShareAudioEnabled, isFalse);
      expect(s.screenShareShowCursor, isTrue);
    });

    test('範囲定数とクランプ関数の範囲が一致する', () {
      expect(kMinScreenShareFps, 5);
      expect(kMaxScreenShareFps, 60);
      expect(kMinScreenShareBitrateKbps, 500);
      expect(kMaxScreenShareBitrateKbps, 15000);
      expect(clampScreenShareFps(0), kMinScreenShareFps);
      expect(clampScreenShareFps(1000), kMaxScreenShareFps);
      expect(clampScreenShareBitrateKbps(0), kMinScreenShareBitrateKbps);
      expect(clampScreenShareBitrateKbps(999999), kMaxScreenShareBitrateKbps);
    });
  });

  group('BroadcastSettings 画面共有の JSON', () {
    test('toJson / fromJson を往復できる', () {
      const s = BroadcastSettings(
        screenShareResolution: ScreenShareResolution.p720,
        screenShareFps: 24,
        screenShareBitrateKbps: 4500,
        screenShareAudioEnabled: true,
        screenShareShowCursor: false,
      );
      final json = s.toJson();
      expect(json['screenShareResolution'], 'p720');
      expect(json['screenShareFps'], 24);
      expect(json['screenShareBitrateKbps'], 4500);
      expect(json['screenShareAudioEnabled'], isTrue);
      expect(json['screenShareShowCursor'], isFalse);
      expect(BroadcastSettings.fromJson(json), s);
    });

    test('画面共有キーの無い旧 JSON は既定値で補完する', () {
      final s = BroadcastSettings.fromJson(const {
        'backCameraEnabled': false,
        'frontCameraEnabled': true,
        'defaultCameraFacing': 'front',
      });
      expect(s.backCameraEnabled, isFalse);
      expect(s.screenShareResolution, ScreenShareResolution.p1080);
      expect(s.screenShareFps, 30);
      expect(s.screenShareBitrateKbps, 3000);
      expect(s.screenShareAudioEnabled, isFalse);
      expect(s.screenShareShowCursor, isTrue);
    });

    test('未知の解像度名・型不正は既定値になる', () {
      final unknown = BroadcastSettings.fromJson(const {
        'screenShareResolution': 'p2160',
      });
      expect(unknown.screenShareResolution, ScreenShareResolution.p1080);

      final wrongTypes = BroadcastSettings.fromJson(const {
        'screenShareFps': '60',
        'screenShareBitrateKbps': 3000.0,
        'screenShareAudioEnabled': 'yes',
        'screenShareShowCursor': 1,
      });
      expect(wrongTypes.screenShareFps, 30);
      expect(wrongTypes.screenShareBitrateKbps, 3000);
      expect(wrongTypes.screenShareAudioEnabled, isFalse);
      expect(wrongTypes.screenShareShowCursor, isTrue);
    });

    test('範囲外の fps・ビットレートはクランプする', () {
      final low = BroadcastSettings.fromJson(const {
        'screenShareFps': 1,
        'screenShareBitrateKbps': 100,
      });
      expect(low.screenShareFps, kMinScreenShareFps);
      expect(low.screenShareBitrateKbps, kMinScreenShareBitrateKbps);

      final high = BroadcastSettings.fromJson(const {
        'screenShareFps': 240,
        'screenShareBitrateKbps': 100000,
      });
      expect(high.screenShareFps, kMaxScreenShareFps);
      expect(high.screenShareBitrateKbps, kMaxScreenShareBitrateKbps);
    });

    test('copyWith で範囲外を指定してもクランプする', () {
      final low = const BroadcastSettings().copyWith(
        screenShareFps: -1,
        screenShareBitrateKbps: 0,
      );
      expect(low.screenShareFps, kMinScreenShareFps);
      expect(low.screenShareBitrateKbps, kMinScreenShareBitrateKbps);

      final high = const BroadcastSettings().copyWith(
        screenShareFps: 120,
        screenShareBitrateKbps: 50000,
      );
      expect(high.screenShareFps, kMaxScreenShareFps);
      expect(high.screenShareBitrateKbps, kMaxScreenShareBitrateKbps);
    });
  });

  group('ScreenShareResolution の上限解像度', () {
    test('source は制限なしで null', () {
      expect(ScreenShareResolution.source.maxWidth, isNull);
      expect(ScreenShareResolution.source.maxHeight, isNull);
    });

    test('720p / 1080p / 1440p の幅・高さ', () {
      expect(ScreenShareResolution.p720.maxWidth, 1280);
      expect(ScreenShareResolution.p720.maxHeight, 720);
      expect(ScreenShareResolution.p1080.maxWidth, 1920);
      expect(ScreenShareResolution.p1080.maxHeight, 1080);
      expect(ScreenShareResolution.p1440.maxWidth, 2560);
      expect(ScreenShareResolution.p1440.maxHeight, 1440);
    });
  });

  group('buildScreenShareCaptureOptions', () {
    test('deviceId は exact 指定、カーソルは always になる', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(),
        sourceId: 'screen:1',
      );
      expect(options.sourceId, 'screen:1');
      expect(options.deviceId, 'screen:1');
      expect(options.showCursor, isTrue);

      final map = options.toMediaConstraintsMap();
      expect(map['deviceId'], {'exact': 'screen:1'});
      expect(map['cursor'], 'always');
    });

    test('カーソル無効なら never を渡す', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareShowCursor: false),
        sourceId: 'window:2',
      );
      expect(options.toMediaConstraintsMap()['cursor'], 'never');
    });

    test('mandatory に frameRate と解像度上限が入る', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(),
        sourceId: 'screen:1',
      );
      final mandatory =
          options.toMediaConstraintsMap()['mandatory'] as Map<String, dynamic>;
      expect(mandatory['frameRate'], 30.0);
      expect(mandatory['maxWidth'], 1920);
      expect(mandatory['maxHeight'], 1080);
    });

    test('元の解像度では解像度上限を付けない', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(
          screenShareResolution: ScreenShareResolution.source,
          screenShareFps: 24,
        ),
        sourceId: 'screen:1',
      );
      expect(options.maxWidth, isNull);
      expect(options.maxHeight, isNull);
      final mandatory =
          options.toMediaConstraintsMap()['mandatory'] as Map<String, dynamic>;
      expect(mandatory['frameRate'], 24.0);
      expect(mandatory.containsKey('maxWidth'), isFalse);
      expect(mandatory.containsKey('maxHeight'), isFalse);
    });

    test('システム音声とフレームレートの設定が反映される', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(
          screenShareResolution: ScreenShareResolution.p720,
          screenShareFps: 60,
          screenShareAudioEnabled: true,
        ),
        sourceId: 'screen:1',
      );
      expect(options.captureScreenAudio, isTrue);
      expect(options.maxFrameRate, 60.0);
      expect(options.maxWidth, 1280);
      expect(options.maxHeight, 720);
    });

    test('範囲外の fps はクランプしてから渡す', () {
      final low = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareFps: 1),
        sourceId: 'screen:1',
      );
      expect(low.maxFrameRate, kMinScreenShareFps.toDouble());

      final high = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareFps: 120),
        sourceId: 'screen:1',
      );
      expect(high.maxFrameRate, kMaxScreenShareFps.toDouble());
    });

    test('copyWith(captureScreenAudio: true) が型と制約を保持する', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(
          screenShareResolution: ScreenShareResolution.p1440,
          screenShareFps: 45,
          screenShareShowCursor: false,
        ),
        sourceId: 'screen:7',
      );
      final copied = options.copyWith(captureScreenAudio: true);

      expect(copied, isA<MvScreenShareCaptureOptions>());
      expect(copied.captureScreenAudio, isTrue);
      expect(copied.sourceId, 'screen:7');
      expect(copied.maxFrameRate, 45.0);
      expect(copied.maxWidth, 2560);
      expect(copied.maxHeight, 1440);
      expect(copied.showCursor, isFalse);
      expect(copied.toMediaConstraintsMap()['cursor'], 'never');
      final mandatory =
          copied.toMediaConstraintsMap()['mandatory'] as Map<String, dynamic>;
      expect(mandatory['maxWidth'], 2560);
      expect(mandatory['maxHeight'], 1440);
    });
  });

  group('buildScreenSharePublishOptions', () {
    test('simulcast なし・ビットレートと FPS・解像度優先を設定する', () {
      final options = buildScreenSharePublishOptions(
        const BroadcastSettings(
          screenShareFps: 24,
          screenShareBitrateKbps: 4500,
        ),
      );
      expect(options.simulcast, isFalse);
      expect(
        options.degradationPreference,
        lk.DegradationPreference.maintainResolution,
      );
      final encoding = options.screenShareEncoding;
      expect(encoding, isNotNull);
      expect(encoding!.maxBitrate, 4500000);
      expect(encoding.maxFramerate, 24);
    });

    test('範囲外の fps・ビットレートはクランプする', () {
      final low = buildScreenSharePublishOptions(
        const BroadcastSettings(screenShareFps: 0, screenShareBitrateKbps: 1),
      );
      expect(
        low.screenShareEncoding!.maxBitrate,
        kMinScreenShareBitrateKbps * 1000,
      );
      expect(low.screenShareEncoding!.maxFramerate, kMinScreenShareFps);

      final high = buildScreenSharePublishOptions(
        const BroadcastSettings(
          screenShareFps: 999,
          screenShareBitrateKbps: 999999,
        ),
      );
      expect(
        high.screenShareEncoding!.maxBitrate,
        kMaxScreenShareBitrateKbps * 1000,
      );
      expect(high.screenShareEncoding!.maxFramerate, kMaxScreenShareFps);
    });
  });

  group('WHIP のキャプチャ・配信オプション', () {
    test('リレーソース ID の判定', () {
      expect(isWhipRelaySourceId('whip-relay:abc123'), isTrue);
      expect(isWhipRelaySourceId('screen:1'), isFalse);
      expect(isWhipRelaySourceId(''), isFalse);
    });

    test('リレーソースは解像度上限・カーソル・フレームレートを付けない', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(
          screenShareResolution: ScreenShareResolution.p720,
          screenShareFps: 15,
          screenShareShowCursor: true,
        ),
        sourceId: 'whip-relay:42',
        whipAudio: true,
      );
      expect(options.sourceId, 'whip-relay:42');
      expect(options.captureScreenAudio, isTrue);
      expect(options.maxWidth, isNull);
      expect(options.maxHeight, isNull);
      expect(options.maxFrameRate, isNull);
      final map = options.toMediaConstraintsMap();
      expect(map['deviceId'], {'exact': 'whip-relay:42'});
      expect(map['mandatory'], isNot(contains('maxWidth')));
      expect(map['mandatory'], isNot(contains('frameRate')));
    });

    test('音声なしセッションなら captureScreenAudio は false', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareAudioEnabled: true),
        sourceId: 'whip-relay:42',
      );
      expect(options.captureScreenAudio, isFalse);
    });

    test('パススルー配信オプション (H.264)', () {
      final options = buildScreenSharePublishOptions(
        const BroadcastSettings(
          screenShareBitrateKbps: 6000,
          screenShareFps: 30,
        ),
        codec: WhipVideoCodec.h264,
      );
      expect(options.videoCodec, 'h264');
      expect(options.backupVideoCodec.enabled, isFalse);
      expect(options.simulcast, isFalse);
      expect(
        options.degradationPreference,
        lk.DegradationPreference.maintainResolution,
      );
      final encoding = options.screenShareEncoding;
      expect(encoding, isNotNull);
      expect(encoding!.maxBitrate, kWhipPassthroughMaxBitrate);
      expect(kWhipPassthroughMaxBitrate, kMaxScreenShareBitrateKbps * 1000);
      // 送信側がフレームを捨てないよう、設定のスライダー値は使わない。
      expect(encoding.maxBitrate, greaterThan(6000 * 1000));
      expect(encoding.maxFramerate, kWhipPassthroughMaxFramerate);
      expect(
        options.scalabilityMode,
        isNull,
        reason: 'AV1 の L1T1 補正は publish 後に行うため、ここでは指定しない',
      );
    });

    test('パススルー配信オプション (AV1)', () {
      final options = buildScreenSharePublishOptions(
        const BroadcastSettings(),
        codec: WhipVideoCodec.av1,
      );
      expect(options.videoCodec, 'av1');
      expect(options.backupVideoCodec.enabled, isFalse);
      expect(options.simulcast, isFalse);
    });

    test('コーデックなし (通常の共有) は配信コーデックを指定しない', () {
      final options = buildScreenSharePublishOptions(
        const BroadcastSettings(),
      );
      expect(options.videoCodec, isNot(anyOf('h264', 'av1')));
      expect(options.backupVideoCodec.enabled, isTrue);
    });
  });
}
