// AppPalette から ThemeData と ThemeExtension を組み立てる。

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../theme.dart' show MvFonts, MvRadius;
import 'app_builtin_themes.dart';
import 'app_palette.dart';
import 'app_typography.dart';

/// テーマのパレットと文字スタイルを保持する ThemeExtension。
@immutable
class AppThemeData extends ThemeExtension<AppThemeData> {
  const AppThemeData({required this.palette, required this.text});

  final AppPalette palette;
  final AppTypography text;

  @override
  AppThemeData copyWith({AppPalette? palette, AppTypography? text}) =>
      AppThemeData(palette: palette ?? this.palette, text: text ?? this.text);

  @override
  AppThemeData lerp(ThemeExtension<AppThemeData>? other, double t) {
    if (other is! AppThemeData) return this;
    return AppThemeData(
      palette: AppPalette.lerp(palette, other.palette, t),
      text: AppTypography.lerp(text, other.text, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppThemeData && palette == other.palette && text == other.text;

  @override
  int get hashCode => Object.hash(palette, text);
}

/// 現在のテーマのパレット・文字スタイルを参照する。
extension AppThemeContext on BuildContext {
  AppThemeData get appTheme {
    final theme = Theme.of(this);
    final ext = theme.extension<AppThemeData>();
    if (ext != null) return ext;
    // ThemeExtension が無いツリー（テスト等）では既定のグリーンにフォールバック。
    final palette = theme.brightness == Brightness.light
        ? AppBuiltinThemes.green.light
        : AppBuiltinThemes.green.dark;
    return AppThemeData(
      palette: palette,
      text: AppTypography.fromPalette(palette),
    );
  }

  AppPalette get appColors => appTheme.palette;

  AppTypography get appText => appTheme.text;
}

Color _onErrorColor(AppPalette palette) {
  const white = Colors.white;
  final dark = palette.background;
  return contrastRatio(white, palette.danger) >=
          contrastRatio(dark, palette.danger)
      ? white
      : dark;
}

/// パレットからアプリ全体の [ThemeData] を組み立てる。
ThemeData buildAppTheme(AppPalette palette) {
  final isDark = palette.brightness == Brightness.dark;
  final onError = _onErrorColor(palette);
  final scheme = ColorScheme(
    brightness: palette.brightness,
    primary: palette.accentBright,
    onPrimary: palette.onAccent,
    secondary: palette.accent,
    onSecondary: palette.onAccent,
    surface: palette.card,
    onSurface: palette.text,
    surfaceContainerLowest: palette.background,
    surfaceContainerLow: palette.base,
    surfaceContainer: palette.card,
    surfaceContainerHigh: palette.cardRaised,
    surfaceContainerHighest: palette.input,
    error: palette.danger,
    onError: onError,
    outline: palette.borderStrong,
    outlineVariant: palette.border,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: palette.brightness,
    colorScheme: scheme,
    fontFamily: MvFonts.sans,
    fontFamilyFallback: MvFonts.sansFallback,
    scaffoldBackgroundColor: palette.base,
    canvasColor: palette.base,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.compact,
  );

  OutlineInputBorder inputBorder(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: MvRadius.brLg,
    borderSide: BorderSide(color: c, width: w),
  );

  return base.copyWith(
    extensions: [
      AppThemeData(palette: palette, text: AppTypography.fromPalette(palette)),
    ],
    textTheme: base.textTheme.apply(
      bodyColor: palette.text,
      displayColor: palette.textStrong,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.base,
      foregroundColor: palette.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      systemOverlayStyle: isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    dividerTheme: DividerThemeData(
      color: palette.border,
      thickness: 1,
      space: 1,
    ),
    cardTheme: CardThemeData(
      color: palette.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(borderRadius: MvRadius.brCard),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.input,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: TextStyle(color: palette.textDim),
      labelStyle: TextStyle(color: palette.textMuted),
      border: inputBorder(palette.border),
      enabledBorder: inputBorder(palette.border),
      focusedBorder: inputBorder(palette.accent, 1.5),
      errorBorder: inputBorder(palette.danger),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.accentBright,
        foregroundColor: palette.onAccent,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        side: BorderSide(color: palette.borderStrong),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: palette.accentText,
        shape: const StadiumBorder(),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: palette.textMuted),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: palette.input,
        borderRadius: MvRadius.brSm,
      ),
      textStyle: TextStyle(color: palette.text, fontSize: 12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.cardRaised,
      shape: RoundedRectangleBorder(
        borderRadius: MvRadius.brLg,
        side: BorderSide(color: palette.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: MvRadius.brCard,
        side: BorderSide(color: palette.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.cardRaised,
      contentTextStyle: TextStyle(color: palette.text),
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: MvRadius.brLg),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? palette.onAccent
            : palette.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? palette.accentBright
            : palette.input,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: palette.accentBright,
      inactiveTrackColor: palette.input,
      thumbColor: palette.accentText,
      disabledThumbColor: palette.textDim,
      thumbShape: _AppSliderThumbShape(borderColor: palette.background),
      overlayColor: palette.accent.withValues(alpha: 0.2),
      trackHeight: 6,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(palette.borderStrong),
      radius: MvRadius.pill,
      thickness: const WidgetStatePropertyAll(6),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: palette.accentBright,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? palette.accentBright : null,
      ),
      checkColor: WidgetStatePropertyAll(palette.onAccent),
      side: BorderSide(color: palette.textMuted, width: 1.5),
    ),
  );
}

/// スライダーのつまみ。塗りは `accentText`、縁取りは背景色で、
/// 明暗どちらのトラック上でも見分けられるようにする。
class _AppSliderThumbShape extends SliderComponentShape {
  const _AppSliderThumbShape({required this.borderColor});

  final Color borderColor;
  static const radius = 7.0;
  static const borderWidth = 2.0;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.fromRadius(radius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final fill =
        ColorTween(
          begin: sliderTheme.disabledThumbColor,
          end: sliderTheme.thumbColor,
        ).evaluate(enableAnimation) ??
        borderColor;
    final canvas = context.canvas;
    canvas.drawCircle(center, radius, Paint()..color = fill);
    canvas.drawCircle(
      center,
      radius - borderWidth / 2,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }
}
