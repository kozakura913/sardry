// テーマエディタのコントラスト警告サマリー。

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme.dart' show MvFonts, MvRadius;
import 'app_palette.dart';
import 'app_theme.dart';

class ThemeContrastSummary extends StatelessWidget {
  const ThemeContrastSummary({super.key, required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    // ステータス色を文字として使うため、背景とのコントラストが足りない
    // カスタムテーマでも読めるようフォールバックする。
    final goodColor = contrastRatio(colors.online, colors.cardRaised) >= 4.5
        ? colors.online
        : colors.textStrong;
    final lowColor = contrastRatio(colors.warning, colors.cardRaised) >= 4.5
        ? colors.warning
        : colors.textStrong;
    final rows = <({String label, double ratio})>[
      (
        label: l10n.settingsThemeContrastBodyCard,
        ratio: contrastRatio(palette.text, palette.card),
      ),
      (
        label: l10n.settingsThemeContrastAccentTextCard,
        ratio: contrastRatio(palette.accentText, palette.card),
      ),
      (
        label: l10n.settingsThemeContrastAccentTextSurface,
        ratio: contrastRatio(palette.accentText, palette.accentSurface),
      ),
      (
        label: l10n.settingsThemeContrastOnAccent,
        ratio: contrastRatio(palette.onAccent, palette.accentBright),
      ),
    ];
    return Container(
      key: const Key('themeEditor.contrastSummary'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.cardRaised,
        borderRadius: MvRadius.brLg,
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.settingsThemeContrastTitle, style: text.section),
          const SizedBox(height: 6),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      row.label,
                      style: TextStyle(fontSize: 12, color: colors.textSoft),
                    ),
                  ),
                  Text(
                    '${row.ratio.toStringAsFixed(1)}:1',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFamily: MvFonts.mono,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    row.ratio >= 4.5 ? Icons.check_circle : Icons.warning_amber,
                    size: 14,
                    color: row.ratio >= 4.5 ? goodColor : lowColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    row.ratio >= 4.5
                        ? l10n.settingsThemeContrastGood
                        : l10n.settingsThemeContrastLow,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: row.ratio >= 4.5 ? goodColor : lowColor,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
