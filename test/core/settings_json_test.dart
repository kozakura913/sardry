// 保存済み設定 JSON の形や型が不正なときに既定値へフォールバックすることの単体テスト（Issue #33）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/chat/chat_settings.dart';
import 'package:sardry/features/settings/general_settings.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/platform/notification_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AudioSettingsStore.load', () {
    Future<AudioSettings> loadWith(String raw) {
      SharedPreferences.setMockInitialValues({'audio_settings.v1': raw});
      return AudioSettingsStore().load();
    }

    test('壊れた JSON / Map 以外の JSON は既定値になる', () async {
      expect(await loadWith('{broken'), const AudioSettings());
      expect(await loadWith('[]'), const AudioSettings());
      expect(await loadWith('"text"'), const AudioSettings());
      expect(await loadWith('42'), const AudioSettings());
      expect(await loadWith('null'), const AudioSettings());
    });

    test('型が不正なフィールドだけ既定値にし、他のフィールドは保持する', () async {
      final s = await loadWith('''{
        "inputDeviceId": 1,
        "outputDeviceId": "speaker-1",
        "inputMode": "pushToTalk",
        "vadThresholdDb": "x",
        "pttKey": ["keyV"],
        "noiseSuppressionMode": false,
        "noiseSuppression": false,
        "inputGainDb": "6",
        "echoCancellation": "yes",
        "autoGainControl": false,
        "joinMuteMode": 3,
        "soundEffectVolume": "loud"
      }''');
      const d = AudioSettings();
      expect(s.inputDeviceId, isNull);
      expect(s.outputDeviceId, 'speaker-1');
      expect(s.inputMode, VoiceInputMode.pushToTalk);
      expect(s.vadThresholdDb, d.vadThresholdDb);
      expect(s.pttKey, d.pttKey);
      // noiseSuppressionMode が不正なら旧キー noiseSuppression を使う。
      expect(s.noiseSuppressionMode, NoiseSuppressionMode.off);
      expect(s.inputGainDb, d.inputGainDb);
      expect(s.echoCancellation, d.echoCancellation);
      expect(s.autoGainControl, isFalse);
      expect(s.joinMuteMode, d.joinMuteMode);
      expect(s.soundEffectVolume, d.soundEffectVolume);
    });

    test('soundEffectVolume は JSON 往復でき、欠落・不正値・範囲外を安全に扱う', () async {
      const d = AudioSettings();
      expect(d.soundEffectVolume, 1.0);
      expect(kDefaultSoundEffectVolume, 1.0);

      final quiet = d.copyWith(soundEffectVolume: 0.35);
      expect(quiet.soundEffectVolume, 0.35);
      expect(quiet.toJson()['soundEffectVolume'], 0.35);
      expect(AudioSettings.fromJson(quiet.toJson()).soundEffectVolume, 0.35);

      // 旧バージョン JSON（キー欠落）は既定値 1.0。
      final legacy = await loadWith('{"inputMode": "vad"}');
      expect(legacy.soundEffectVolume, 1.0);

      // 型不正・null は既定値 1.0。
      expect(
        (await loadWith('{"soundEffectVolume": "loud"}')).soundEffectVolume,
        1.0,
      );
      expect(
        (await loadWith('{"soundEffectVolume": null}')).soundEffectVolume,
        1.0,
      );

      // 範囲外はクランプする。
      expect(
        (await loadWith('{"soundEffectVolume": 1.5}')).soundEffectVolume,
        1.0,
      );
      expect(
        (await loadWith('{"soundEffectVolume": -0.5}')).soundEffectVolume,
        0.0,
      );
      expect(
        AudioSettings.fromJson(const {'soundEffectVolume': double.nan})
            .soundEffectVolume,
        1.0,
      );

      // copyWith も範囲内へクランプする。
      expect(d.copyWith(soundEffectVolume: 2.0).soundEffectVolume, 1.0);
      expect(d.copyWith(soundEffectVolume: -1.0).soundEffectVolume, 0.0);
    });

    test('旧キー noiseSuppression の型も不正なら既定のノイズ抑制モードになる', () async {
      final s = await loadWith('{"noiseSuppression": "off"}');
      expect(
        s.noiseSuppressionMode,
        const AudioSettings().noiseSuppressionMode,
      );
    });
  });

  group('BroadcastSettingsStore.load', () {
    Future<BroadcastSettings> loadWith(String raw) {
      SharedPreferences.setMockInitialValues({'broadcast_settings.v1': raw});
      return BroadcastSettingsStore().load();
    }

    test('保存キー broadcast_settings.v1 で往復できる', () async {
      SharedPreferences.setMockInitialValues({});
      const s = BroadcastSettings(frontCameraEnabled: false);
      await BroadcastSettingsStore().save(s);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('broadcast_settings.v1'), isNotNull);
      expect(await BroadcastSettingsStore().load(), s);
    });

    test('壊れた JSON / Map 以外の JSON は既定値になる', () async {
      for (final raw in ['{broken', '[]', '"text"', '42', 'null']) {
        expect(await loadWith(raw), const BroadcastSettings(), reason: raw);
      }
    });

    test('未知の enum や型が不正なフィールドだけ既定値にし、他は保持する', () async {
      final s = await loadWith('''{
        "backCameraEnabled": "yes",
        "frontCameraEnabled": false,
        "defaultCameraFacing": "sideways"
      }''');
      expect(s.backCameraEnabled, isTrue);
      expect(s.frontCameraEnabled, isFalse);
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });
  });

  group('NotificationSettingsNotifier.build', () {
    Future<NotificationSettings> loadWith(String raw) async {
      SharedPreferences.setMockInitialValues({'notification_settings.v1': raw});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      return c.read(notificationSettingsProvider.future);
    }

    List<bool> flags(NotificationSettings s) => [
      s.enabled,
      s.mentionsAndDmsOnly,
      s.playSound,
      s.closeToTray,
    ];

    test('壊れた JSON / Map 以外の JSON は既定値になる', () async {
      for (final raw in ['{broken', '[]', '[1, 2]', '"text"', 'true', 'null']) {
        expect(flags(await loadWith(raw)), [
          true,
          true,
          true,
          true,
        ], reason: raw);
      }
    });

    test('bool 以外のフィールドだけ既定値にし、他のフィールドは保持する', () async {
      final s = await loadWith(
        '{"enabled": "yes", "mentionsAndDmsOnly": false, "playSound": 0, "closeToTray": false}',
      );
      expect(flags(s), [true, false, true, false]);
    });
  });

  group('ChatSettingsNotifier.build', () {
    test('Map 以外の JSON や型が不正な sendKeyMode は既定値になる', () async {
      for (final raw in [
        '[]',
        '"text"',
        'null',
        '{"sendKeyMode": 1}',
        '{"sendKeyMode": ["ctrlEnter"]}',
      ]) {
        SharedPreferences.setMockInitialValues({'chat_settings.v1': raw});
        final c = ProviderContainer();
        addTearDown(c.dispose);
        expect(
          (await c.read(chatSettingsProvider.future)).sendKeyMode,
          SendKeyMode.enter,
          reason: raw,
        );
      }
    });
  });

  group('GeneralSettingsNotifier.build', () {
    test('Map 以外の JSON や型が不正な imageAutoLoadMode は既定値になる', () async {
      for (final raw in [
        '{broken',
        '[]',
        '"text"',
        'null',
        '{"imageAutoLoadMode": 1}',
        '{"imageAutoLoadMode": "unknown"}',
        '{"imageAutoLoadMode": ["wifiOnly"]}',
      ]) {
        SharedPreferences.setMockInitialValues({'general_settings.v1': raw});
        final c = ProviderContainer();
        addTearDown(c.dispose);
        expect(
          (await c.read(generalSettingsProvider.future)).imageAutoLoadMode,
          ImageAutoLoadMode.always,
          reason: raw,
        );
      }
    });

    test('autoWatchVideoStreams は JSON 往復でき、欠落・型不正は既定値 false になる', () async {
      const d = GeneralSettings();
      expect(d.autoWatchVideoStreams, isFalse);

      final enabled = d.copyWith(autoWatchVideoStreams: true);
      expect(enabled.toJson()['autoWatchVideoStreams'], isTrue);
      expect(
        GeneralSettings.fromJson(enabled.toJson()).autoWatchVideoStreams,
        isTrue,
      );

      for (final raw in [
        '{}',
        '{"imageAutoLoadMode": "wifiOnly"}',
        '{"autoWatchVideoStreams": "true"}',
        '{"autoWatchVideoStreams": 1}',
        '{"autoWatchVideoStreams": null}',
      ]) {
        SharedPreferences.setMockInitialValues({'general_settings.v1': raw});
        final c = ProviderContainer();
        addTearDown(c.dispose);
        expect(
          (await c.read(generalSettingsProvider.future)).autoWatchVideoStreams,
          isFalse,
          reason: raw,
        );
      }

      SharedPreferences.setMockInitialValues({
        'general_settings.v1':
            '{"imageAutoLoadMode": "never", "autoWatchVideoStreams": true}',
      });
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final loaded = await c.read(generalSettingsProvider.future);
      expect(loaded.imageAutoLoadMode, ImageAutoLoadMode.never);
      expect(loaded.autoWatchVideoStreams, isTrue);
    });

    test(
      '旧バージョン JSON（autoResizeUploadImages 欠落）は他の設定を保持しつつ既定で true になる',
      () async {
        SharedPreferences.setMockInitialValues({
          'general_settings.v1':
              '{"imageAutoLoadMode": "never", "autoWatchVideoStreams": true}',
        });
        final c = ProviderContainer();
        addTearDown(c.dispose);
        final loaded = await c.read(generalSettingsProvider.future);
        expect(loaded.imageAutoLoadMode, ImageAutoLoadMode.never);
        expect(loaded.autoWatchVideoStreams, isTrue);
        expect(loaded.autoResizeUploadImages, isTrue);
      },
    );

    test(
      'autoResizeUploadImages は既定で true、JSON 往復でき、欠落・型不正は true になる',
      () async {
        const d = GeneralSettings();
        expect(d.autoResizeUploadImages, isTrue);

        final disabled = d.copyWith(autoResizeUploadImages: false);
        expect(disabled.toJson()['autoResizeUploadImages'], isFalse);
        expect(
          GeneralSettings.fromJson(disabled.toJson()).autoResizeUploadImages,
          isFalse,
        );
        expect(
          GeneralSettings.fromJson(const {'autoResizeUploadImages': true})
              .autoResizeUploadImages,
          isTrue,
        );

        for (final raw in [
          '{}',
          '{"imageAutoLoadMode": "never"}',
          '{"autoResizeUploadImages": "false"}',
          '{"autoResizeUploadImages": 0}',
          '{"autoResizeUploadImages": null}',
        ]) {
          SharedPreferences.setMockInitialValues({'general_settings.v1': raw});
          final c = ProviderContainer();
          addTearDown(c.dispose);
          expect(
            (await c.read(generalSettingsProvider.future))
                .autoResizeUploadImages,
            isTrue,
            reason: raw,
          );
        }
      },
    );

    test('GeneralSettingsNotifier が autoResizeUploadImages を SharedPreferences へ保存・復元する', () async {
      SharedPreferences.setMockInitialValues({});
      final c1 = ProviderContainer();
      addTearDown(c1.dispose);
      expect(
        (await c1.read(generalSettingsProvider.future)).autoResizeUploadImages,
        isTrue,
      );

      await c1
          .read(generalSettingsProvider.notifier)
          .change((s) => s.copyWith(autoResizeUploadImages: false));
      expect(
        c1.read(generalSettingsProvider).value?.autoResizeUploadImages,
        isFalse,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('general_settings.v1'),
        contains('"autoResizeUploadImages":false'),
      );

      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      expect(
        (await c2.read(generalSettingsProvider.future)).autoResizeUploadImages,
        isFalse,
      );
    });

    test(
      'convertUploadImagesToWebp は既定で false、JSON 往復でき、欠落・型不正は false になる',
      () async {
        const d = GeneralSettings();
        expect(d.convertUploadImagesToWebp, isFalse);

        final enabled = d.copyWith(convertUploadImagesToWebp: true);
        expect(enabled.toJson()['convertUploadImagesToWebp'], isTrue);
        expect(
          GeneralSettings.fromJson(enabled.toJson()).convertUploadImagesToWebp,
          isTrue,
        );
        expect(
          GeneralSettings.fromJson(const {'convertUploadImagesToWebp': false})
              .convertUploadImagesToWebp,
          isFalse,
        );

        for (final raw in [
          '{}',
          '{"imageAutoLoadMode": "never"}',
          '{"convertUploadImagesToWebp": "true"}',
          '{"convertUploadImagesToWebp": 1}',
          '{"convertUploadImagesToWebp": null}',
        ]) {
          SharedPreferences.setMockInitialValues({'general_settings.v1': raw});
          final c = ProviderContainer();
          addTearDown(c.dispose);
          expect(
            (await c.read(generalSettingsProvider.future))
                .convertUploadImagesToWebp,
            isFalse,
            reason: raw,
          );
        }

        SharedPreferences.setMockInitialValues({
          'general_settings.v1':
              '{"imageAutoLoadMode": "never", "autoWatchVideoStreams": true}',
        });
        final c = ProviderContainer();
        addTearDown(c.dispose);
        final loaded = await c.read(generalSettingsProvider.future);
        expect(loaded.imageAutoLoadMode, ImageAutoLoadMode.never);
        expect(loaded.autoWatchVideoStreams, isTrue);
        expect(loaded.autoResizeUploadImages, isTrue);
        expect(loaded.convertUploadImagesToWebp, isFalse);
      },
    );

    test('GeneralSettingsNotifier が convertUploadImagesToWebp を SharedPreferences へ保存・復元する', () async {
      SharedPreferences.setMockInitialValues({});
      final c1 = ProviderContainer();
      addTearDown(c1.dispose);
      expect(
        (await c1.read(generalSettingsProvider.future))
            .convertUploadImagesToWebp,
        isFalse,
      );

      await c1
          .read(generalSettingsProvider.notifier)
          .change((s) => s.copyWith(convertUploadImagesToWebp: true));
      expect(
        c1.read(generalSettingsProvider).value?.convertUploadImagesToWebp,
        isTrue,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('general_settings.v1'),
        contains('"convertUploadImagesToWebp":true'),
      );

      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      expect(
        (await c2.read(generalSettingsProvider.future))
            .convertUploadImagesToWebp,
        isTrue,
      );
    });
  });
}
