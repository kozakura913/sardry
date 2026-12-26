// カスタムテーマエディタの状態（Riverpod Notifier で管理する）。

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_palette.dart';

part 'theme_editor_state.freezed.dart';

/// エディタの起動引数。値等価で autoDispose.family のキーにする。
@freezed
class ThemeEditorArgs with _$ThemeEditorArgs {
  const ThemeEditorArgs({this.initial});

  final AppThemeDefinition? initial;
}

/// カスタムテーマエディタの編集状態。
@freezed
class ThemeEditorState with _$ThemeEditorState {
  const ThemeEditorState({
    required this.id,
    this.name = '',
    required this.dark,
    required this.light,
    this.editing = Brightness.dark,
    this.showDetails = false,
    this.nameError = false,
  });

  final String id;
  final String name;
  final AppPalette dark;
  final AppPalette light;
  final Brightness editing;
  final bool showDetails;
  final bool nameError;

  /// 現在編集中のパレット。
  AppPalette get currentPalette => editing == Brightness.dark ? dark : light;
}
