// 設定「外観」とエディタからのテーマ JSON 書き出し・読み込みの Widget テスト。

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme/theme_test_support.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  final sakura = AppBuiltinThemes.pink.copyWith(
    id: 'custom-sakura-1a2b3c',
    name: '夜桜',
  );

  testWidgets('ファイルから読み込むと ID 衝突を採番して追加・選択し成功表示する', (tester) async {
    final picker = FakeThemeFilePicker();
    final imported = AppBuiltinThemes.orange.copyWith(
      id: sakura.id,
      name: 'Imported',
    );
    picker.pickResult = ThemePickedFile(
      name: 'import.json',
      bytes: Uint8List.fromList(utf8.encode(encodeThemeDefinition(imported))),
    );
    final container = await pumpSettings(
      tester,
      client: createThemeTestMockClient(),
      custom: [sakura],
      picker: picker,
    );

    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    expect(picker.pickCalls, 1);
    expect(picker.dialogTitle, l10n.settingsThemeImportDialogTitle);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(2));
    final added = settings.customThemes.last;
    expect(added.id, 'custom-sakura-1a2b3c-2');
    expect(added.name, 'Imported');
    expect(added.dark, imported.dark);
    expect(settings.colorThemeId, added.id);
    expect(
      find.text(l10n.settingsThemeImportSuccess('Imported')),
      findsOneWidget,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_settings.v1'), contains(added.id));
  });

  testWidgets('組み込みテーマのファイルを読み込むと custom-* ID に変換して追加・選択される', (tester) async {
    final picker = FakeThemeFilePicker();
    picker.pickResult = ThemePickedFile(
      name: 'pink.json',
      bytes: Uint8List.fromList(
        utf8.encode(encodeThemeDefinition(AppBuiltinThemes.pink)),
      ),
    );
    final container = await pumpSettings(
      tester,
      client: createThemeTestMockClient(),
      picker: picker,
    );
    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    final added = settings.customThemes.single;
    expect(added.id, 'custom-pink');
    expect(added.id, isNot(startsWith('builtin.')));
    expect(added.name, AppBuiltinThemes.pink.name);
    expect(added.dark, AppBuiltinThemes.pink.dark);
    expect(settings.colorThemeId, 'custom-pink');
    expect(
      find.text(l10n.settingsThemeImportSuccess(AppBuiltinThemes.pink.name)),
      findsOneWidget,
    );
  });

  testWidgets('読み込み結果の保存に失敗したらエラーを表示し追加しない', (tester) async {
    final picker = FakeThemeFilePicker();
    final imported = AppBuiltinThemes.orange.copyWith(
      id: 'custom-imported',
      name: 'Imported',
    );
    picker.pickResult = ThemePickedFile(
      name: 'import.json',
      bytes: Uint8List.fromList(utf8.encode(encodeThemeDefinition(imported))),
    );
    final container = await pumpSettings(
      tester,
      client: createThemeTestMockClient(),
      picker: picker,
      rejectWriteContaining: '"name":"Imported"',
    );
    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        l10n.settingsThemeImportFailed(l10n.settingsThemeErrorSaveFailed),
      ),
      findsOneWidget,
    );
    expect(container.read(themeSettingsProvider).value?.customThemes, isEmpty);
  });

  testWidgets('読み込みキャンセル時は何も追加せず SnackBar も出さず、失敗は理由を表示する', (tester) async {
    final picker = FakeThemeFilePicker();
    final container = await pumpSettings(
      tester,
      client: createThemeTestMockClient(),
      picker: picker,
    );

    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();
    expect(picker.pickCalls, 1);
    expect(container.read(themeSettingsProvider).value?.customThemes, isEmpty);
    expect(find.byType(SnackBar), findsNothing);

    picker.pickResult = ThemePickedFile(
      name: 'bad.json',
      bytes: Uint8List.fromList(utf8.encode('{broken')),
    );
    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    expect(picker.pickCalls, 2);
    expect(
      find.text(
        l10n.settingsThemeImportFailed(
          formatThemeFileError(l10n, ThemeFileErrorKind.invalidJson),
        ),
      ),
      findsOneWidget,
    );
    expect(container.read(themeSettingsProvider).value?.customThemes, isEmpty);
  });

  testWidgets('カスタムテーマ行のメニューと組み込みテーマカードから書き出せる', (tester) async {
    final picker = FakeThemeFilePicker();
    final container = await pumpSettings(
      tester,
      client: createThemeTestMockClient(),
      custom: [sakura],
      picker: picker,
    );
    await openCustomThemeMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.export.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 1);
    expect(picker.dialogTitle, l10n.settingsThemeExportDialogTitle);
    expect(picker.fileName, 'sardry-theme-${sakura.id}.json');
    expect(picker.mimeType, 'application/json');
    expect(
      decodeThemeDefinition(utf8.decode(picker.bytes!)).definition,
      sakura,
    );
    expect(
      find.text(l10n.settingsThemeExportSuccess(picker.fileName!)),
      findsOneWidget,
    );

    // 非選択の組み込みテーマを書き出しても選択テーマは変わらない。
    final builtinExport = find.byKey(
      const Key('settings.themeExport.builtin.pink'),
    );
    ScaffoldMessenger.of(tester.element(builtinExport)).clearSnackBars();
    await tester.ensureVisible(builtinExport);
    await tester.pumpAndSettle();
    await tester.tap(builtinExport);
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 2);
    expect(picker.fileName, 'sardry-theme-builtin.pink.json');
    expect(
      decodeThemeDefinition(utf8.decode(picker.bytes!)).definition,
      AppBuiltinThemes.pink,
    );
    expect(
      container.read(themeSettingsProvider).value?.colorThemeId,
      AppBuiltinThemes.greenId,
    );
    expect(
      find.text(
        l10n.settingsThemeExportSuccess('sardry-theme-builtin.pink.json'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('書き出しキャンセル時は SnackBar を出さず、失敗は理由を表示する', (tester) async {
    final picker = FakeThemeFilePicker()..saveResult = false;
    await pumpSettings(
      tester,
      client: createThemeTestMockClient(),
      custom: [sakura],
      picker: picker,
    );
    await openCustomThemeMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.export.${sakura.id}')),
    );
    await tester.pumpAndSettle();
    expect(picker.saveCalls, 1);
    expect(find.byType(SnackBar), findsNothing);

    picker.saveError = StateError('disk full');
    await openCustomThemeMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.export.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 2);
    expect(
      find.text(
        l10n.settingsThemeExportFailed(
          formatThemeFileError(l10n, ThemeFileErrorKind.writeFailed),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('エディタから書き出せる（未入力なら書き出さずエラー）', (tester) async {
    final picker = FakeThemeFilePicker();
    await pumpThemeEditor(tester, picker: picker);

    // 名前が空なら書き出さずエラー表示。
    await tester.tap(find.byKey(const Key('themeEditor.export')));
    await tester.pumpAndSettle();
    expect(picker.saveCalls, 0);
    expect(find.text(l10n.settingsThemeEditorNameInvalid), findsOneWidget);

    await tester.enterText(find.byKey(const Key('themeEditor.name')), 'Ocean');
    await tester.pump();
    await tester.tap(find.byKey(const Key('themeEditor.export')));
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 1);
    expect(picker.dialogTitle, l10n.settingsThemeExportDialogTitle);
    expect(picker.fileName, startsWith('sardry-theme-custom-ocean-'));
    expect(picker.fileName, endsWith('.json'));
    final exported = decodeThemeDefinition(utf8.decode(picker.bytes!))
        .definition!;
    expect(exported.name, 'Ocean');
    expect(appThemeIdPattern.hasMatch(exported.id), isTrue);
    expect(
      find.text(l10n.settingsThemeExportSuccess(picker.fileName!)),
      findsOneWidget,
    );

    // 保存失敗時はエラー SnackBar。
    ScaffoldMessenger.of(
      tester.element(find.byKey(const Key('themeEditor.export'))),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    picker.saveError = StateError('disk full');
    await tester.tap(find.byKey(const Key('themeEditor.export')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        l10n.settingsThemeExportFailed(
          formatThemeFileError(l10n, ThemeFileErrorKind.writeFailed),
        ),
      ),
      findsOneWidget,
    );
  });
}
