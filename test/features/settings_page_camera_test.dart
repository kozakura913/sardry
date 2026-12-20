// 設定画面のカメラセクション（表示制御とサブページ遷移）の Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ui/camera_settings_page.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

/// 保存済み設定を読まずに既定値を返す（カメラページは設定を watch するだけ）。
class _FixedBroadcastSettingsNotifier extends BroadcastSettingsNotifier {
  @override
  Future<BroadcastSettings> build() async => const BroadcastSettings();
}

/// 保存済み設定を読まずに既定値を返す（一般節は音声設定を watch するだけ）。
class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  late _MockClient client;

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
  });

  Future<ProviderContainer> pumpSettings(
    WidgetTester tester, {
    required bool cameraUiSupported,
    Size size = const Size(1000, 700),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        broadcastSettingsProvider.overrideWith(
          _FixedBroadcastSettingsNotifier.new,
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(cameraUiSupported),
        // このファイルはカメラ節のテストなので、ホスト OS によって
        // 画面共有の節が増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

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
    final cameraY = tester.getTopLeft(find.text(l10n.settingsSectionCamera)).dy;
    final notificationsY = tester
        .getTopLeft(find.text(l10n.settingsSectionNotifications))
        .dy;
    expect(voiceY, lessThan(cameraY));
    expect(cameraY, lessThan(notificationsY));
  });
}
