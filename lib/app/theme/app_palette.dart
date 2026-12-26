// テーマの色パレット（AppPalette）・テーマ定義（AppThemeDefinition）と
// JSON 変換・検証。

import 'dart:math' as math;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_color_token.dart';

part 'app_palette.freezed.dart';

/// `#RRGGBB` または `#AARRGGBB`（Flutter の `Color(0xAARRGGBB)` と同じ桁順）。
final _hexColorPattern = RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');

/// テーマ ID の形式。
final appThemeIdPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$');

/// テーマ定義・パレット検証エラーの種類。
enum AppThemeValidationKind {
  structure,
  schema,
  version,
  id,
  name,
  missingToken,
  invalidColor,
}

/// 検証エラー。既存の `FormatException` としても扱える。
class AppThemeValidationException implements FormatException {
  const AppThemeValidationException(
    this.kind,
    this.message, {
    this.field,
    this.source,
    this.offset,
  });

  final AppThemeValidationKind kind;
  final String? field;

  @override
  final String message;

  @override
  final Object? source;

  @override
  final int? offset;

  @override
  String toString() => 'FormatException: $message';
}

/// テーマ定義 JSON の色文字列を [Color] に変換する。
///
/// 形式が不正な場合は [FormatException] を投げる。
Color parseAppColor(String value) {
  if (!_hexColorPattern.hasMatch(value)) {
    throw AppThemeValidationException(
      AppThemeValidationKind.invalidColor,
      'invalid color "$value": expected #RRGGBB or #AARRGGBB',
    );
  }
  final hex = value.substring(1);
  final argb = hex.length == 6 ? 'FF$hex' : hex;
  return Color(int.parse(argb, radix: 16));
}

/// [Color] を JSON 用の色文字列に変換する。
///
/// 不透明なら `#RRGGBB`、半透明なら `#AARRGGBB` にする。
String formatAppColor(Color color) {
  final argb = color.toARGB32();
  final alpha = (argb >> 24) & 0xFF;
  final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
  if (alpha == 0xFF) return '#$rgb';
  final a = alpha.toRadixString(16).padLeft(2, '0').toUpperCase();
  return '#$a$rgb';
}

