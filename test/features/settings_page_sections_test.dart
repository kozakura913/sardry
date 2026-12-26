// 設定画面の各セクション（カメラ・チャット・通知・言語・音声への直接入口）の Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/l10n.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/chat_settings.dart';
import 'package:sardry/features/settings/general_settings.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ui/camera_settings_page.dart';
import 'package:sardry/features/voice/ui/voice_settings_page.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sardry/platform/notification_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockVoiceController extends Mock implements VoiceController {}

class _FakeAudioSettings extends Fake implements AudioSettings {}

/// 保存済み設定を読まずに既定値を返す（各ページは設定を watch するだけ）。
class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

class _FixedBroadcastSettingsNotifier extends BroadcastSettingsNotifier {
  @override
  Future<BroadcastSettings> build() async => const BroadcastSettings();
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  late _MockClient client;
  late _MockVoiceController voiceController;

  setUpAll(() {
    registerFallbackValue(_FakeAudioSettings());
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
    voiceController = _MockVoiceController();
    when(() => voiceController.audioDevicesChanged)
        .thenAnswer((_) => const Stream<void>.empty());
    when(() => voiceController.inputLevelDb)
        .thenAnswer((_) => const Stream<double>.empty());
    when(() => voiceController.listAudioDevices())
        .thenAnswer((_) async => const []);
    when(() => voiceController.startMicTest()).thenAnswer((_) async {});
    when(() => voiceController.stopMicTest()).thenAnswer((_) async {});
    when(() => voiceController.updateSettings(any())).thenAnswer((_) async {});
  });

