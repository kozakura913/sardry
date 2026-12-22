// 配信設定（カメラの有効な向き・初期カメラ向き・画面共有）のモデルと JSON
// 後方互換、画面共有のキャプチャ／配信オプション構築のテスト。

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/screen_share_options.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';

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
    test('既定は 1080p / 30fps / 3000kbps / 音声なし / カーソルあり / VP8', () {
      const s = BroadcastSettings();
      expect(s.screenShareResolution, ScreenShareResolution.p1080);
      expect(s.screenShareFps, 30);
      expect(s.screenShareBitrateKbps, 3000);
      expect(s.screenShareAudioEnabled, isFalse);
      expect(s.screenShareShowCursor, isTrue);
      expect(s.screenShareCodec, ScreenShareCodec.vp8);
    });

    test('範囲定数とクランプ関数の範囲が一致する', () {
      expect(kMinScreenShareFps, 5);
      expect(kMaxScreenShareFps, 60);
      expect(kScreenShareFpsOptions, [5, 30, 60]);
      expect(kMinScreenShareBitrateKbps, 500);
      expect(kMaxScreenShareBitrateKbps, 20000);
      expect(clampScreenShareFps(0), kMinScreenShareFps);
      expect(clampScreenShareFps(1000), kMaxScreenShareFps);
      expect(clampScreenShareBitrateKbps(0), kMinScreenShareBitrateKbps);
      expect(clampScreenShareBitrateKbps(999999), kMaxScreenShareBitrateKbps);
    });

    test('fps は 5 / 30 / 60 のうち最も近い値へ正規化し、同距離なら小さい方', () {
      expect(clampScreenShareFps(-10), 5);
      expect(clampScreenShareFps(4), 5);
      expect(clampScreenShareFps(5), 5);
      expect(clampScreenShareFps(17), 5);
      expect(clampScreenShareFps(18), 30);
      expect(clampScreenShareFps(24), 30);
      expect(clampScreenShareFps(30), 30);
      expect(clampScreenShareFps(44), 30);
      expect(clampScreenShareFps(45), 30);
      expect(clampScreenShareFps(46), 60);
      expect(clampScreenShareFps(60), 60);
      expect(clampScreenShareFps(120), 60);
    });
  });

  group('BroadcastSettings 画面共有の JSON', () {
    test('toJson / fromJson を往復できる', () {
      const s = BroadcastSettings(
        screenShareResolution: ScreenShareResolution.p2160,
        screenShareFps: 60,
        screenShareBitrateKbps: 20000,
        screenShareAudioEnabled: true,
        screenShareShowCursor: false,
        screenShareCodec: ScreenShareCodec.vp9,
      );
      final json = s.toJson();
      expect(json['screenShareResolution'], 'p2160');
      expect(json['screenShareFps'], 60);
      expect(json['screenShareBitrateKbps'], 20000);
      expect(json['screenShareAudioEnabled'], isTrue);
      expect(json['screenShareShowCursor'], isFalse);
      expect(json['screenShareCodec'], 'vp9');
      expect(json.containsKey('screenShareCustomWidth'), isFalse);
      expect(json.containsKey('screenShareCustomHeight'), isFalse);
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
      expect(s.screenShareCodec, ScreenShareCodec.vp8);
    });

    test('未知の名前・型不正は既定値になる', () {
      final unknown = BroadcastSettings.fromJson(const {
        'screenShareResolution': 'custom',
        'screenShareCodec': 'mpeg2',
      });
      expect(unknown.screenShareResolution, ScreenShareResolution.p1080);
      expect(unknown.screenShareCodec, ScreenShareCodec.vp8);
      // 扱わないコーデック（AV1・H.265）も既定の VP8 になる。
      for (final name in ['av1', 'h265']) {
        expect(
          BroadcastSettings.fromJson({'screenShareCodec': name})
              .screenShareCodec,
          ScreenShareCodec.vp8,
        );
      }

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

    test('保存済みの任意 fps は 5 / 30 / 60 に正規化する', () {
      expect(
        BroadcastSettings.fromJson(const {'screenShareFps': 24}).screenShareFps,
        30,
      );
      expect(
        BroadcastSettings.fromJson(const {'screenShareFps': 45}).screenShareFps,
        30,
      );
      expect(
        BroadcastSettings.fromJson(const {'screenShareFps': 50}).screenShareFps,
        60,
      );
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

    test('保存済みの 20000 kbps 超は 20000 にクランプする', () {
      final s = BroadcastSettings.fromJson(const {
        'screenShareBitrateKbps': 50000,
      });
      expect(s.screenShareBitrateKbps, 20000);
    });

    test('copyWith で範囲外を指定してもクランプ・正規化する', () {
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

      expect(
        const BroadcastSettings().copyWith(screenShareFps: 45).screenShareFps,
        30,
      );
      expect(
        const BroadcastSettings().copyWith(screenShareFps: 24).screenShareFps,
        30,
      );
      expect(
        const BroadcastSettings().copyWith(screenShareFps: 50).screenShareFps,
        60,
      );
    });
  });

  group('recommendedScreenShareBitrateKbps', () {
    test('1080p / 30fps / H.264 を基準 5000 kbps とする', () {
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p1080,
          fps: 30,
          codec: ScreenShareCodec.h264,
        ),
        5000,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.source,
          fps: 30,
          codec: ScreenShareCodec.h264,
        ),
        5000,
      );
    });

    test('解像度・FPS・コーデックの組み合わせで期待する推奨値を返す', () {
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p480,
          fps: 30,
          codec: ScreenShareCodec.h264,
        ),
        1500,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p720,
          fps: 30,
          codec: ScreenShareCodec.h264,
        ),
        2500,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p1080,
          fps: 30,
          codec: ScreenShareCodec.vp8,
        ),
        4500,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p1080,
          fps: 30,
          codec: ScreenShareCodec.vp9,
        ),
        3500,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p1080,
          fps: 60,
          codec: ScreenShareCodec.h264,
        ),
        7500,
      );
      // 100 kbps 刻み丸め境界（5250 -> 5300, 2625 -> 2600）。
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p1080,
          fps: 60,
          codec: ScreenShareCodec.vp9,
        ),
        5300,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p720,
          fps: 60,
          codec: ScreenShareCodec.vp9,
        ),
        2600,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p1440,
          fps: 60,
          codec: ScreenShareCodec.vp9,
        ),
        8400,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p2160,
          fps: 60,
          codec: ScreenShareCodec.h264,
        ),
        kMaxScreenShareBitrateKbps,
      );
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p480,
          fps: 5,
          codec: ScreenShareCodec.vp9,
        ),
        kMinScreenShareBitrateKbps,
      );
    });

    test('範囲外 FPS も正規化して計算し、全組み合わせが刻み幅と許容範囲に収まる', () {
      expect(
        recommendedScreenShareBitrateKbps(
          resolution: ScreenShareResolution.p1080,
          fps: 24,
          codec: ScreenShareCodec.h264,
        ),
        5000,
      );

      const orderedResolutions = [
        ScreenShareResolution.p480,
        ScreenShareResolution.p720,
        ScreenShareResolution.p1080,
        ScreenShareResolution.p1440,
        ScreenShareResolution.p2160,
      ];
      for (final r in ScreenShareResolution.values) {
        for (final fps in kScreenShareFpsOptions) {
          for (final codec in ScreenShareCodec.values) {
            final v = recommendedScreenShareBitrateKbps(
              resolution: r,
              fps: fps,
              codec: codec,
            );
            expect(
              v,
              inInclusiveRange(
                kMinScreenShareBitrateKbps,
                kMaxScreenShareBitrateKbps,
              ),
            );
            expect(v % kScreenShareBitrateStepKbps, 0);
          }
          final vp9 = recommendedScreenShareBitrateKbps(
            resolution: r,
            fps: fps,
            codec: ScreenShareCodec.vp9,
          );
          final vp8 = recommendedScreenShareBitrateKbps(
            resolution: r,
            fps: fps,
            codec: ScreenShareCodec.vp8,
          );
          final h264 = recommendedScreenShareBitrateKbps(
            resolution: r,
            fps: fps,
            codec: ScreenShareCodec.h264,
          );
          expect(vp9, lessThanOrEqualTo(vp8));
          expect(vp8, lessThanOrEqualTo(h264));
        }
      }
      for (final codec in ScreenShareCodec.values) {
        for (final r in ScreenShareResolution.values) {
          for (var i = 1; i < kScreenShareFpsOptions.length; i++) {
            final prev = recommendedScreenShareBitrateKbps(
              resolution: r,
              fps: kScreenShareFpsOptions[i - 1],
              codec: codec,
            );
            final next = recommendedScreenShareBitrateKbps(
              resolution: r,
              fps: kScreenShareFpsOptions[i],
              codec: codec,
            );
            expect(next, greaterThanOrEqualTo(prev));
          }
        }
        for (final fps in kScreenShareFpsOptions) {
          for (var i = 1; i < orderedResolutions.length; i++) {
            final prev = recommendedScreenShareBitrateKbps(
              resolution: orderedResolutions[i - 1],
              fps: fps,
              codec: codec,
            );
            final next = recommendedScreenShareBitrateKbps(
              resolution: orderedResolutions[i],
              fps: fps,
              codec: codec,
            );
            expect(next, greaterThanOrEqualTo(prev));
          }
        }
      }
    });
  });

  group('ScreenShareResolution の上限解像度', () {
    test('source は制限なしで null', () {
      expect(ScreenShareResolution.source.maxWidth, isNull);
      expect(ScreenShareResolution.source.maxHeight, isNull);
    });

    test('480p〜2160p の幅・高さ', () {
      expect(ScreenShareResolution.p480.maxWidth, 854);
      expect(ScreenShareResolution.p480.maxHeight, 480);
      expect(ScreenShareResolution.p720.maxWidth, 1280);
      expect(ScreenShareResolution.p720.maxHeight, 720);
      expect(ScreenShareResolution.p1080.maxWidth, 1920);
      expect(ScreenShareResolution.p1080.maxHeight, 1080);
      expect(ScreenShareResolution.p1440.maxWidth, 2560);
      expect(ScreenShareResolution.p1440.maxHeight, 1440);
      expect(ScreenShareResolution.p2160.maxWidth, 3840);
      expect(ScreenShareResolution.p2160.maxHeight, 2160);
    });

    test('プリセットのみでカスタム解像度は無い', () {
      expect(ScreenShareResolution.values, [
        ScreenShareResolution.source,
        ScreenShareResolution.p480,
        ScreenShareResolution.p720,
        ScreenShareResolution.p1080,
        ScreenShareResolution.p1440,
        ScreenShareResolution.p2160,
      ]);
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
          screenShareFps: 60,
        ),
        sourceId: 'screen:1',
      );
      expect(options.maxWidth, isNull);
      expect(options.maxHeight, isNull);
      final mandatory =
          options.toMediaConstraintsMap()['mandatory'] as Map<String, dynamic>;
      expect(mandatory['frameRate'], 60.0);
      expect(mandatory.containsKey('maxWidth'), isFalse);
      expect(mandatory.containsKey('maxHeight'), isFalse);
    });

    test('プリセット解像度ごとに maxWidth / maxHeight の制約が入る', () {
      for (final resolution in ScreenShareResolution.values) {
        final options = buildScreenShareCaptureOptions(
          BroadcastSettings(screenShareResolution: resolution),
          sourceId: 'screen:1',
        );
        expect(options.maxWidth, resolution.maxWidth, reason: resolution.name);
        expect(
          options.maxHeight,
          resolution.maxHeight,
          reason: resolution.name,
        );
        final mandatory =
            options.toMediaConstraintsMap()['mandatory']
                as Map<String, dynamic>;
        expect(
          mandatory['maxWidth'],
          resolution.maxWidth,
          reason: resolution.name,
        );
        expect(
          mandatory['maxHeight'],
          resolution.maxHeight,
          reason: resolution.name,
        );
      }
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

    test('fps は 5 / 30 / 60 に正規化してから渡す', () {
      final low = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareFps: 1),
        sourceId: 'screen:1',
      );
      expect(low.maxFrameRate, kMinScreenShareFps.toDouble());

      final middle = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareFps: 45),
        sourceId: 'screen:1',
      );
      expect(middle.maxFrameRate, 30.0);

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
          screenShareFps: 60,
          screenShareShowCursor: false,
        ),
        sourceId: 'screen:7',
      );
      final copied = options.copyWith(captureScreenAudio: true);

      expect(copied, isA<MvScreenShareCaptureOptions>());
      expect(copied.captureScreenAudio, isTrue);
      expect(copied.sourceId, 'screen:7');
      expect(copied.maxFrameRate, 60.0);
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
          screenShareFps: 60,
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
      expect(encoding.maxFramerate, 60);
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
      expect(high.screenShareEncoding!.maxBitrate, 20000 * 1000);
      expect(high.screenShareEncoding!.maxFramerate, kMaxScreenShareFps);
    });

    test('任意 fps は 5 / 30 / 60 に正規化する', () {
      expect(
        buildScreenSharePublishOptions(
          const BroadcastSettings(screenShareFps: 45),
        ).screenShareEncoding!.maxFramerate,
        30,
      );
      expect(
        buildScreenSharePublishOptions(
          const BroadcastSettings(screenShareFps: 50),
        ).screenShareEncoding!.maxFramerate,
        60,
      );
    });

    test('選んだコーデックで配信し、どのコーデックでも backup codec は使わない', () {
      for (final codec in ScreenShareCodec.values) {
        final options = buildScreenSharePublishOptions(
          BroadcastSettings(screenShareCodec: codec),
        );
        expect(options.videoCodec, codec.name);
        expect(options.backupVideoCodec.enabled, isFalse, reason: codec.name);
      }
    });
  });

  group('classifyCameraNetwork', () {
    test('Wi-Fi や有線を含む場合は Wi-Fi 扱いになる', () {
      expect(
        classifyCameraNetwork([ConnectivityResult.wifi]),
        CameraNetworkType.wifi,
      );
      expect(
        classifyCameraNetwork([ConnectivityResult.ethernet]),
        CameraNetworkType.wifi,
      );
      expect(
        classifyCameraNetwork([
          ConnectivityResult.wifi,
          ConnectivityResult.vpn,
        ]),
        CameraNetworkType.wifi,
      );
      expect(
        classifyCameraNetwork([
          ConnectivityResult.wifi,
          ConnectivityResult.mobile,
        ]),
        CameraNetworkType.wifi,
      );
    });

    test('Wi-Fi を含まずモバイル回線を含む場合はモバイル扱いになる', () {
      expect(
        classifyCameraNetwork([ConnectivityResult.mobile]),
        CameraNetworkType.mobile,
      );
      expect(
        classifyCameraNetwork([
          ConnectivityResult.mobile,
          ConnectivityResult.vpn,
        ]),
        CameraNetworkType.mobile,
      );
    });

    test('空や none の場合は tryClassify が null、classify は Wi-Fi にフォールバックする', () {
      expect(tryClassifyCameraNetwork(const []), isNull);
      expect(tryClassifyCameraNetwork([ConnectivityResult.none]), isNull);
      expect(classifyCameraNetwork(const []), CameraNetworkType.wifi);
      expect(
        classifyCameraNetwork([ConnectivityResult.none]),
        CameraNetworkType.wifi,
      );
    });
  });

  group('BroadcastSettings カメラ画質設定', () {
    test('既定では Wi-Fi 720p/3000kbps、モバイル 720p/1200kbps', () {
      const s = BroadcastSettings();
      expect(s.cameraWifiQuality, kDefaultCameraWifiQuality);
      expect(s.cameraWifiQuality.resolution, CameraResolution.p720);
      expect(s.cameraWifiQuality.bitrateKbps, 3000);

      expect(s.cameraMobileQuality, kDefaultCameraMobileQuality);
      expect(s.cameraMobileQuality.resolution, CameraResolution.p720);
      expect(s.cameraMobileQuality.bitrateKbps, 1200);
    });

    test('withCameraQuality と copyWith が回線別にクランプして更新する', () {
      final s = const BroadcastSettings()
          .withCameraQuality(
            CameraNetworkType.wifi,
            const CameraQualityProfile(
              resolution: CameraResolution.p1080,
              bitrateKbps: 100,
            ),
          )
          .withCameraQuality(
            CameraNetworkType.mobile,
            const CameraQualityProfile(
              resolution: CameraResolution.p480,
              bitrateKbps: 20000,
            ),
          );

      expect(s.cameraWifiQuality.resolution, CameraResolution.p1080);
      expect(s.cameraWifiQuality.bitrateKbps, kMinCameraBitrateKbps);

      expect(s.cameraMobileQuality.resolution, CameraResolution.p480);
      expect(s.cameraMobileQuality.bitrateKbps, kMaxCameraBitrateKbps);

      // モバイル回線でも下限は Wi-Fi と同じ kMinCameraBitrateKbps にクランプされる。
      final low = const BroadcastSettings().withCameraQuality(
        CameraNetworkType.mobile,
        const CameraQualityProfile(bitrateKbps: 100),
      );
      expect(low.cameraMobileQuality.bitrateKbps, kMinCameraBitrateKbps);
      expect(kMinCameraBitrateKbps, 500);
      expect(kMaxCameraBitrateKbps, 10000);
    });

    test('JSON 往復と旧 JSON・型不正時のフォールバック', () {
      final original = const BroadcastSettings()
          .withCameraQuality(
            CameraNetworkType.wifi,
            const CameraQualityProfile(
              resolution: CameraResolution.p1080,
              bitrateKbps: 5000,
            ),
          )
          .withCameraQuality(
            CameraNetworkType.mobile,
            const CameraQualityProfile(
              resolution: CameraResolution.p480,
              bitrateKbps: 800,
            ),
          );
      final restored = BroadcastSettings.fromJson(original.toJson());
      expect(restored, original);
      // フレームレートは固定値のためカメラ画質の JSON に含めない。
      final wifiJson =
          original.toJson()['cameraWifiQuality'] as Map<String, Object?>;
      expect(wifiJson.containsKey('fps'), isFalse);

      // 旧 JSON（カメラ画質キーなし）は既定値にフォールバックする。
      final legacy = BroadcastSettings.fromJson({
        'backCameraEnabled': true,
        'frontCameraEnabled': false,
      });
      expect(legacy.cameraWifiQuality, kDefaultCameraWifiQuality);
      expect(legacy.cameraMobileQuality, kDefaultCameraMobileQuality);

      // 型不正・範囲外は安全にフォールバック／クランプする。
      final broken = BroadcastSettings.fromJson({
        'cameraWifiQuality': 'invalid',
        'cameraMobileQuality': {'resolution': 'unknown', 'bitrateKbps': 50},
      });
      expect(broken.cameraWifiQuality, kDefaultCameraWifiQuality);
      expect(broken.cameraMobileQuality.resolution, CameraResolution.p720);
      expect(broken.cameraMobileQuality.bitrateKbps, kMinCameraBitrateKbps);
    });
  });

  group('buildCameraCaptureOptions / buildCameraPublishOptions', () {
    test('回線種別に応じた解像度・ビットレートと固定 30fps・simulcast:false を組み立てる', () {
      final settings = const BroadcastSettings()
          .withCameraQuality(
            CameraNetworkType.wifi,
            const CameraQualityProfile(
              resolution: CameraResolution.p1080,
              bitrateKbps: 6000,
            ),
          )
          .withCameraQuality(
            CameraNetworkType.mobile,
            const CameraQualityProfile(
              resolution: CameraResolution.p480,
              bitrateKbps: 900,
            ),
          );

      final wifiCapture = buildCameraCaptureOptions(
        settings,
        facing: VoiceCameraFacing.front,
        network: CameraNetworkType.wifi,
      );
      expect(wifiCapture.cameraPosition, lk.CameraPosition.front);
      expect(wifiCapture.maxFrameRate, isNull);
      expect(
        wifiCapture.params.dimensions,
        const lk.VideoDimensions(1920, 1080),
      );
      expect(wifiCapture.params.encoding?.maxFramerate, 30);
      expect(wifiCapture.params.encoding?.maxBitrate, 6000000);

      final wifiPublish = buildCameraPublishOptions(
        settings,
        network: CameraNetworkType.wifi,
      );
      expect(wifiPublish.simulcast, isFalse);
      expect(
        wifiPublish.degradationPreference,
        lk.DegradationPreference.balanced,
      );
      expect(wifiPublish.videoEncoding?.maxBitrate, 6000000);
      expect(wifiPublish.videoEncoding?.maxFramerate, kCameraFps);

      final mobileCapture = buildCameraCaptureOptions(
        settings,
        facing: VoiceCameraFacing.back,
        network: CameraNetworkType.mobile,
      );
      expect(mobileCapture.cameraPosition, lk.CameraPosition.back);
      expect(
        mobileCapture.params.dimensions,
        const lk.VideoDimensions(854, 480),
      );
      expect(mobileCapture.params.encoding?.maxFramerate, kCameraFps);

      final mobilePublish = buildCameraPublishOptions(
        settings,
        network: CameraNetworkType.mobile,
      );
      expect(mobilePublish.simulcast, isFalse);
      expect(mobilePublish.videoEncoding?.maxBitrate, 900000);
      expect(mobilePublish.videoEncoding?.maxFramerate, kCameraFps);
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
      // ビットレートは OBS の設定に従うため、アプリのスライダー上限とは
      // 切り離しておく (未指定にすると libwebrtc の既定 2500 kbps になる)。
      // livekit_client は画面共有の x-google-start-bitrate に maxBitrate の
      // 90% を入れるため、過大にならない 30 Mbps に抑える。
      expect(kWhipPassthroughMaxBitrate, 30 * 1000 * 1000);
      expect(
        kWhipPassthroughMaxBitrate,
        greaterThan(kMaxScreenShareBitrateKbps * 1000),
      );
      // 送信側がフレームを捨てないよう、設定のスライダー値は使わない。
      expect(encoding.maxBitrate, greaterThan(6000 * 1000));
      expect(encoding.maxFramerate, kWhipPassthroughMaxFramerate);
      expect(encoding.maxFramerate, greaterThanOrEqualTo(240));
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

    test('設定で選んだ配信コーデックではなく OBS が送るコーデックを使う', () {
      final options = buildScreenSharePublishOptions(
        const BroadcastSettings(screenShareCodec: ScreenShareCodec.vp9),
        codec: WhipVideoCodec.h264,
      );
      expect(options.videoCodec, 'h264');
      expect(options.backupVideoCodec.enabled, isFalse);
    });
  });
}
