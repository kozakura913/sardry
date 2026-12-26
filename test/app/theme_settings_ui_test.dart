// 外観設定（外観モード・組み込みカラーテーマ・カスタムテーマ）の Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show LoginState;
import 'package:sardry/app/app.dart';
import 'package:sardry/app/l10n.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/settings/settings_theme_cards.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme/theme_test_support.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  late ThemeTestMockClient client;

  final sakura = AppBuiltinThemes.pink.copyWith(
    id: 'custom-sakura-1a2b3c',
    name: '夜桜',
  );
  final ocean = AppBuiltinThemes.blue.copyWith(
    id: 'custom-ocean-1a2b3c',
    name: '深海',
  );

  setUp(() {
    client = createThemeTestMockClient();
  });

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    Brightness platformBrightness = Brightness.light,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    tester.platformDispatcher.platformBrightnessTestValue = platformBrightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        loginStateProvider.overrideWith(
          (ref) => Stream.value(LoginState.loggedOut),
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(false),
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(themeSettingsProvider.future);
    await container.read(localeSettingsProvider.future);

    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> openAppearance(WidgetTester tester) async {
    rootNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsSectionTheme));
    await tester.pumpAndSettle();
  }

  MaterialApp app(WidgetTester tester) =>
      tester.widget<MaterialApp>(find.byType(MaterialApp));

  BuildContext probeContext(WidgetTester tester) =>
      tester.element(find.byType(Scaffold).last);

  Brightness probeBrightness(WidgetTester tester) =>
      Theme.of(probeContext(tester)).brightness;

  AppPalette probePalette(WidgetTester tester) =>
      Theme.of(probeContext(tester)).extension<AppThemeData>()!.palette;

  testWidgets('外観モードの切替が themeMode と明るさに反映され、システムは OS に従う', (tester) async {
    final container = await pumpApp(
      tester,
      platformBrightness: Brightness.light,
    );

    expect(app(tester).themeMode, ThemeMode.system);
    expect(probeBrightness(tester), Brightness.light);

    // システム追従は OS の明暗変更に自動で追従する。
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(probeBrightness(tester), Brightness.dark);

    await openAppearance(tester);

    await tester.tap(find.byKey(const Key('settings.themeMode.light')));
    await tester.pumpAndSettle();
    expect(
      container.read(themeSettingsProvider).value?.mode,
      AppThemeMode.light,
    );
    expect(app(tester).themeMode, ThemeMode.light);
    expect(probeBrightness(tester), Brightness.light);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_settings.v1'), contains('"mode":"light"'));

    await tester.tap(find.byKey(const Key('settings.themeMode.dark')));
    await tester.pumpAndSettle();
    expect(app(tester).themeMode, ThemeMode.dark);
    expect(probeBrightness(tester), Brightness.dark);
    expect(prefs.getString('theme_settings.v1'), contains('"mode":"dark"'));

    await tester.tap(find.byKey(const Key('settings.themeMode.system')));
    await tester.pumpAndSettle();
    expect(app(tester).themeMode, ThemeMode.system);
    expect(probeBrightness(tester), Brightness.dark);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(probeBrightness(tester), Brightness.light);
  });

  testWidgets('組み込みカラーテーマを選ぶと適用パレットとカード表示が切り替わり保存される', (tester) async {
    final container = await pumpApp(
      tester,
      platformBrightness: Brightness.dark,
    );
    await openAppearance(tester);

    Finder cardFinder(String id) => find.byWidgetPredicate(
      (widget) =>
          widget is SettingsThemeCard &&
          widget.tapKey == Key('settings.themeColor.$id'),
    );
    SettingsThemeCard cardOf(String id) =>
        tester.widget<SettingsThemeCard>(cardFinder(id));
    Material cardMaterial(String id) => tester.widget<Material>(
      find
          .descendant(of: cardFinder(id), matching: find.byType(Material))
          .first,
    );
    Color cardColor(String id) => cardMaterial(id).color ?? Colors.transparent;
    Color cardBorderColor(String id) =>
        (cardMaterial(id).shape! as RoundedRectangleBorder).side.color;
    Finder selectedIcon(String id) => find.descendant(
      of: find.byKey(Key('settings.themeColor.$id')),
      matching: find.byIcon(Icons.check_circle),
    );

    expect(probePalette(tester).accent, AppBuiltinThemes.green.dark.accent);
    expect(cardOf('builtin.green').selected, isTrue);
    expect(cardOf('builtin.green').palette, AppBuiltinThemes.green.dark);
    expect(cardOf('builtin.pink').selected, isFalse);
    expect(cardOf('builtin.pink').palette, AppBuiltinThemes.pink.dark);
    expect(
      cardColor('builtin.green'),
      AppBuiltinThemes.green.dark.accentSurface.withValues(alpha: 0.45),
    );
    expect(
      cardBorderColor('builtin.green'),
      AppBuiltinThemes.green.dark.accent,
    );
    expect(cardColor('builtin.pink'), AppBuiltinThemes.green.dark.cardRaised);
    expect(cardBorderColor('builtin.pink'), AppBuiltinThemes.green.dark.border);
    expect(selectedIcon('builtin.green'), findsOneWidget);
    expect(selectedIcon('builtin.pink'), findsNothing);

    await tester.tap(find.byKey(const Key('settings.themeColor.builtin.pink')));
    await tester.pumpAndSettle();

    expect(
      container.read(themeSettingsProvider).value?.colorThemeId,
      AppBuiltinThemes.pinkId,
    );
    expect(probePalette(tester).accent, AppBuiltinThemes.pink.dark.accent);
    expect(cardOf('builtin.green').selected, isFalse);
    expect(cardOf('builtin.pink').selected, isTrue);
    expect(
      cardColor('builtin.pink'),
      AppBuiltinThemes.pink.dark.accentSurface.withValues(alpha: 0.45),
    );
    expect(cardBorderColor('builtin.pink'), AppBuiltinThemes.pink.dark.accent);
    expect(cardColor('builtin.green'), AppBuiltinThemes.pink.dark.cardRaised);
    expect(cardBorderColor('builtin.green'), AppBuiltinThemes.pink.dark.border);
    expect(selectedIcon('builtin.pink'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('theme_settings.v1'),
      contains('"colorThemeId":"builtin.pink"'),
    );

    // ライトモードに切り替えるとピンクのライトパレットとカード配色になる。
    await tester.tap(find.byKey(const Key('settings.themeMode.light')));
    await tester.pumpAndSettle();
    expect(probeBrightness(tester), Brightness.light);
    expect(probePalette(tester).accent, AppBuiltinThemes.pink.light.accent);
    expect(cardOf('builtin.green').palette, AppBuiltinThemes.green.light);
    expect(cardOf('builtin.pink').palette, AppBuiltinThemes.pink.light);
    expect(cardOf('builtin.pink').selected, isTrue);
    expect(
      cardColor('builtin.pink'),
      AppBuiltinThemes.pink.light.accentSurface.withValues(alpha: 0.45),
    );
    expect(cardBorderColor('builtin.pink'), AppBuiltinThemes.pink.light.accent);
    expect(cardColor('builtin.green'), AppBuiltinThemes.pink.light.cardRaised);
    expect(
      cardBorderColor('builtin.green'),
      AppBuiltinThemes.pink.light.border,
    );
  });

  testWidgets('外観モードの保存に失敗したらエラーを表示し元のモードを維持する', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      rejectWriteContaining: '"mode":"light"',
    );
    await tester.tap(find.byKey(const Key('settings.themeMode.light')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    expect(
      container.read(themeSettingsProvider).value?.mode,
      AppThemeMode.system,
    );
  });

  testWidgets('空状態から新規作成して保存するとカスタムテーマが追加・選択される', (tester) async {
    final container = await pumpSettings(tester, client: client);
    expect(find.text(l10n.settingsThemeCustomEmpty), findsOneWidget);
    expect(find.text(l10n.settingsThemeCustomNote), findsOneWidget);
    expect(
      find.byKey(const Key('settings.themeCustom.create')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('settings.themeCustom.import')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('settings.themeCustom.create')));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeEditorPage), findsOneWidget);

    await tester.enterText(find.byKey(const Key('themeEditor.name')), 'Ocean');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    expect(find.byType(ThemeEditorPage), findsNothing);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.customThemes.single.name, 'Ocean');
    expect(settings.colorThemeId, settings.customThemes.single.id);
    expect(find.text('Ocean'), findsOneWidget);
  });

  testWidgets('カスタムテーマ行のタップで即時選択され保存される', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      custom: [sakura, ocean],
    );
    final row = find.byKey(Key('settings.themeColor.${ocean.id}'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(container.read(themeSettingsProvider).value?.colorThemeId, ocean.id);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_settings.v1'), contains(ocean.id));
  });

  testWidgets('複製すると新しい ID と「のコピー」名で追加・選択される', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      custom: [sakura],
      colorThemeId: sakura.id,
    );
    await openCustomThemeMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.duplicate.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(2));
    final copy = settings.customThemes.last;
    expect(copy.id, isNot(sakura.id));
    expect(appThemeIdPattern.hasMatch(copy.id), isTrue);
    expect(copy.name, '夜桜のコピー');
    expect(copy.dark, sakura.dark);
    expect(settings.colorThemeId, copy.id);
  });

  testWidgets('ZWJ 絵文字 40 文字のテーマを複製しても書記素を分割せず 40 文字以内に収める', (tester) async {
    const family = '👨‍👩‍👧‍👦';
    final longTheme = AppBuiltinThemes.pink.copyWith(
      id: 'custom-family-1a2b3c',
      name: family * 40,
    );
    final container = await pumpSettings(
      tester,
      client: client,
      custom: [longTheme],
    );
    await openCustomThemeMenu(tester, longTheme.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.duplicate.${longTheme.id}')),
    );
    await tester.pumpAndSettle();

    final copy = container.read(themeSettingsProvider).value!.customThemes.last;
    expect(copy.id, isNot(longTheme.id));
    expect(copy.name.characters.length, 40);
    expect(copy.name, '${family * 36}のコピー');
  });

  testWidgets('複製の保存に失敗したらエラーを表示し追加しない', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      custom: [sakura],
      rejectWriteContaining: '夜桜のコピー',
    );
    await openCustomThemeMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.duplicate.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.colorThemeId, AppBuiltinThemes.greenId);
  });

  testWidgets('狭い画面でも外観サブページを開いて新規作成できる', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      size: const Size(420, 800),
    );
    expect(
      find.widgetWithText(AppBar, l10n.settingsSectionTheme),
      findsOneWidget,
    );

    final create = find.byKey(const Key('settings.themeCustom.create'));
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.byType(ThemeEditorPage), findsOneWidget);

    await tester.enterText(find.byKey(const Key('themeEditor.name')), '狭幅テーマ');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    expect(find.byType(ThemeEditorPage), findsNothing);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.customThemes.single.name, '狭幅テーマ');
  });

  testWidgets('メニューの編集から既存テーマを編集でき、非選択テーマでも選択は変わらない', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      custom: [sakura, ocean],
      colorThemeId: sakura.id,
    );
    await openCustomThemeMenu(tester, ocean.id);
    await tester.tap(find.byKey(Key('settings.themeCustom.edit.${ocean.id}')));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeEditorPage), findsOneWidget);
    expect(find.text('ID: ${ocean.id}'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('themeEditor.name')), '深海 改');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.colorThemeId, sakura.id);
    expect(settings.customThemes, hasLength(2));
    expect(
      settings.customThemes.firstWhere((t) => t.id == ocean.id).name,
      '深海 改',
    );
    expect(find.text('深海 改'), findsOneWidget);
  });

  testWidgets('カラーテーマ選択の保存に失敗したらエラーを表示し選択を維持する', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      rejectWriteContaining: '"colorThemeId":"builtin.pink"',
    );
    await tester.tap(find.byKey(const Key('settings.themeColor.builtin.pink')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    expect(
      container.read(themeSettingsProvider).value?.colorThemeId,
      AppBuiltinThemes.greenId,
    );
  });

  testWidgets('カスタムテーマの削除に失敗したらエラーを表示しテーマを残す', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      custom: [sakura],
      colorThemeId: sakura.id,
      rejectWriteContaining: '"customThemes":[]',
    );
    await openCustomThemeMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.delete.${sakura.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('settings.themeCustom.deleteConfirm')),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.colorThemeId, sakura.id);
  });

  testWidgets('削除は確認ダイアログを出し、選択中ならグリーンへ戻る', (tester) async {
    final container = await pumpSettings(
      tester,
      client: client,
      custom: [sakura],
      colorThemeId: sakura.id,
    );
    await openCustomThemeMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.delete.${sakura.id}')),
    );
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsThemeDeleteConfirmTitle), findsOneWidget);
    expect(
      find.text(l10n.settingsThemeDeleteConfirmBody('夜桜')),
      findsOneWidget,
    );

    // キャンセルでは削除しない。
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    expect(
      container.read(themeSettingsProvider).value?.customThemes,
      hasLength(1),
    );

    await openCustomThemeMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.delete.${sakura.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('settings.themeCustom.deleteConfirm')),
    );
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, isEmpty);
    expect(settings.colorThemeId, AppBuiltinThemes.greenId);
    expect(find.text(l10n.settingsThemeCustomEmpty), findsOneWidget);
  });
}