  Future<ProviderContainer> pumpSettings(
    WidgetTester tester, {
    Size size = const Size(1000, 700),
    bool cameraUiSupported = true,
    bool isDesktop = false,
    bool isMobile = false,
    Widget? home,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        voiceControllerProvider.overrideWithValue(voiceController),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        broadcastSettingsProvider.overrideWith(
          _FixedBroadcastSettingsNotifier.new,
        ),
        isDesktopPlatformProvider.overrideWithValue(isDesktop),
        isMobilePlatformProvider.overrideWithValue(isMobile),
        voiceCameraUiSupportedProvider.overrideWithValue(cameraUiSupported),
        // ホスト OS によって画面共有の節が増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(localeSettingsProvider.future);
    await container.read(chatSettingsProvider.future);
    await container.read(generalSettingsProvider.future);
    await container.read(notificationSettingsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home ?? const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  group('カメラセクション', () {
    testWidgets('カメラ対応プラットフォームではナビに「カメラ」が出て、開くとカメラ設定を表示する', (tester) async {
      await pumpSettings(tester, cameraUiSupported: true);

      expect(find.text(l10n.settingsSectionCamera), findsOneWidget);

      await tester.tap(find.text(l10n.settingsSectionCamera));
      await tester.pumpAndSettle();

      expect(find.byType(CameraSettingsPage), findsOneWidget);
      expect(find.text(l10n.voiceCameraSettingsDescription), findsOneWidget);
      expect(
        find.byKey(const Key('voiceSettings.backCameraEnabled')),
        findsOneWidget,
      );
    });

    testWidgets('カメラ非対応プラットフォームではカメラセクションを表示しない', (tester) async {
      await pumpSettings(tester, cameraUiSupported: false);

      expect(find.text(l10n.settingsSectionCamera), findsNothing);
      expect(find.byType(CameraSettingsPage), findsNothing);
      // 他のセクションは従来どおり表示される。
      expect(find.text(l10n.settingsSectionVoice), findsOneWidget);
      expect(find.text(l10n.settingsSectionNotifications), findsOneWidget);
    });

    testWidgets('狭い画面でも「カメラ」をタップしてサブページを開ける', (tester) async {
      await pumpSettings(
        tester,
        cameraUiSupported: true,
        size: const Size(500, 700),
      );

      await tester.tap(find.text(l10n.settingsSectionCamera));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(AppBar, l10n.settingsSectionCamera),
        findsOneWidget,
      );
      expect(find.byType(CameraSettingsPage), findsOneWidget);
      expect(find.text(l10n.voiceCameraSettingsDescription), findsOneWidget);
      // AppBar の「カメラ」と本文の「カメラ設定」が重複しない。
      expect(find.text(l10n.voiceCameraSettingsTitle), findsOneWidget);
      expect(
        find.widgetWithText(AppBar, l10n.voiceCameraSettingsTitle),
        findsNothing,
      );
    });

    testWidgets('カメラ非対応の狭い画面では遷移先も存在しない', (tester) async {
      await pumpSettings(
        tester,
        cameraUiSupported: false,
        size: const Size(500, 700),
      );

      expect(find.text(l10n.settingsSectionCamera), findsNothing);
      expect(find.byType(CameraSettingsPage), findsNothing);
      expect(find.widgetWithText(AppBar, l10n.settingsTitle), findsOneWidget);
    });

    testWidgets('ナビは音声 → カメラ → 通知の順に並ぶ', (tester) async {
      await pumpSettings(tester, cameraUiSupported: true);

      final voiceY = tester.getTopLeft(find.text(l10n.settingsSectionVoice)).dy;
      final cameraY = tester
          .getTopLeft(find.text(l10n.settingsSectionCamera))
          .dy;
      final notificationsY = tester
          .getTopLeft(find.text(l10n.settingsSectionNotifications))
          .dy;
      expect(voiceY, lessThan(cameraY));
      expect(cameraY, lessThan(notificationsY));
    });
  });

  group('言語セクション', () {
    Future<ProviderContainer> openLanguage(WidgetTester tester) async {
      final container = await pumpSettings(tester);
      await tester.tap(find.text(l10n.settingsSectionLanguage));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('「システムに従う」と対応ロケールだけを列挙する', (tester) async {
      await openLanguage(tester);

      expect(find.text(l10n.settingsLanguageDescription), findsOneWidget);
      expect(find.byKey(const Key('settings.language.system')), findsOneWidget);
      expect(find.text(l10n.settingsLanguageSystem), findsOneWidget);
      expect(find.text(l10n.settingsLanguageSystemSub), findsOneWidget);

      // 対応ロケールを追加すると選択肢も自動で増える。
      expect(AppLocalizations.supportedLocales, isNotEmpty);
      for (final locale in AppLocalizations.supportedLocales) {
        expect(
          find.byKey(Key('settings.language.${locale.toLanguageTag()}')),
          findsOneWidget,
        );
        expect(find.text(localeNativeName(locale)), findsOneWidget);
      }
    });

    testWidgets('言語を選ぶと localeSettingsProvider が更新され、システムに戻せる', (tester) async {
      final container = await openLanguage(tester);
      expect(container.read(localeSettingsProvider).value?.localeTag, isNull);

      await tester.tap(find.byKey(const Key('settings.language.ja')));
      await tester.pumpAndSettle();
      expect(container.read(localeSettingsProvider).value?.localeTag, 'ja');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('locale_settings.v1'), contains('ja'));

      await tester.tap(find.byKey(const Key('settings.language.system')));
      await tester.pumpAndSettle();
      expect(container.read(localeSettingsProvider).value?.localeTag, isNull);
    });

    testWidgets('狭い画面でも言語サブページを開いて選択を切り替えられる', (tester) async {
      final container = await pumpSettings(tester, size: const Size(500, 700));

      await tester.tap(find.text(l10n.settingsSectionLanguage));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(AppBar, l10n.settingsSectionLanguage),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('settings.language.ja')));
      await tester.pumpAndSettle();
      expect(container.read(localeSettingsProvider).value?.localeTag, 'ja');
    });
  });