/// WCAG 2.x の相対輝度（sRGB）。
double relativeLuminance(Color color) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  final r = channel(color.r);
  final g = channel(color.g);
  final b = channel(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// 2 色のコントラスト比（1.0〜21.0）。WCAG 2.x 準拠。
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// 背景色 [background] 上で読みやすい前景色（白または `#14180A`）を返す。
/// アバターやスウォッチなど、テーマに依存しない固定背景に使う。
Color readableForegroundOn(Color background) {
  const dark = Color(0xFF14180A);
  return contrastRatio(Colors.white, background) >=
          contrastRatio(dark, background)
      ? Colors.white
      : dark;
}

/// トークンのコントラスト基準に対する最悪のコントラスト比。
///
/// [token] に確認基準が無い場合は null。
double? contrastRatioForToken(
  AppPalette palette,
  AppColorToken token,
  Color color,
) {
  final requirement = token.contrastRequirement;
  if (requirement == null) return null;
  var worst = double.infinity;
  for (final background in requirement.backgrounds) {
    final ratio = contrastRatio(color, palette.colorOf(background));
    if (ratio < worst) worst = ratio;
  }
  return worst;
}

/// テーマの色パレット（28 トークン）。
@freezed
class AppPalette with _$AppPalette {
  const AppPalette({
    required this.brightness,
    required this.background,
    required this.base,
    required this.card,
    required this.cardRaised,
    required this.input,
    required this.hover,
    required this.border,
    required this.borderStrong,
    required this.textStrong,
    required this.text,
    required this.textSoft,
    required this.textMuted,
    required this.textDim,
    required this.accent,
    required this.accentBright,
    required this.accentGradientEnd,
    required this.accentText,
    required this.accentCode,
    required this.accentSurface,
    required this.accentSurfaceDeep,
    required this.onAccent,
    required this.danger,
    required this.dangerSurface,
    required this.warning,
    required this.info,
    required this.online,
    required this.idle,
    required this.shadow,
  });

  /// JSON の 1 パレットから生成する。欠落・型不正・色形式不正は [FormatException]。
  factory AppPalette.fromJson(
    Map<String, Object?> json, {
    required Brightness brightness,
  }) {
    Color read(AppColorToken token) {
      final key = token.jsonKey;
      if (!json.containsKey(key)) {
        throw AppThemeValidationException(
          AppThemeValidationKind.missingToken,
          'AppPalette: missing key "$key"',
          field: key,
        );
      }
      final raw = json[key];
      if (raw is! String) {
        throw AppThemeValidationException(
          AppThemeValidationKind.invalidColor,
          'AppPalette: "$key" must be a color string',
          field: key,
        );
      }
      try {
        return parseAppColor(raw);
      } on FormatException catch (e) {
        throw AppThemeValidationException(
          AppThemeValidationKind.invalidColor,
          'AppPalette: "$key": ${e.message}',
          field: key,
        );
      }
    }

    final colors = <AppColorToken, Color>{
      for (final token in AppColorToken.values) token: read(token),
    };
    return AppPalette(
      brightness: brightness,
      background: colors[AppColorToken.background]!,
      base: colors[AppColorToken.base]!,
      card: colors[AppColorToken.card]!,
      cardRaised: colors[AppColorToken.cardRaised]!,
      input: colors[AppColorToken.input]!,
      hover: colors[AppColorToken.hover]!,
      border: colors[AppColorToken.border]!,
      borderStrong: colors[AppColorToken.borderStrong]!,
      textStrong: colors[AppColorToken.textStrong]!,
      text: colors[AppColorToken.text]!,
      textSoft: colors[AppColorToken.textSoft]!,
      textMuted: colors[AppColorToken.textMuted]!,
      textDim: colors[AppColorToken.textDim]!,
      accent: colors[AppColorToken.accent]!,
      accentBright: colors[AppColorToken.accentBright]!,
      accentGradientEnd: colors[AppColorToken.accentGradientEnd]!,
      accentText: colors[AppColorToken.accentText]!,
      accentCode: colors[AppColorToken.accentCode]!,
      accentSurface: colors[AppColorToken.accentSurface]!,
      accentSurfaceDeep: colors[AppColorToken.accentSurfaceDeep]!,
      onAccent: colors[AppColorToken.onAccent]!,
      danger: colors[AppColorToken.danger]!,
      dangerSurface: colors[AppColorToken.dangerSurface]!,
      warning: colors[AppColorToken.warning]!,
      info: colors[AppColorToken.info]!,
      online: colors[AppColorToken.online]!,
      idle: colors[AppColorToken.idle]!,
      shadow: colors[AppColorToken.shadow]!,
    );
  }

  final Brightness brightness;
  // 面
  final Color background;
  final Color base;
  final Color card;
  final Color cardRaised;
  final Color input;
  final Color hover;
  final Color border;
  final Color borderStrong;
  // テキスト
  final Color textStrong;
  final Color text;
  final Color textSoft;
  final Color textMuted;
  final Color textDim;
  // アクセント
  final Color accent;
  final Color accentBright;
  final Color accentGradientEnd;
  final Color accentText;
  final Color accentCode;
  final Color accentSurface;
  final Color accentSurfaceDeep;
  final Color onAccent;
  // ステータス
  final Color danger;
  final Color dangerSurface;
  final Color warning;
  final Color info;
  final Color online;
  final Color idle;
  // 効果
  final Color shadow;

  /// JSON の 1 パレット（28 色、`#RRGGBB` / `#AARRGGBB`）。
  Map<String, Object?> toJson() => {
    for (final token in AppColorToken.values)
      token.jsonKey: formatAppColor(colorOf(token)),
  };

  /// トークンの色を取得する。
  Color colorOf(AppColorToken token) => switch (token) {
    AppColorToken.background => background,
    AppColorToken.base => base,
    AppColorToken.card => card,
    AppColorToken.cardRaised => cardRaised,
    AppColorToken.input => input,
    AppColorToken.hover => hover,
    AppColorToken.border => border,
    AppColorToken.borderStrong => borderStrong,
    AppColorToken.textStrong => textStrong,
    AppColorToken.text => text,
    AppColorToken.textSoft => textSoft,
    AppColorToken.textMuted => textMuted,
    AppColorToken.textDim => textDim,
    AppColorToken.accent => accent,
    AppColorToken.accentBright => accentBright,
    AppColorToken.accentGradientEnd => accentGradientEnd,
    AppColorToken.accentText => accentText,
    AppColorToken.accentCode => accentCode,
    AppColorToken.accentSurface => accentSurface,
    AppColorToken.accentSurfaceDeep => accentSurfaceDeep,
    AppColorToken.onAccent => onAccent,
    AppColorToken.danger => danger,
    AppColorToken.dangerSurface => dangerSurface,
    AppColorToken.warning => warning,
    AppColorToken.info => info,
    AppColorToken.online => online,
    AppColorToken.idle => idle,
    AppColorToken.shadow => shadow,
  };

  /// トークンの色だけを差し替えたパレットを返す。
  AppPalette withColor(AppColorToken token, Color color) => switch (token) {
    AppColorToken.background => copyWith(background: color),
    AppColorToken.base => copyWith(base: color),
    AppColorToken.card => copyWith(card: color),
    AppColorToken.cardRaised => copyWith(cardRaised: color),
    AppColorToken.input => copyWith(input: color),
    AppColorToken.hover => copyWith(hover: color),
    AppColorToken.border => copyWith(border: color),
    AppColorToken.borderStrong => copyWith(borderStrong: color),
    AppColorToken.textStrong => copyWith(textStrong: color),
    AppColorToken.text => copyWith(text: color),
    AppColorToken.textSoft => copyWith(textSoft: color),
    AppColorToken.textMuted => copyWith(textMuted: color),
    AppColorToken.textDim => copyWith(textDim: color),
    AppColorToken.accent => copyWith(accent: color),
    AppColorToken.accentBright => copyWith(accentBright: color),
    AppColorToken.accentGradientEnd => copyWith(accentGradientEnd: color),
    AppColorToken.accentText => copyWith(accentText: color),
    AppColorToken.accentCode => copyWith(accentCode: color),
    AppColorToken.accentSurface => copyWith(accentSurface: color),
    AppColorToken.accentSurfaceDeep => copyWith(accentSurfaceDeep: color),
    AppColorToken.onAccent => copyWith(onAccent: color),
    AppColorToken.danger => copyWith(danger: color),
    AppColorToken.dangerSurface => copyWith(dangerSurface: color),
    AppColorToken.warning => copyWith(warning: color),
    AppColorToken.info => copyWith(info: color),
    AppColorToken.online => copyWith(online: color),
    AppColorToken.idle => copyWith(idle: color),
    AppColorToken.shadow => copyWith(shadow: color),
  };

  /// アクセントのグラデーション（ロゴ・主要ボタン）。
  LinearGradient get accentGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accentGradientEnd],
  );

  /// VAD レベルメーター用（アクセント → 警告 → 危険）。
  LinearGradient get meterGradient => LinearGradient(
    colors: [accent, accentGradientEnd, warning, danger],
    stops: const [0, 0.68, 0.86, 1],
  );

  /// アバターのフォールバック色（ユーザー ID のハッシュで選ぶ）。
  /// ダーク・ライトどちらでも使える固定 8 色。
  static const avatarPalette = [
    Color(0xFF38BDF8),
    Color(0xFFF59E0B),
    Color(0xFFC084FC),
    Color(0xFF2DD4BF),
    Color(0xFFFB7185),
    Color(0xFFA3D900),
    Color(0xFF60A5FA),
    Color(0xFFFBBF24),
  ];

  static Color avatarColorFor(String seed) {
    var h = 0;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return avatarPalette[h % avatarPalette.length];
  }

  static AppPalette lerp(AppPalette a, AppPalette b, double t) {
    var result = a.copyWith(brightness: t < 0.5 ? a.brightness : b.brightness);
    for (final token in AppColorToken.values) {
      final blended =
          Color.lerp(a.colorOf(token), b.colorOf(token), t) ?? b.colorOf(token);
      result = result.withColor(token, blended);
    }
    return result;
  }
}

