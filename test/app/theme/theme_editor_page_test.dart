// カスタムテーマエディタの Widget テスト。

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme_test_support.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  testWidgets('新規テーマは名前を入力して保存すると自動採番 ID で追加・選択される', (tester) async {
    final container = await pumpThemeEditor(tester);
    await enterThemeName(tester, 'Sakura');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    final def = settings.customThemes.single;
    expect(def.name, 'Sakura');
    expect(appThemeIdPattern.hasMatch(def.id), isTrue);
    expect(def.id, startsWith('custom-sakura-'));
    expect(settings.colorThemeId, def.id);
    expect(def.dark, AppBuiltinThemes.green.dark);
    expect(def.light, AppBuiltinThemes.green.light);
    expect(find.byKey(const Key('themeEditor.save')), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_settings.v1'), contains(def.id));
  });

  testWidgets('既存テーマの編集では ID を維持し、上書き保存する', (tester) async {
    final initial = AppBuiltinThemes.pink.copyWith(
      id: 'custom-sakura-1a2b3c',
      name: '夜桜',
    );
    final container = await pumpThemeEditor(
      tester,
      initial: initial,
      prefs: {
        'theme_settings.v1': jsonEncode(
          ThemeSettings(
            mode: AppThemeMode.dark,
            colorThemeId: initial.id,
            customThemes: [initial],
          ).toJson(),
        ),
      },
    );
    expect(find.text('夜桜'), findsOneWidget);
    expect(find.text('ID: custom-sakura-1a2b3c'), findsOneWidget);

    await enterThemeName(tester, '夜桜 v2');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.customThemes.single.id, 'custom-sakura-1a2b3c');
    expect(settings.customThemes.single.name, '夜桜 v2');
    expect(settings.colorThemeId, 'custom-sakura-1a2b3c');
  });

  testWidgets('テーマ名が空のときは保存せずエラーを表示する', (tester) async {
    final container = await pumpThemeEditor(tester);
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeEditorNameInvalid), findsOneWidget);
    expect(container.read(themeSettingsProvider).value?.customThemes, isEmpty);
    expect(find.byKey(const Key('themeEditor.save')), findsOneWidget);
  });

  testWidgets('詳細設定を開くと全トークンを編集できる', (tester) async {
    await pumpThemeEditor(tester);
    expect(
      find.byKey(const Key('themeEditor.detailColor.shadow')),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('themeEditor.detailsToggle')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsThemeEditorDetailsTitle), findsOneWidget);
    for (final token in appPaletteTokenKeys) {
      expect(
        find.byKey(Key('themeEditor.detailColor.$token')),
        findsOneWidget,
        reason: token,
      );
    }
  });

  testWidgets('保存に失敗したらエラーを表示して画面を閉じない', (tester) async {
    final container = await pumpThemeEditor(tester, failWrites: true);
    await enterThemeName(tester, 'Fail');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    expect(find.byKey(const Key('themeEditor.save')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('themeEditor.save')))
          .onPressed,
      isNotNull,
    );
    expect(container.read(themeSettingsProvider).value?.customThemes, isEmpty);
  });

  testWidgets('保存の二重タップでも 1 回だけ保存され、ホスト画面も残る', (tester) async {
    final store = BlockingPreferencesStore();
    final container = await pumpThemeEditor(tester, store: store);
    await enterThemeName(tester, 'Double');
    store.gate = Completer<void>();

    final save = find.byKey(const Key('themeEditor.save'));
    await tester.tap(save);
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('themeEditor.export')))
          .onPressed,
      isNull,
    );
    await tester.tap(save, warnIfMissed: false);
    await tester.pump();

    store.gate!.complete();
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.customThemes.single.name, 'Double');
    expect(find.byType(ThemeEditorPage), findsNothing);
    expect(find.byKey(const Key('openEditor')), findsOneWidget);
  });

  testWidgets('狭い画面でもエディタを開いて詳細設定・保存ができる', (tester) async {
    final container = await pumpThemeEditor(tester, size: const Size(420, 800));
    await enterThemeName(tester, 'Narrow');
    await tester.tap(find.byKey(const Key('themeEditor.detailsToggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('themeEditor.detailColor.shadow')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes.single.name, 'Narrow');
  });

  testWidgets('プレビューにサンプル文言が表示されオンライン表示は無い', (tester) async {
    await pumpThemeEditor(tester);
    expect(find.text('ユーザー'), findsWidgets);
    expect(find.text('こんにちは、サンプルメッセージです'), findsOneWidget);
    expect(find.text('ここにメッセージが表示されます'), findsOneWidget);
    expect(find.text('オンライン'), findsNothing);
  });
}
