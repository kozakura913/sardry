// カスタムテーマエディタの状態管理。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app_builtin_themes.dart';
import 'app_color_token.dart';
import 'app_palette.dart';
import 'theme_editor_state.dart';
import 'theme_ids.dart';
import 'theme_settings.dart';

export 'theme_editor_state.dart';

class ThemeEditorNotifier extends Notifier<ThemeEditorState> {
  ThemeEditorNotifier(this.args);

  final ThemeEditorArgs args;

  bool get isNew => args.initial == null;

  bool get hasNameError => state.nameError;

  @override
  ThemeEditorState build() {
    final initial = args.initial;
    if (initial != null) {
      return ThemeEditorState(
        id: initial.id,
        name: initial.name,
        dark: initial.dark,
        light: initial.light,
      );
    }
    final settings =
        ref.read(themeSettingsProvider).value ?? const ThemeSettings();
    return ThemeEditorState(
      id: generateCustomThemeId(
        name: '',
        existingIds: existingThemeIds(settings),
      ),
      dark: AppBuiltinThemes.green.dark,
      light: AppBuiltinThemes.green.light,
    );
  }

  /// テーマ名を更新する。新規テーマは名前から ID を採番し直す。
  void setName(String value) {
    var id = state.id;
    if (isNew) {
      final settings =
          ref.read(themeSettingsProvider).value ?? const ThemeSettings();
      id = generateCustomThemeId(
        name: value.trim(),
        existingIds: existingThemeIds(settings),
      );
    }
    state = state.copyWith(name: value, id: id, nameError: false);
  }

  void setEditing(Brightness brightness) {
    if (state.editing == brightness) return;
    state = state.copyWith(editing: brightness);
  }

  void toggleDetails() {
    state = state.copyWith(showDetails: !state.showDetails);
  }

  /// 現在のモードのパレットの 1 トークンを変更する。
  void setToken(AppColorToken token, Color color) {
    final updated = state.currentPalette.withColor(token, color);
    state = state.copyWith(
      dark: state.editing == Brightness.dark ? updated : state.dark,
      light: state.editing == Brightness.light ? updated : state.light,
    );
  }

  bool _isValidName(String name) {
    final trimmed = name.trim();
    return trimmed.isNotEmpty && trimmed.characters.length <= 40;
  }

  /// 入力中の状態から保存・書き出し用の定義を組み立てる。
  ///
  /// テーマ名が不正な場合は [state.nameError] を立てて null を返す。
  AppThemeDefinition? buildDefinition({bool validateName = true}) {
    final trimmed = state.name.trim();
    if (!_isValidName(trimmed)) {
      if (validateName && !state.nameError) {
        state = state.copyWith(nameError: true);
      }
      return null;
    }
    final settings =
        ref.read(themeSettingsProvider).value ?? const ThemeSettings();
    final id =
        args.initial?.id ??
        ensureUniqueThemeId(state.id, existingThemeIds(settings));
    return AppThemeDefinition(
      id: id,
      name: trimmed,
      dark: state.dark,
      light: state.light,
    );
  }

  /// 設定へ保存する。成功したら保存した定義を返す。
  Future<AppThemeDefinition?> save() async {
    final definition = buildDefinition();
    if (definition == null) return null;
    final settingsNotifier = ref.read(themeSettingsProvider.notifier);
    final ok = isNew
        ? await settingsNotifier.upsertAndSelectCustomTheme(definition)
        : await settingsNotifier.upsertCustomTheme(definition);
    return ok ? definition : null;
  }
}

final themeEditorProvider = NotifierProvider.autoDispose
    .family<ThemeEditorNotifier, ThemeEditorState, ThemeEditorArgs>(
      ThemeEditorNotifier.new,
    );