/// 1 テーマの定義（ダーク・ライト両方のパレット）。
@freezed
class AppThemeDefinition with _$AppThemeDefinition {
  const AppThemeDefinition({
    required this.id,
    required this.name,
    required this.dark,
    required this.light,
  });

  static const schema = 'sardry.theme';
  static const version = 1;

  /// テーマ定義 JSON を検証して読み込む。
  ///
  /// schema / version / id / name / palettes の欠落・不正は [FormatException]。
  /// 未知のキーは将来拡張用として無視する。
  factory AppThemeDefinition.fromJson(Map<String, Object?> json) {
    final schemaValue = json['schema'];
    if (schemaValue != schema) {
      throw AppThemeValidationException(
        AppThemeValidationKind.schema,
        'AppThemeDefinition: unsupported schema "$schemaValue" (expected "$schema")',
      );
    }
    final versionValue = json['version'];
    if (versionValue != version) {
      throw AppThemeValidationException(
        AppThemeValidationKind.version,
        'AppThemeDefinition: unsupported version "$versionValue" (expected $version)',
      );
    }
    final idValue = json['id'];
    if (idValue is! String || !appThemeIdPattern.hasMatch(idValue)) {
      throw AppThemeValidationException(
        AppThemeValidationKind.id,
        'AppThemeDefinition: invalid id "$idValue"',
      );
    }
    final nameValue = json['name'];
    if (nameValue is! String ||
        nameValue.trim().isEmpty ||
        nameValue.trim().characters.length > 40) {
      throw const AppThemeValidationException(
        AppThemeValidationKind.name,
        'AppThemeDefinition: invalid name (must be 1-40 characters)',
      );
    }
    final palettesValue = json['palettes'];
    if (palettesValue is! Map) {
      throw const AppThemeValidationException(
        AppThemeValidationKind.structure,
        'AppThemeDefinition: "palettes" must be an object',
      );
    }
    final palettes = _stringKeyedMap(
      palettesValue,
      'AppThemeDefinition.palettes',
    );
    final darkValue = palettes['dark'];
    if (darkValue is! Map) {
      throw const AppThemeValidationException(
        AppThemeValidationKind.structure,
        'AppThemeDefinition: missing "palettes.dark"',
      );
    }
    final lightValue = palettes['light'];
    if (lightValue is! Map) {
      throw const AppThemeValidationException(
        AppThemeValidationKind.structure,
        'AppThemeDefinition: missing "palettes.light"',
      );
    }
    return AppThemeDefinition(
      id: idValue,
      name: nameValue,
      dark: AppPalette.fromJson(
        _stringKeyedMap(darkValue, 'AppThemeDefinition.palettes.dark'),
        brightness: Brightness.dark,
      ),
      light: AppPalette.fromJson(
        _stringKeyedMap(lightValue, 'AppThemeDefinition.palettes.light'),
        brightness: Brightness.light,
      ),
    );
  }

  final String id;
  final String name;
  final AppPalette dark;
  final AppPalette light;

  bool get isBuiltin => id.startsWith('builtin.');

  Map<String, Object?> toJson() => {
    'schema': schema,
    'version': version,
    'id': id,
    'name': name,
    'palettes': {'dark': dark.toJson(), 'light': light.toJson()},
  };
}

Map<String, Object?> _stringKeyedMap(Map<Object?, Object?> raw, String name) {
  final out = <String, Object?>{};
  raw.forEach((key, value) {
    if (key is! String) {
      throw AppThemeValidationException(
        AppThemeValidationKind.structure,
        '$name: keys must be strings',
      );
    }
    out[key] = value;
  });
  return out;
}
