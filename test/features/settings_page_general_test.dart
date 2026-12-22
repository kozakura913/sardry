// 設定画面の一般セクション（画像の自動読み込み条件・効果音音量）の Widget テスト。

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
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(generalSettingsProvider.future);
    await container.read(audioSettingsProvider.future);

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

  testWidgets('画像のアップロード自動リサイズスイッチを切り替え・永続化できる', (tester) async {
    final container = await pumpSettings(tester);

    expect(find.text(l10n.settingsGeneralImageUploadTitle), findsOneWidget);
    expect(
      find.text(l10n.settingsGeneralAutoResizeUploadImages),
      findsOneWidget,
    );
    expect(
      find.text(l10n.settingsGeneralAutoResizeUploadImagesSub),
      findsOneWidget,
    );
    expect(
      container.read(generalSettingsProvider).value?.autoResizeUploadImages,
      isTrue,
    );

    final toggle = find.byKey(const Key('settings.autoResizeUploadImages'));
    await tester.ensureVisible(toggle);
    final switchWidget = tester.widget<Switch>(toggle);
    expect(switchWidget.value, isTrue);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.autoResizeUploadImages,
      isFalse,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('general_settings.v1'),
      contains('"autoResizeUploadImages":false'),
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.autoResizeUploadImages,
      isTrue,
    );
  });

  testWidgets('JPEG・PNG を WebP に変換してアップロードするスイッチを切り替え・永続化できる', (tester) async {
    final container = await pumpSettings(tester);

    expect(
      find.text(l10n.settingsGeneralConvertUploadImagesToWebp),
      findsOneWidget,
    );
    expect(
      find.text(l10n.settingsGeneralConvertUploadImagesToWebpSub),
      findsOneWidget,
    );
    expect(
      container.read(generalSettingsProvider).value?.convertUploadImagesToWebp,
      isFalse,
    );

    final toggle = find.byKey(const Key('settings.convertUploadImagesToWebp'));
    await tester.ensureVisible(toggle);
    final switchWidget = tester.widget<Switch>(toggle);
    expect(switchWidget.value, isFalse);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.convertUploadImagesToWebp,
      isTrue,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('general_settings.v1'),
      contains('"convertUploadImagesToWebp":true'),
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.convertUploadImagesToWebp,
      isFalse,
    );
  });

  testWidgets('狭い画面でも「一般」サブページから WebP 変換スイッチを切り替えられる', (tester) async {
    final container = await pumpSettings(tester, size: const Size(500, 700));

    await tester.tap(find.text(l10n.settingsSectionGeneral));
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(AppBar, l10n.settingsSectionGeneral),
      findsOneWidget,
    );
    final toggle = find.byKey(const Key('settings.convertUploadImagesToWebp'));
    await tester.ensureVisible(toggle);
    expect(
      find.text(l10n.settingsGeneralConvertUploadImagesToWebp),
      findsOneWidget,
    );
    final switchWidget = tester.widget<Switch>(toggle);
    expect(switchWidget.value, isFalse);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.convertUploadImagesToWebp,
      isTrue,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('general_settings.v1'),
      contains('"convertUploadImagesToWebp":true'),
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.convertUploadImagesToWebp,
      isFalse,
    );
  });

  testWidgets('画像のアップロードセクションは画像の読み込みの直後に表示される', (tester) async {
    await pumpSettings(tester);

    final imageLoadY = tester
        .getTopLeft(find.text(l10n.settingsGeneralImageLoadTitle))
        .dy;
    final imageUploadY = tester
        .getTopLeft(find.text(l10n.settingsGeneralImageUploadTitle))
        .dy;
    final autoResizeY = tester
        .getTopLeft(find.text(l10n.settingsGeneralAutoResizeUploadImages))
        .dy;
    final webpY = tester
        .getTopLeft(find.text(l10n.settingsGeneralConvertUploadImagesToWebp))
        .dy;
    final voiceY = tester
        .getTopLeft(find.text(l10n.settingsGeneralVoiceTitle))
        .dy;
    expect(imageLoadY, lessThan(imageUploadY));
    expect(imageUploadY, lessThan(autoResizeY));
    expect(autoResizeY, lessThan(webpY));
    expect(webpY, lessThan(voiceY));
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
  });
}
