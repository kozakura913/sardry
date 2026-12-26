// ThemeEditorNotifier の状態遷移・検証・保存の単体テスト。

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<(ProviderContainer, ThemeEditorNotifier)> makeNotifier({
    ThemeEditorArgs? args,
    List<AppThemeDefinition> custom = const [],
    String colorThemeId = AppBuiltinThemes.greenId,
  }) async {
    if (custom.isNotEmpty || colorThemeId != AppBuiltinThemes.greenId) {
      SharedPreferences.setMockInitialValues({
        'theme_settings.v1': jsonEncode(
          ThemeSettings(
            colorThemeId: colorThemeId,
            customThemes: custom,
          ).toJson(),
        ),
      });
    }
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(themeSettingsProvider.future);
    final provider = themeEditorProvider(args ?? const ThemeEditorArgs());
    final sub = container.listen(provider, (_, _) {});
    addTearDown(sub.close);
    return (container, container.read(provider.notifier));
  }

  test('新規テーマはグリーンを初期値にし、名前から ID を採番する', () async {
    final (_, notifier) = await makeNotifier();
    expect(notifier.isNew, isTrue);
    expect(notifier.state.dark, AppBuiltinThemes.green.dark);
    expect(notifier.state.light, AppBuiltinThemes.green.light);
    expect(notifier.state.editing, Brightness.dark);
    expect(appThemeIdPattern.hasMatch(notifier.state.id), isTrue);

    notifier.setName('Sakura Night');
    expect(notifier.state.name, 'Sakura Night');
    expect(notifier.state.id, startsWith('custom-sakura-night-'));
    expect(appThemeIdPattern.hasMatch(notifier.state.id), isTrue);
  });

  test('既存テーマは初期値と ID を維持し、名前を変更しても ID は変わらない', () async {
    final initial = AppBuiltinThemes.pink.copyWith(
      id: 'custom-sakura-1a2b3c',
      name: '夜桜',
    );
    final (_, notifier) = await makeNotifier(
      args: ThemeEditorArgs(initial: initial),
    );
    expect(notifier.isNew, isFalse);
    expect(notifier.state.id, initial.id);
    expect(notifier.state.name, '夜桜');
    expect(notifier.state.dark, initial.dark);
    expect(notifier.state.light, initial.light);

    notifier.setName('夜桜 v2');
    expect(notifier.state.id, initial.id);
    expect(notifier.state.name, '夜桜 v2');
  });

  test('setToken は現在のモードのパレットだけを更新する', () async {
    final (_, notifier) = await makeNotifier();
    notifier.setToken(AppColorToken.accent, const Color(0xFF112233));
    expect(notifier.state.dark.accent, const Color(0xFF112233));
    expect(notifier.state.light.accent, AppBuiltinThemes.green.light.accent);

    notifier.setEditing(Brightness.light);
    notifier.setToken(AppColorToken.card, const Color(0xFFFAFAFA));
    expect(notifier.state.light.card, const Color(0xFFFAFAFA));
    expect(notifier.state.dark.card, AppBuiltinThemes.green.dark.card);
  });

  test('setEditing / toggleDetails が UI 状態を切り替える', () async {
    final (_, notifier) = await makeNotifier();
    expect(notifier.state.showDetails, isFalse);
    notifier.toggleDetails();
    expect(notifier.state.showDetails, isTrue);
    notifier.toggleDetails();
    expect(notifier.state.showDetails, isFalse);

    notifier.setEditing(Brightness.light);
    expect(notifier.state.editing, Brightness.light);
    expect(notifier.state.currentPalette, notifier.state.light);
  });

  test('buildDefinition は名前を検証し、前後空白を除いて定義を作る', () async {
    final (_, notifier) = await makeNotifier();

    expect(notifier.buildDefinition(), isNull);
    expect(notifier.state.nameError, isTrue);
    expect(notifier.hasNameError, isTrue);

    notifier.setName('  Ocean  ');
    expect(notifier.state.nameError, isFalse);
    final def = notifier.buildDefinition();
    expect(def, isNotNull);
    expect(def!.name, 'Ocean');
    expect(def.id, notifier.state.id);
    expect(def.dark, notifier.state.dark);
    expect(def.light, notifier.state.light);

    notifier.setName('あ' * 41);
    expect(notifier.buildDefinition(), isNull);
    expect(notifier.state.nameError, isTrue);
  });

  test('テーマ名は書記素クラスタ単位で 40 文字まで', () async {
    const family = '👨‍👩‍👧‍👦';
    final (_, notifier) = await makeNotifier();

    notifier.setName(family * 40);
    expect(notifier.buildDefinition(), isNotNull);

    notifier.setName(family * 41);
    expect(notifier.buildDefinition(), isNull);
    expect(notifier.state.nameError, isTrue);
  });

  test('buildDefinition は既存カスタムテーマと衝突しない ID にする', () async {
    final existing = AppBuiltinThemes.pink.copyWith(
      id: 'custom-sakura',
      name: '夜桜',
    );
    final (_, notifier) = await makeNotifier(custom: [existing]);
    notifier.setName('Sakura');
    // 乱数で ID が決まるため、ensureUniqueThemeId と同じ既存 ID を直接確認する。
    final def = notifier.buildDefinition()!;
    expect(appThemeIdPattern.hasMatch(def.id), isTrue);
    expect(
      existingThemeIds(ThemeSettings(customThemes: [existing])),
      isNot(contains(def.id)),
    );
  });

  test('save は新規テーマを追加・選択し、編集は上書きする', () async {
    final (container, notifier) = await makeNotifier();
    expect(await notifier.save(), isNull);
    expect(container.read(themeSettingsProvider).value!.customThemes, isEmpty);

    notifier.setName('Sakura');
    final saved = await notifier.save();
    expect(saved, isNotNull);
    var settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, [saved]);
    expect(settings.colorThemeId, saved!.id);

    final initial = saved;
    final (container2, notifier2) = await makeNotifier(
      args: ThemeEditorArgs(initial: initial),
      custom: [initial],
      colorThemeId: initial.id,
    );
    notifier2.setName('Sakura v2');
    final updated = await notifier2.save();
    expect(updated, isNotNull);
    expect(updated!.id, initial.id);
    settings = container2.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.customThemes.single.name, 'Sakura v2');
    expect(settings.colorThemeId, initial.id);
  });

  test('save は編集時に非選択テーマでも現在の選択を維持する', () async {
    final sakura = AppBuiltinThemes.pink.copyWith(
      id: 'custom-sakura-1a2b3c',
      name: '夜桜',
    );
    final ocean = AppBuiltinThemes.blue.copyWith(
      id: 'custom-ocean-1a2b3c',
      name: '深海',
    );
    final (container, notifier) = await makeNotifier(
      args: ThemeEditorArgs(initial: ocean),
      custom: [sakura, ocean],
      colorThemeId: sakura.id,
    );
    notifier.setName('深海 改');
    expect(await notifier.save(), isNotNull);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.colorThemeId, sakura.id);
    expect(
      settings.customThemes.firstWhere((t) => t.id == ocean.id).name,
      '深海 改',
    );
  });
}
