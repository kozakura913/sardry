// テーマ設定（外観モード・カラーテーマ・カスタムテーマ定義）の保持。

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging.dart';
import 'app_builtin_themes.dart';
import 'app_palette.dart';
import 'theme_ids.dart';

part 'theme_settings.freezed.dart';

/// 外観モード。既定はシステム追従。
enum AppThemeMode {
  system,
  light,
  dark;

  ThemeMode toThemeMode() => switch (this) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
  };

  static AppThemeMode fromName(Object? raw) {
    if (raw is String) {
      for (final m in values) {
        if (m.name == raw) return m;
      }
    }
    return AppThemeMode.system;
  }
}

/// 保存されるテーマ設定。
@freezed
class ThemeSettings with _$ThemeSettings {
  const ThemeSettings({
    this.mode = AppThemeMode.system,
    this.colorThemeId = AppBuiltinThemes.greenId,
    this.customThemes = const [],
  });

  factory ThemeSettings.fromJson(Map<String, Object?> j) {
    final mode = AppThemeMode.fromName(j['mode']);
    final rawId = j['colorThemeId'];
    final colorThemeId = rawId is String && rawId.isNotEmpty
        ? rawId
        : AppBuiltinThemes.greenId;
    final rawCustom = j['customThemes'];
    final custom = <AppThemeDefinition>[];
    if (rawCustom is List) {
      for (final entry in rawCustom) {
        if (entry is! Map) continue;
        try {
          final map = <String, Object?>{};
          var ok = true;
          entry.forEach((key, value) {
            if (key is! String) {
              ok = false;
            } else {
              map[key] = value;
            }
          });
          if (!ok) continue;
          custom.add(AppThemeDefinition.fromJson(map));
        } on FormatException {
          // 壊れたカスタム定義 1 件だけを読み飛ばす。
        }
      }
    }
    final normalizedId = _normalizeColorThemeId(colorThemeId, custom);
    return ThemeSettings(
      mode: mode,
      colorThemeId: normalizedId,
      customThemes: List.unmodifiable(custom),
    );
  }

  final AppThemeMode mode;
  final String colorThemeId;
  final List<AppThemeDefinition> customThemes;

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'colorThemeId': colorThemeId,
    'customThemes': [for (final t in customThemes) t.toJson()],
  };
}

String _normalizeColorThemeId(String id, List<AppThemeDefinition> custom) {
  if (AppBuiltinThemes.byId(id) != null) return id;
  if (custom.any((t) => t.id == id)) return id;
  return AppBuiltinThemes.greenId;
}

/// 組み込み・カスタムを合わせた既存テーマ ID の集合。
Set<String> existingThemeIds(ThemeSettings settings) => {
  for (final t in AppBuiltinThemes.all) t.id,
  for (final t in settings.customThemes) t.id,
};

/// 選択中のテーマ定義を解決する。不明な ID は既定のグリーンにフォールバック。
AppThemeDefinition resolveThemeDefinition(ThemeSettings settings) {
  final builtin = AppBuiltinThemes.byId(settings.colorThemeId);
  if (builtin != null) return builtin;
  for (final t in settings.customThemes) {
    if (t.id == settings.colorThemeId) return t;
  }
  return AppBuiltinThemes.green;
}

const _prefsKey = 'theme_settings.v1';

class ThemeSettingsNotifier extends AsyncNotifier<ThemeSettings> {
  Future<void> _queue = Future<void>.value();

  @override
  Future<ThemeSettings> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return const ThemeSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const ThemeSettings();
      final map = <String, Object?>{};
      for (final entry in decoded.entries) {
        if (entry.key is String) map[entry.key as String] = entry.value;
      }
      return ThemeSettings.fromJson(map);
    } on FormatException {
      return const ThemeSettings();
    }
  }

  Future<bool> _update(ThemeSettings Function(ThemeSettings) change) {
    final completer = Completer<bool>();
    _queue = _queue.then((_) async {
      try {
        final ok = await _applyUpdate(change);
        if (!completer.isCompleted) completer.complete(ok);
      } catch (e, s) {
        log('theme').warning('テーマ設定の更新に失敗しました', e, s);
        if (!completer.isCompleted) completer.complete(false);
      }
    });
    return completer.future;
  }

  Future<bool> _applyUpdate(
    ThemeSettings Function(ThemeSettings) change,
  ) async {
    // 初期ロードが終わる前に更新すると、あとから完了する build() に上書きされる。
    try {
      await future;
    } catch (_) {
      // 読み込みに失敗していても、ユーザーの選択は受け付ける。
    }
    if (!ref.mounted) return false;
    final previous = state;
    final current = state.value ?? const ThemeSettings();
    final next = change(current);
    state = AsyncData(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
      if (!saved) throw StateError('failed to persist theme settings');
      return true;
    } catch (e, s) {
      log('theme').warning('テーマ設定の保存に失敗しました', e, s);
      // 保存できていないのに選択済みに見せない。
      if (ref.mounted) state = previous;
      // 保存先が中途半端な状態になっていないか、前の値へ戻すベストエフォート。
      final prevValue = previous.value;
      if (prevValue != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_prefsKey, jsonEncode(prevValue.toJson()));
        } catch (e2, s2) {
          log('theme').warning('テーマ設定のロールバック保存に失敗しました', e2, s2);
        }
      }
      return false;
    }
  }

  Future<bool> setMode(AppThemeMode mode) =>
      _update((s) => s.copyWith(mode: mode));

  Future<bool> selectColorTheme(String id) =>
      _update((s) => s.copyWith(colorThemeId: id));

  Future<bool> upsertCustomTheme(AppThemeDefinition def) => _update((s) {
    final list = [...s.customThemes];
    final index = list.indexWhere((t) => t.id == def.id);
    if (index >= 0) {
      list[index] = def;
    } else {
      list.add(def);
    }
    return s.copyWith(customThemes: List.unmodifiable(list));
  });

  /// カスタムテーマの追加・更新と選択を 1 回の保存で行う。
  Future<bool> upsertAndSelectCustomTheme(AppThemeDefinition def) =>
      _update((s) {
        final list = [...s.customThemes];
        final index = list.indexWhere((t) => t.id == def.id);
        if (index >= 0) {
          list[index] = def;
        } else {
          list.add(def);
        }
        return s.copyWith(
          customThemes: List.unmodifiable(list),
          colorThemeId: def.id,
        );
      });

  /// 読み込んだテーマを ID 衝突解決して追加し、選択状態にする。
  Future<AppThemeDefinition?> importCustomTheme(AppThemeDefinition def) async {
    AppThemeDefinition? imported;
    final ok = await _update((s) {
      final id = resolveImportedThemeId(def.id, existingThemeIds(s));
      final nextDef = id == def.id ? def : def.copyWith(id: id);
      imported = nextDef;
      return s.copyWith(
        customThemes: List.unmodifiable([...s.customThemes, nextDef]),
        colorThemeId: nextDef.id,
      );
    });
    return ok ? imported : null;
  }

  Future<bool> deleteCustomTheme(String id) => _update((s) {
    final list = s.customThemes
        .where((t) => t.id != id)
        .toList(growable: false);
    return s.copyWith(
      customThemes: List.unmodifiable(list),
      colorThemeId: s.colorThemeId == id
          ? AppBuiltinThemes.greenId
          : s.colorThemeId,
    );
  });
}

final themeSettingsProvider =
    AsyncNotifierProvider<ThemeSettingsNotifier, ThemeSettings>(
      ThemeSettingsNotifier.new,
    );
