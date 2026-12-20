// 設定画面の音声セクションへの直接入口（ボイスチャット画面の設定ボタン）の Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/ui/camera_settings_page.dart';
import 'package:sardry/features/voice/ui/voice_settings_page.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockVoiceController extends Mock implements VoiceController {}

class _FakeAudioSettings extends Fake implements AudioSettings {}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  late _MockVoiceController mockController;

  setUpAll(() {
    registerFallbackValue(_FakeAudioSettings());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockController = _MockVoiceController();
    when(() => mockController.audioDevicesChanged)
        .thenAnswer((_) => const Stream<void>.empty());
    when(() => mockController.inputLevelDb)
        .thenAnswer((_) => const Stream<double>.empty());
    when(() => mockController.listAudioDevices())
        .thenAnswer((_) async => const []);
    when(() => mockController.startMicTest()).thenAnswer((_) async {});
    when(() => mockController.stopMicTest()).thenAnswer((_) async {});
    when(() => mockController.updateSettings(any())).thenAnswer((_) async {});
  });

  void useViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  ProviderContainer useContainer() {
    final container = ProviderContainer(
      overrides: [
        voiceControllerProvider.overrideWithValue(mockController),
        voiceCameraUiSupportedProvider.overrideWithValue(false),
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Widget wrap(ProviderContainer container, Widget home) =>
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );

  testWidgets('狭い画面で initialSection: voice を指定するとメニューを挟まず音声設定を直接表示する', (
    tester,
  ) async {
    useViewport(tester, const Size(500, 700));
    final container = useContainer();

    await tester.pumpWidget(
      wrap(
        container,
        const SettingsPage(initialSection: SettingsSection.voice),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(AppBar, l10n.settingsSectionVoice),
      findsOneWidget,
    );
    expect(find.widgetWithText(AppBar, l10n.settingsTitle), findsNothing);
    expect(find.byType(VoiceSettingsPage), findsOneWidget);
    // 設定メニュー一覧の項目は表示されない。
    expect(find.text(l10n.settingsSectionNotifications), findsNothing);
    expect(find.text(l10n.settingsSectionAccount), findsNothing);
  });

  testWidgets('狭い画面で openSettings(section: voice) から開き戻るボタンで呼び出し元に戻れる', (
    tester,
  ) async {
    useViewport(tester, const Size(500, 700));
    final container = useContainer();

    await tester.pumpWidget(
      wrap(
        container,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                key: const Key('test.openVoiceSettings'),
                onPressed: () =>
                    openSettings(context, section: SettingsSection.voice),
                child: const Text('音声設定を開く'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('test.openVoiceSettings')));
    await tester.pumpAndSettle();

    expect(find.byType(VoiceSettingsPage), findsOneWidget);
    expect(
      find.widgetWithText(AppBar, l10n.settingsSectionVoice),
      findsOneWidget,
    );

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byType(VoiceSettingsPage), findsNothing);
    expect(find.text('音声設定を開く'), findsOneWidget);
  });

  testWidgets('狭い画面で非対応セクションを指定するとメニュー一覧へフォールバックする', (tester) async {
    useViewport(tester, const Size(500, 700));
    final container = useContainer();

    await tester.pumpWidget(
      wrap(
        container,
        const SettingsPage(initialSection: SettingsSection.camera),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, l10n.settingsTitle), findsOneWidget);
    expect(find.byType(CameraSettingsPage), findsNothing);
    expect(find.text(l10n.settingsSectionAccount), findsOneWidget);
    expect(find.text(l10n.settingsSectionVoice), findsOneWidget);
  });

  testWidgets('広い画面で initialSection: voice を指定するとサイドバーの音声が選択された状態で表示する', (
    tester,
  ) async {
    useViewport(tester, const Size(1000, 700));
    final container = useContainer();

    await tester.pumpWidget(
      wrap(
        container,
        const SettingsPage(initialSection: SettingsSection.voice),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, l10n.settingsTitle), findsOneWidget);
    expect(find.byType(VoiceSettingsPage), findsOneWidget);

    final voiceTile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, l10n.settingsSectionVoice),
    );
    expect(voiceTile.selected, isTrue);

    final accountTile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, l10n.settingsSectionAccount),
    );
    expect(accountTile.selected, isFalse);
  });
}
