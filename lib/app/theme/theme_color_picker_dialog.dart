// テーマエディタのカラーピッカーダイアログ（flutter_colorpicker 使用）。

import 'dart:math' as math;

import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../l10n.dart';
import '../theme.dart' show MvRadius;
import 'app_color_token.dart';
import 'app_palette.dart';
import 'app_theme.dart';

const _pickerPresets = <Color>[
  Color(0xFFFFFFFF),
  Color(0xFFE5E7EB),
  Color(0xFF9CA3AF),
  Color(0xFF111215),
  Color(0xFF1D1F24),
  Color(0xFFF43F5E),
  Color(0xFFF59E0B),
  Color(0xFFFBBF24),
  Color(0xFF4ADE80),
  Color(0xFF38BDF8),
  Color(0xFF4F8FD9),
  Color(0xFFC95B84),
  Color(0xFF8B6FD6),
  Color(0xFF86B300),
];

class ThemeColorPickerDialog extends StatefulWidget {
  const ThemeColorPickerDialog({
    super.key,
    required this.label,
    required this.token,
    required this.initial,
    required this.palette,
    required this.onChanged,
  });

  final String label;
  final AppColorToken token;
  final Color initial;
  final AppPalette palette;
  final ValueChanged<Color> onChanged;

  @override
  State<ThemeColorPickerDialog> createState() => _ThemeColorPickerDialogState();
}

class _ThemeColorPickerDialogState extends State<ThemeColorPickerDialog> {
  late HSVColor _currentHsv;

  bool get _enableAlpha => widget.token == AppColorToken.shadow;

  Color get _current => _currentHsv.toColor();

  HSVColor _normalizeHsv(HSVColor hsv) =>
      _enableAlpha ? hsv : hsv.withAlpha(1.0);

  @override
  void initState() {
    super.initState();
    _currentHsv = _normalizeHsv(HSVColor.fromColor(widget.initial));
  }

  void _applyColor(Color color) {
    final normalized = _enableAlpha ? color : color.withValues(alpha: 1.0);
    final hsv = HSVColor.fromColor(normalized);
    // 無彩色（白・グレー・黒）では HSVColor.fromColor が色相 0 を返すため、
    // 直前の色相を保持して彩度を戻したときに元の色相へ復帰できるようにする。
    final nextHsv = hsv.saturation == 0 || hsv.value == 0
        ? hsv.withHue(_currentHsv.hue)
        : hsv;
    setState(() => _currentHsv = nextHsv);
    widget.onChanged(normalized);
  }

  void _applyHsv(HSVColor hsv) {
    final normalized = _normalizeHsv(hsv);
    setState(() => _currentHsv = normalized);
    widget.onChanged(normalized.toColor());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    final ratio = contrastRatioForToken(widget.palette, widget.token, _current);
    final requirement = widget.token.contrastRequirement;
    final low =
        ratio != null && requirement != null && ratio < requirement.minRatio;
    // AlertDialog は既定で左右 40px の inset、本文は左右 24px の padding を持つ。
    // IntrinsicWidth 配下では LayoutBuilder が使えないため MediaQuery から算出する。
    final screenWidth = MediaQuery.sizeOf(context).width;
    final available = math.max(0.0, screenWidth - 80.0 - 48.0);
    final contentWidth = math.min(340.0, available);
    final pickerWidth = math.min(280.0, contentWidth);
    return AlertDialog(
      title: Text(l10n.settingsThemePickerTitle(widget.label)),
      content: SizedBox(
        width: contentWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _current,
                  borderRadius: MvRadius.brSm,
                  border: Border.all(color: colors.borderStrong),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: ColorPicker(
                  key: const Key('themeEditor.picker'),
                  pickerColor: _current,
                  pickerHsvColor: _currentHsv,
                  onColorChanged: _applyColor,
                  onHsvColorChanged: _applyHsv,
                  enableAlpha: _enableAlpha,
                  hexInputBar: false,
                  labelTypes: const [],
                  colorPickerWidth: pickerWidth,
                  portraitOnly: true,
                  pickerAreaHeightPercent: 0.7,
                  pickerAreaBorderRadius: MvRadius.brSm,
                ),
              ),
              const SizedBox(height: 8),
              Text(l10n.settingsThemePickerPresets, style: text.dim),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < _pickerPresets.length; i++)
                    InkWell(
                      key: Key('themeEditor.picker.preset.$i'),
                      borderRadius: MvRadius.brSm,
                      onTap: () => _applyColor(_pickerPresets[i]),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: _pickerPresets[i],
                          borderRadius: MvRadius.brSm,
                          border: Border.all(
                            color: _current == _pickerPresets[i]
                                ? colors.accentBright
                                : colors.borderStrong,
                            width: _current == _pickerPresets[i] ? 2 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (ratio != null) ...[
                const SizedBox(height: 10),
                Text(
                  l10n.settingsThemePickerContrast(ratio.toStringAsFixed(1)),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: low ? colors.warning : colors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonClose),
        ),
      ],
    );
  }
}

/// カラーピッカーを開く色フィールド。
class ThemeColorField extends StatelessWidget {
  const ThemeColorField({
    super.key,
    this.keyPrefix = 'themeEditor.color',
    required this.token,
    required this.palette,
    required this.onChanged,
  });

  final String keyPrefix;
  final AppColorToken token;
  final AppPalette palette;
  final ValueChanged<Color> onChanged;

  Future<void> _openPicker(BuildContext context) async {
    final label = token.label(context.l10n);
    await showDialog<void>(
      context: context,
      builder: (_) => ThemeColorPickerDialog(
        label: label,
        token: token,
        initial: palette.colorOf(token),
        palette: palette,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final label = token.label(l10n);
    final value = palette.colorOf(token);
    final requirement = token.contrastRequirement;
    final ratio = contrastRatioForToken(palette, token, value);
    final lowContrast =
        ratio != null && requirement != null && ratio < requirement.minRatio;
    return Column(
      key: Key('$keyPrefix.${token.jsonKey}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            InkWell(
              key: Key('$keyPrefix.${token.jsonKey}.picker'),
              borderRadius: MvRadius.brSm,
              onTap: () => _openPicker(context),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: value,
                  borderRadius: MvRadius.brSm,
                  border: Border.all(color: colors.borderStrong),
                ),
                child: Icon(
                  Icons.colorize,
                  size: 16,
                  color: readableForegroundOn(value),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 12.5, color: colors.text),
              ),
            ),
          ],
        ),
        if (lowContrast)
          Padding(
            padding: const EdgeInsets.only(left: 48, top: 4),
            child: Text(
              l10n.settingsThemeContrastLowDetail(ratio.toStringAsFixed(1)),
              key: Key('$keyPrefix.${token.jsonKey}.warning'),
              style: TextStyle(fontSize: 10.5, color: colors.warning),
            ),
          ),
      ],
    );
  }
}

/// ラベル文字列を取得するテスト・外部向けヘルパー。
String colorTokenLabel(AppLocalizations l10n, AppColorToken token) =>
    token.label(l10n);