  group('音声セクションへの直接入口', () {
    testWidgets('狭い画面で initialSection: voice を指定するとメニューを挟まず音声設定を直接表示する', (
      tester,
    ) async {
      await pumpSettings(
        tester,
        size: const Size(500, 700),
        home: const SettingsPage(initialSection: SettingsSection.voice),
      );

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
      await pumpSettings(
        tester,
        size: const Size(500, 700),
        home: Scaffold(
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
      await pumpSettings(
        tester,
        size: const Size(500, 700),
        cameraUiSupported: false,
        home: const SettingsPage(initialSection: SettingsSection.camera),
      );

      expect(find.widgetWithText(AppBar, l10n.settingsTitle), findsOneWidget);
      expect(find.byType(CameraSettingsPage), findsNothing);
      expect(find.text(l10n.settingsSectionAccount), findsOneWidget);
      expect(find.text(l10n.settingsSectionVoice), findsOneWidget);
    });

    testWidgets('広い画面で initialSection: voice を指定するとサイドバーの音声が選択された状態で表示する', (
      tester,
    ) async {
      await pumpSettings(
        tester,
        home: const SettingsPage(initialSection: SettingsSection.voice),
      );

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
  });

  group('チャットセクション', () {
    Future<ProviderContainer> openChat(
      WidgetTester tester, {
      bool isMobile = false,
    }) async {
      final container = await pumpSettings(tester, isMobile: isMobile);
      await tester.tap(find.text(l10n.settingsSectionChat));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('画像のアップロード設定はメッセージ送信キーの後に並び、自動リサイズと WebP 変換を切り替え・永続化できる', (
      tester,
    ) async {
      final container = await openChat(tester);

      final sendKeyY = tester
          .getTopLeft(find.text(l10n.settingsChatSendKeyTitle))
          .dy;
      final imageUploadY = tester
          .getTopLeft(find.text(l10n.settingsChatImageUploadTitle))
          .dy;
      final autoResizeY = tester
          .getTopLeft(find.text(l10n.settingsChatAutoResizeUploadImages))
          .dy;
      final webpY = tester
          .getTopLeft(find.text(l10n.settingsChatConvertUploadImagesToWebp))
          .dy;
      expect(sendKeyY, lessThan(imageUploadY));
      expect(imageUploadY, lessThan(autoResizeY));
      expect(autoResizeY, lessThan(webpY));

      expect(
        find.text(l10n.settingsChatAutoResizeUploadImagesSub),
        findsOneWidget,
      );
      expect(
        find.text(l10n.settingsChatConvertUploadImagesToWebpSub),
        findsOneWidget,
      );

      final resizeToggle = find.byKey(
        const Key('settings.autoResizeUploadImages'),
      );
      await tester.ensureVisible(resizeToggle);
      expect(tester.widget<Switch>(resizeToggle).value, isTrue);

      await tester.tap(resizeToggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(resizeToggle).value, isFalse);
      expect(
        container.read(generalSettingsProvider).value?.autoResizeUploadImages,
        isFalse,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('general_settings.v1'),
        contains('"autoResizeUploadImages":false'),
      );

      final webpToggle = find.byKey(
        const Key('settings.convertUploadImagesToWebp'),
      );
      await tester.ensureVisible(webpToggle);
      expect(tester.widget<Switch>(webpToggle).value, isFalse);

      await tester.tap(webpToggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(webpToggle).value, isTrue);
      expect(
        container
            .read(generalSettingsProvider)
            .value
            ?.convertUploadImagesToWebp,
        isTrue,
      );
      expect(
        prefs.getString('general_settings.v1'),
        contains('"convertUploadImagesToWebp":true'),
      );
    });

    testWidgets('モバイルでは送信キー設定を隠し、画像のアップロード設定は表示・操作できる', (tester) async {
      final container = await openChat(tester, isMobile: true);

      expect(find.text(l10n.settingsChatSendKeyTitle), findsNothing);
      expect(find.text(l10n.settingsChatImeNote), findsNothing);
      for (final mode in SendKeyMode.values) {
        expect(find.byKey(Key('settings.sendKey.${mode.name}')), findsNothing);
      }

      expect(find.text(l10n.settingsChatImageUploadTitle), findsOneWidget);
      expect(
        find.text(l10n.settingsChatAutoResizeUploadImages),
        findsOneWidget,
      );
      expect(
        find.text(l10n.settingsChatAutoResizeUploadImagesSub),
        findsOneWidget,
      );
      expect(
        find.text(l10n.settingsChatConvertUploadImagesToWebp),
        findsOneWidget,
      );
      expect(
        find.text(l10n.settingsChatConvertUploadImagesToWebpSub),
        findsOneWidget,
      );

      final resizeToggle = find.byKey(
        const Key('settings.autoResizeUploadImages'),
      );
      await tester.ensureVisible(resizeToggle);
      expect(tester.widget<Switch>(resizeToggle).value, isTrue);
      await tester.tap(resizeToggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(resizeToggle).value, isFalse);
      expect(
        container.read(generalSettingsProvider).value?.autoResizeUploadImages,
        isFalse,
      );

      final webpToggle = find.byKey(
        const Key('settings.convertUploadImagesToWebp'),
      );
      await tester.ensureVisible(webpToggle);
      expect(tester.widget<Switch>(webpToggle).value, isFalse);
      await tester.tap(webpToggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(webpToggle).value, isTrue);
      expect(
        container
            .read(generalSettingsProvider)
            .value
            ?.convertUploadImagesToWebp,
        isTrue,
      );
    });
  });

  group('通知セクション', () {
    testWidgets('デスクトップでも「通知」に「閉じるとトレイに格納」は表示されない', (tester) async {
      await pumpSettings(tester, isDesktop: true);

      await tester.tap(find.text(l10n.settingsSectionNotifications));
      await tester.pumpAndSettle();

      expect(find.text(l10n.settingsNotificationsShow), findsOneWidget);
      expect(find.text(l10n.settingsGeneralCloseToTray), findsNothing);
      expect(find.byKey(const Key('settings.closeToTray')), findsNothing);
    });
  });
}
