// ThemeSettings の JSON・解決フォールバック・永続化・ロールバックのテスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'theme_test_support.dart';

void main() {
  const customId = 'custom-sakura-1a2b3c';
  final customDef = AppBuiltinThemes.pink.copyWith(id: customId, name: '夜桜');

  group('ThemeSettings', () {
    test('既定値はシステム追従 + グリーン + カスタムなし', () {
      const s = ThemeSettings();
      expect(s.mode, AppThemeMode.system);
      expect(s.mode.toThemeMode(), ThemeMode.system);
      expect(s.colorThemeId, AppBuiltinThemes.greenId);
      expect(s.customThemes, isEmpty);
    });

    test('JSON で往復できる', () {
      final s = ThemeSettings(
        mode: AppThemeMode.dark,
        colorThemeId: customId,
        customThemes: [customDef],
      );
      final restored = ThemeSettings.fromJson(s.toJson());
      expect(restored, s);
      expect(restored.customThemes.single, customDef);
    });

    test('壊れたフィールドは既定値にフォールバックし、壊れたカスタム定義だけ読み飛ばす', () {
      final s = ThemeSettings.fromJson({
        'mode': 'sideways',
        'colorThemeId': 42,
        'customThemes': [
          'not a map',
          {'schema': 'wrong'},
          customDef.toJson(),
        ],
      });
      expect(s.mode, AppThemeMode.system);
      expect(s.colorThemeId, AppBuiltinThemes.greenId);
      expect(s.customThemes, [customDef]);
    });

    test('読み込み時に不明な colorThemeId を builtin.green へ正規化する', () {
      final unknown = ThemeSettings.fromJson({
        'mode': 'dark',
        'colorThemeId': 'missing.theme',
        'customThemes': const [],
      });
      expect(unknown.colorThemeId, AppBuiltinThemes.greenId);

      final custom = ThemeSettings.fromJson({
        'colorThemeId': customId,
        'customThemes': [customDef.toJson()],
      });
      expect(custom.colorThemeId, customId);

      final brokenCustom = ThemeSettings.fromJson({
        'colorThemeId': customId,
        'customThemes': [
          {'schema': 'wrong'},
        ],
      });
      expect(brokenCustom.colorThemeId, AppBuiltinThemes.greenId);
    });

    test('resolveThemeDefinition は組み込み・カスタムを解決し、不明 ID はグリーン', () {
      expect(
        resolveThemeDefinition(
          const ThemeSettings(colorThemeId: AppBuiltinThemes.blueId),
        ),
        AppBuiltinThemes.blue,
      );
      expect(
        resolveThemeDefinition(
          ThemeSettings(colorThemeId: customId, customThemes: [customDef]),
        ),
        customDef,
      );
      expect(
        resolveThemeDefinition(
          const ThemeSettings(colorThemeId: 'does.not.exist'),
        ),
        AppBuiltinThemes.green,
      );
      expect(
        resolveThemeDefinition(const ThemeSettings(colorThemeId: customId)),
        AppBuiltinThemes.green,
      );
    });
  });

  group('ThemeSettingsNotifier', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    Future<ProviderContainer> makeContainer() async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(themeSettingsProvider.future);
      return c;
    }

    test('外観モードとカラーテーマを保存し、再起動後も復元する', () async {
      final c = await makeContainer();
      await c.read(themeSettingsProvider.notifier).setMode(AppThemeMode.dark);
      await c
          .read(themeSettingsProvider.notifier)
          .selectColorTheme(AppBuiltinThemes.purpleId);

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('theme_settings.v1');
      expect(raw, isNotNull);
      expect(raw, contains('"mode":"dark"'));
      expect(raw, contains('"colorThemeId":"builtin.purple"'));

      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      final restored = await c2.read(themeSettingsProvider.future);
      expect(restored.mode, AppThemeMode.dark);
      expect(restored.colorThemeId, AppBuiltinThemes.purpleId);
    });

    test('カスタムテーマの追加・更新・削除と選択フォールバック', () async {
      final c = await makeContainer();
      final n = c.read(themeSettingsProvider.notifier);

      await n.upsertCustomTheme(customDef);
      expect(c.read(themeSettingsProvider).value?.customThemes, [customDef]);

      final renamed = customDef.copyWith(name: '夜桜 v2');
      await n.upsertCustomTheme(renamed);
      expect(
        c.read(themeSettingsProvider).value?.customThemes.single.name,
        '夜桜 v2',
      );

      await n.selectColorTheme(customId);
      expect(c.read(themeSettingsProvider).value?.colorThemeId, customId);

      await n.deleteCustomTheme(customId);
      final after = c.read(themeSettingsProvider).value!;
      expect(after.customThemes, isEmpty);
      // 選択中のカスタムテーマを削除したらグリーンに戻す。
      expect(after.colorThemeId, AppBuiltinThemes.greenId);
    });

    test('初期ロード完了前の更新もロード結果に上書きされない', () async {
      SharedPreferences.setMockInitialValues({
        'theme_settings.v1': '{"mode":"dark","colorThemeId":"builtin.pink"}',
      });
      final c = ProviderContainer();
      addTearDown(c.dispose);
      // build() の完了を待たずに更新する。
      final update = c
          .read(themeSettingsProvider.notifier)
          .setMode(AppThemeMode.light);
      await update;
      final s = c.read(themeSettingsProvider).value!;
      expect(s.mode, AppThemeMode.light);
      expect(s.colorThemeId, AppBuiltinThemes.pinkId);
    });

    test('壊れた保存 JSON は既定値になる', () async {
      for (final raw in ['{broken', '[]', '"text"', 'null']) {
        SharedPreferences.setMockInitialValues({'theme_settings.v1': raw});
        final c = ProviderContainer();
        addTearDown(c.dispose);
        final s = await c.read(themeSettingsProvider.future);
        expect(s, const ThemeSettings(), reason: raw);
      }
    });

    test('保存に失敗したら状態をロールバックする', () async {
      final original = SharedPreferencesStorePlatform.instance;
      SharedPreferencesStorePlatform.instance = FailingPreferencesStore();
      SharedPreferences.resetStatic();
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = original;
        SharedPreferences.resetStatic();
      });

      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(themeSettingsProvider.future);
      expect(c.read(themeSettingsProvider).value?.mode, AppThemeMode.system);

      final n = c.read(themeSettingsProvider.notifier);
      expect(await n.setMode(AppThemeMode.dark), isFalse);
      expect(c.read(themeSettingsProvider).value?.mode, AppThemeMode.system);

      expect(await n.selectColorTheme(AppBuiltinThemes.pinkId), isFalse);
      expect(
        c.read(themeSettingsProvider).value?.colorThemeId,
        AppBuiltinThemes.greenId,
      );

      expect(await n.upsertAndSelectCustomTheme(customDef), isFalse);
      final after = c.read(themeSettingsProvider).value!;
      expect(after.customThemes, isEmpty);
      expect(after.colorThemeId, AppBuiltinThemes.greenId);

      expect(await n.importCustomTheme(customDef), isNull);
      expect(c.read(themeSettingsProvider).value?.customThemes, isEmpty);
    });

    test('連続更新は直列化され、最終状態と保存値が最新になる', () async {
      final c = await makeContainer();
      final n = c.read(themeSettingsProvider.notifier);
      final results = await Future.wait([
        n.setMode(AppThemeMode.dark),
        n.selectColorTheme(AppBuiltinThemes.pinkId),
        n.selectColorTheme(AppBuiltinThemes.blueId),
      ]);
      expect(results, [true, true, true]);

      final s = c.read(themeSettingsProvider).value!;
      expect(s.mode, AppThemeMode.dark);
      expect(s.colorThemeId, AppBuiltinThemes.blueId);
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('theme_settings.v1');
      expect(raw, contains('"mode":"dark"'));
      expect(raw, contains('"colorThemeId":"builtin.blue"'));

      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      final restored = await c2.read(themeSettingsProvider.future);
      expect(restored.mode, AppThemeMode.dark);
      expect(restored.colorThemeId, AppBuiltinThemes.blueId);
    });

    test('途中の保存失敗は先行更新を潰さず、ロールバック後も整合性を保つ', () async {
      final original = SharedPreferencesStorePlatform.instance;
      SharedPreferencesStorePlatform.instance = RejectingPreferencesStore(
        'builtin.pink',
      );
      SharedPreferences.resetStatic();
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = original;
        SharedPreferences.resetStatic();
      });

      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(themeSettingsProvider.future);
      final n = c.read(themeSettingsProvider.notifier);

      expect(await n.setMode(AppThemeMode.dark), isTrue);
      expect(await n.selectColorTheme(AppBuiltinThemes.pinkId), isFalse);
      var s = c.read(themeSettingsProvider).value!;
      expect(s.mode, AppThemeMode.dark);
      expect(s.colorThemeId, AppBuiltinThemes.greenId);

      final prefs = await SharedPreferences.getInstance();
      var raw = prefs.getString('theme_settings.v1');
      expect(raw, contains('"mode":"dark"'));
      expect(raw, contains('"colorThemeId":"builtin.green"'));

      expect(await n.selectColorTheme(AppBuiltinThemes.blueId), isTrue);
      s = c.read(themeSettingsProvider).value!;
      expect(s.mode, AppThemeMode.dark);
      expect(s.colorThemeId, AppBuiltinThemes.blueId);
      raw = prefs.getString('theme_settings.v1');
      expect(raw, contains('"colorThemeId":"builtin.blue"'));
    });

    test('upsertAndSelectCustomTheme は保存と選択をまとめて行う', () async {
      final c = await makeContainer();
      final n = c.read(themeSettingsProvider.notifier);
      expect(await n.upsertAndSelectCustomTheme(customDef), isTrue);
      final s = c.read(themeSettingsProvider).value!;
      expect(s.customThemes, [customDef]);
      expect(s.colorThemeId, customId);
    });

    test('importCustomTheme は ID 衝突を採番して追加・選択する', () async {
      final c = await makeContainer();
      final n = c.read(themeSettingsProvider.notifier);
      await n.upsertAndSelectCustomTheme(customDef);

      final imported = await n.importCustomTheme(
        customDef.copyWith(name: '夜桜コピー'),
      );
      expect(imported, isNotNull);
      expect(imported!.id, '$customId-2');
      expect(imported.name, '夜桜コピー');
      final s = c.read(themeSettingsProvider).value!;
      expect(s.customThemes, hasLength(2));
      expect(s.customThemes.last.id, '$customId-2');
      expect(s.colorThemeId, '$customId-2');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_settings.v1'), contains('$customId-2'));
    });
  });
}
