// 設定画面の言語セクション（システム既定 / 対応ロケールの選択）の Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/l10n.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

/// 保存済み設定を読まずに既定値を返す（一般節は音声設定を watch するだけ）。
class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

void main() {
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

  Future<ProviderContainer> pumpSettings(WidgetTester tester) async {
    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        // このファイルは言語節のテストなので、ホスト OS によって画面共有の
        // 節が増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    // 初回のロケール設定読み込みを待ってから描画する。
    await container.read(localeSettingsProvider.future);

    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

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
    await tester.tap(find.text('言語'));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('言語セクションは「システムに従う」と対応ロケールだけを列挙する', (tester) async {
    await pumpSettings(tester);

    expect(find.text('表示言語を選択します。システムに従う場合は OS の設定が使われます。'), findsOneWidget);
    expect(find.byKey(const Key('settings.language.system')), findsOneWidget);
    expect(find.text('システムに従う'), findsOneWidget);
    expect(find.text('システムの言語設定に従います'), findsOneWidget);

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
    final container = await pumpSettings(tester);
    expect(container.read(localeSettingsProvider).value?.localeTag, isNull);

    await tester.tap(find.byKey(const Key('settings.language.ja')));
    await tester.pumpAndSettle();
    expect(container.read(localeSettingsProvider).value?.localeTag, 'ja');

    // SharedPreferences にも保存されている。
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('locale_settings.v1'), contains('ja'));

    await tester.tap(find.byKey(const Key('settings.language.system')));
    await tester.pumpAndSettle();
    expect(container.read(localeSettingsProvider).value?.localeTag, isNull);
  });

  testWidgets('狭い画面でも言語サブページを開いて選択を切り替えられる', (tester) async {
    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        // ホスト OS によって画面共有の節が増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(localeSettingsProvider.future);

    tester.view.physicalSize = const Size(500, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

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

    await tester.tap(find.text('言語'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, '言語'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings.language.ja')));
    await tester.pumpAndSettle();
    expect(container.read(localeSettingsProvider).value?.localeTag, 'ja');
  });
}
