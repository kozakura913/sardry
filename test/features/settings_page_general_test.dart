// 設定画面の一般セクション（画像の自動読み込み条件・ボイスチャット・ウィンドウ設定）の Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/general_settings.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sardry/platform/notification_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockVoiceController extends Mock implements VoiceController {}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  late _MockClient client;
  late _MockVoiceController vc;

  setUpAll(() {
    registerFallbackValue(const AudioSettings());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
    when(() => client.userID).thenReturn(const UserId('@me:example.org'));
    when(() => client.deviceName).thenReturn('device');
    when(() => client.deviceID).thenReturn(const DeviceId('DEV1'));
    when(() => client.fetchOwnProfile()).thenAnswer(
      (_) async =>
          Profile(userId: const UserId('@me:example.org'), displayName: 'Me'),
    );
    vc = _MockVoiceController();
    when(() => vc.updateSettings(any())).thenAnswer((_) async {});
  });

  Future<ProviderContainer> pumpSettings(
    WidgetTester tester, {
    Size size = const Size(1000, 700),
    bool isMobile = true,
    bool isDesktop = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        voiceControllerProvider.overrideWithValue(vc),
        isMobilePlatformProvider.overrideWithValue(isMobile),
        isDesktopPlatformProvider.overrideWithValue(isDesktop),
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(generalSettingsProvider.future);
    await container.read(audioSettingsProvider.future);
    await container.read(notificationSettingsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('広い画面では「一般」が先頭・初期表示され、画像の読み込み条件を変更・永続化できる', (tester) async {
    final container = await pumpSettings(tester);

    expect(find.text(l10n.settingsSectionGeneral), findsOneWidget);
    expect(find.text(l10n.settingsGeneralImageLoadTitle), findsOneWidget);
    // 画像のアップロード設定はチャットセクションへ移動済みのため一般には表示されない。
    expect(find.text(l10n.settingsChatImageUploadTitle), findsNothing);
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.always,
    );

    final generalY = tester
        .getTopLeft(find.text(l10n.settingsSectionGeneral))
        .dy;
    final accountY = tester
        .getTopLeft(find.text(l10n.settingsSectionAccount))
        .dy;
    expect(generalY, lessThan(accountY));

    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.wifiOnly')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.wifiOnly,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('general_settings.v1'), contains('wifiOnly'));

    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.never')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.never,
    );
  });

  testWidgets('狭い画面でも「一般」サブページを開いて画像の読み込み条件を切り替えられる', (tester) async {
    final container = await pumpSettings(tester, size: const Size(500, 700));

    await tester.tap(find.text(l10n.settingsSectionGeneral));
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(AppBar, l10n.settingsSectionGeneral),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.wifiOnly')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.wifiOnly,
    );
  });

  testWidgets('モバイル以外では Wi-Fi 接続時のみを選択できず、常に自動・自動で読み込まないは選択できる', (
    tester,
  ) async {
    final container = await pumpSettings(tester, isMobile: false);

    expect(find.text(l10n.imageAutoLoadWifiOnlyMobileOnly), findsOneWidget);
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.always,
    );

    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.wifiOnly')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.always,
    );

    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.never')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.never,
    );

    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.always')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.always,
    );
  });

  testWidgets('保存済みの Wi-Fi 接続時のみ設定はモバイル以外でも選択中のまま維持される', (tester) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1':
          '{"imageAutoLoadMode":"wifiOnly","autoWatchVideoStreams":false}',
    });
    final container = await pumpSettings(tester, isMobile: false);

    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.wifiOnly,
    );
    expect(find.text(l10n.imageAutoLoadWifiOnlyMobileOnly), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.never')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.never,
    );
  });

  testWidgets('デスクトップでは「一般」に「閉じるとトレイに格納」が表示され、切り替え・永続化できる', (tester) async {
    final container = await pumpSettings(
      tester,
      isMobile: false,
      isDesktop: true,
    );

    final toggle = find.byKey(const Key('settings.closeToTray'));
    await tester.scrollUntilVisible(
      toggle,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsGeneralWindowTitle), findsOneWidget);
    expect(find.text(l10n.settingsGeneralCloseToTray), findsOneWidget);
    expect(find.text(l10n.settingsGeneralCloseToTraySub), findsOneWidget);
    expect(
      container.read(notificationSettingsProvider).value?.closeToTray,
      isTrue,
    );
    expect(tester.widget<Switch>(toggle).value, isTrue);

    final voiceY = tester
        .getTopLeft(find.text(l10n.settingsGeneralVoiceTitle))
        .dy;
    final windowY = tester
        .getTopLeft(find.text(l10n.settingsGeneralWindowTitle))
        .dy;
    expect(voiceY, lessThan(windowY));

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(notificationSettingsProvider).value?.closeToTray,
      isFalse,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('notification_settings.v1'),
      contains('"closeToTray":false'),
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(notificationSettingsProvider).value?.closeToTray,
      isTrue,
    );
    expect(
      prefs.getString('notification_settings.v1'),
      contains('"closeToTray":true'),
    );
  });

  testWidgets('非デスクトップでは「一般」に「閉じるとトレイに格納」を表示しない', (tester) async {
    await pumpSettings(tester, isMobile: true, isDesktop: false);

    await tester.scrollUntilVisible(
      find.byKey(const Key('settings.general.soundEffectVolume')),
      200,
      scrollable: find.byType(Scrollable).last,
    );

    expect(find.text(l10n.settingsGeneralWindowTitle), findsNothing);
    expect(find.byKey(const Key('settings.closeToTray')), findsNothing);
  });

  testWidgets('広い画面でボイスチャット映像配信の自動再生スイッチを切り替え・永続化できる', (tester) async {
    final container = await pumpSettings(tester);

    expect(find.text(l10n.settingsGeneralVoiceTitle), findsOneWidget);
    expect(
      find.text(l10n.settingsGeneralAutoWatchVideoStreams),
      findsOneWidget,
    );
    expect(
      container.read(generalSettingsProvider).value?.autoWatchVideoStreams,
      isFalse,
    );

    final toggle = find.byKey(const Key('settings.autoWatchVideoStreams'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.autoWatchVideoStreams,
      isTrue,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('general_settings.v1'),
      contains('"autoWatchVideoStreams":true'),
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.autoWatchVideoStreams,
      isFalse,
    );
  });

  testWidgets('狭い画面でも「一般」サブページから映像配信の自動再生スイッチを切り替えられる', (tester) async {
    final container = await pumpSettings(tester, size: const Size(500, 700));

    await tester.tap(find.text(l10n.settingsSectionGeneral));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const Key('settings.autoWatchVideoStreams'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.autoWatchVideoStreams,
      isTrue,
    );
  });

  testWidgets('一般セクションに効果音音量カードが表示され、スライダー操作で更新・永続化される', (tester) async {
    final container = await pumpSettings(tester);

    final cardFinder = find.byKey(
      const Key('settings.general.soundEffectVolume'),
    );
    await tester.scrollUntilVisible(
      cardFinder,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(cardFinder, findsOneWidget);
    expect(
      find.descendant(
        of: cardFinder,
        matching: find.text(l10n.voiceSoundEffectVolume),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cardFinder, matching: find.text('100%')),
      findsWidgets,
    );

    final sliderFinder = find.byKey(const Key('voiceSoundEffectVolume.slider'));
    final slider = tester.widget<Slider>(sliderFinder);
    expect(slider.value, 1.0);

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

    // 下限の 0% まで下げるとスライダー値と表示が 0% になる（左端目盛りと合わせて 2 件）。
    tester.widget<Slider>(sliderFinder).onChanged!(0.0);
    await tester.pump();
    expect(tester.widget<Slider>(sliderFinder).value, 0.0);
    expect(
      find.descendant(of: cardFinder, matching: find.text('30%')),
      findsNothing,
    );
    expect(
      find.descendant(of: cardFinder, matching: find.text('0%')),
      findsNWidgets(2),
    );

    // リセットボタンで 100% に戻せる。
    clearInteractions(vc);
    final resetFinder = find.byKey(const Key('voiceSoundEffectVolume.reset'));
    await tester.ensureVisible(resetFinder);
    await tester.tap(resetFinder);
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: cardFinder, matching: find.text('0%')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cardFinder, matching: find.text('100%')),
      findsNWidgets(2),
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
}
