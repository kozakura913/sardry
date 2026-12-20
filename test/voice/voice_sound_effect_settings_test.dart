// 効果音音量設定（一般設定へ移動済み）の Widget テスト。

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/settings/settings_general_section.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/ui/voice_settings_page.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockVoiceController extends Mock implements VoiceController {}

void main() {
  late _MockVoiceController vc;

  setUpAll(() {
    registerFallbackValue(const AudioSettings());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'audio_settings.v1': jsonEncode(
        const AudioSettings(soundEffectVolume: 0.5).toJson(),
      ),
    });
    vc = _MockVoiceController();
    when(() => vc.settings).thenReturn(const AudioSettings());
    when(() => vc.audioDevicesChanged).thenAnswer((_) => const Stream.empty());
    when(() => vc.inputLevelDb).thenAnswer((_) => const Stream.empty());
    when(() => vc.listAudioDevices()).thenAnswer((_) async => const []);
    when(() => vc.startMicTest()).thenAnswer((_) async {});
    when(() => vc.stopMicTest()).thenAnswer((_) async {});
    when(() => vc.updateSettings(any())).thenAnswer((_) async {});
  });

  Future<void> pumpVoiceSettingsPage(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [voiceControllerProvider.overrideWithValue(vc)],
        child: MaterialApp(
          theme: buildMvTheme(),
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: VoiceSettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<ProviderContainer> pumpGeneralSection(WidgetTester tester) async {
    final container = ProviderContainer(
      overrides: [voiceControllerProvider.overrideWithValue(vc)],
    );
    addTearDown(container.dispose);
    await container.read(audioSettingsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildMvTheme(),
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: SettingsGeneralSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('音声設定ページには効果音音量カードが表示されない', (tester) async {
    await pumpVoiceSettingsPage(tester);

    // 最下部までスクロールして、効果音音量カードが存在しないことを確認する。
    await tester.scrollUntilVisible(
      find.byKey(const Key('voiceSettings.joinMuteMode')),
      300,
    );
    expect(
      find.byKey(const Key('settings.general.soundEffectVolume')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('voiceSettings.soundEffectVolume')),
      findsNothing,
    );
    expect(
      find.text(
        lookupAppLocalizations(const Locale('ja')).voiceSoundEffectVolume,
      ),
      findsNothing,
    );
  });

  testWidgets('一般セクションの効果音音量スライダーを動かすと AudioSettings が更新され、100% に戻せる', (
    tester,
  ) async {
    final container = await pumpGeneralSection(tester);

    final cardFinder = find.byKey(
      const Key('settings.general.soundEffectVolume'),
    );
    await tester.scrollUntilVisible(cardFinder, 200);
    expect(cardFinder, findsOneWidget);

    final l10n = lookupAppLocalizations(const Locale('ja'));
    expect(
      find.descendant(
        of: cardFinder,
        matching: find.text(l10n.voiceSoundEffectVolume),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cardFinder, matching: find.text('50%')),
      findsOneWidget,
    );

    final sliderFinder = find.byKey(const Key('voiceSoundEffectVolume.slider'));
    final slider = tester.widget<Slider>(sliderFinder);
    expect(slider.value, 0.5);

    slider.onChanged!(0.3);
    await tester.pump();
    expect(
      find.descendant(of: cardFinder, matching: find.text('30%')),
      findsOneWidget,
    );
    slider.onChangeEnd!(0.3);
    await tester.pumpAndSettle();

    expect(
      container.read(audioSettingsProvider).value?.soundEffectVolume,
      closeTo(0.3, 1e-9),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('audio_settings.v1'),
      contains('"soundEffectVolume":0.3'),
    );
    verify(
      () => vc.updateSettings(
        any(
          that: isA<AudioSettings>().having(
            (s) => s.soundEffectVolume,
            'soundEffectVolume',
            closeTo(0.3, 1e-9),
          ),
        ),
      ),
    ).called(greaterThanOrEqualTo(1));

    final resetFinder = find.byKey(const Key('voiceSoundEffectVolume.reset'));
    await tester.ensureVisible(resetFinder);
    await tester.tap(resetFinder);
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: cardFinder, matching: find.text('100%')),
      findsWidgets,
    );
    expect(container.read(audioSettingsProvider).value?.soundEffectVolume, 1.0);
    verify(
      () => vc.updateSettings(
        any(
          that: isA<AudioSettings>().having(
            (s) => s.soundEffectVolume,
            'soundEffectVolume',
            1.0,
          ),
        ),
      ),
    ).called(greaterThanOrEqualTo(1));
  });

  testWidgets('0% まで下げるとスライダーと表示が 0% になる', (tester) async {
    await pumpGeneralSection(tester);

    final cardFinder = find.byKey(
      const Key('settings.general.soundEffectVolume'),
    );
    await tester.scrollUntilVisible(cardFinder, 200);
    final slider = tester.widget<Slider>(
      find.byKey(const Key('voiceSoundEffectVolume.slider')),
    );
    slider.onChanged!(0.0);
    await tester.pump();
    expect(
      find.descendant(of: cardFinder, matching: find.text('0%')),
      findsWidgets,
    );
  });
}
