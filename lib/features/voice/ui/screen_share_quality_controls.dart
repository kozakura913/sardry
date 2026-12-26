// 画面共有の画質（解像度・フレームレート・ビットレート）とコーデックの操作部品。
//
// 設定画面と共有開始ダイアログで共用する。値の保存・反映は呼び出し側に委ね、
// ここでは表示と入力の受け付けだけを行う。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../broadcast_settings.dart';
import 'voice_settings_widgets.dart';

/// 解像度・フレームレート・ビットレートの操作部品。
///
/// 解像度はプリセットのチップ、フレームレートは 5 / 30 / 60 fps のチップ、
/// ビットレートはスライダーと「おまかせ」ボタンで選ぶ。
/// テスト用キーは `'$keyPrefix.resolution.<name>'` / `'$keyPrefix.fps.<fps>'` /
/// `'$keyPrefix.bitrateSlider'` / `'$keyPrefix.bitrateAutoButton'`。
class ScreenShareQualityControls extends StatefulWidget {
  const ScreenShareQualityControls({
    super.key,
    required this.keyPrefix,
    required this.settings,
    required this.onResolutionChanged,
    required this.onFpsChanged,
    required this.onBitrateChanged,
    this.labelStyle,
    this.sliderHeaderPadding = EdgeInsets.zero,
  });

  final String keyPrefix;
  final BroadcastSettings settings;
  final ValueChanged<ScreenShareResolution> onResolutionChanged;
  final ValueChanged<int> onFpsChanged;
  final ValueChanged<int> onBitrateChanged;

  /// 見出し（解像度・フレームレート・ビットレート）の文字スタイル。
  final TextStyle? labelStyle;

  final EdgeInsetsGeometry sliderHeaderPadding;

  @override
  State<ScreenShareQualityControls> createState() =>
      _ScreenShareQualityControlsState();
}

class _ScreenShareQualityControlsState
    extends State<ScreenShareQualityControls> {
  /// スライダーのドラッグ中だけ使う表示用の値。null なら設定値を表示する。
  double? _draggingBitrate;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final settings = widget.settings;
    final prefix = widget.keyPrefix;
    final labelStyle = widget.labelStyle ?? text.section;
    final bitrate =
        (_draggingBitrate ?? settings.screenShareBitrateKbps.toDouble()).clamp(
          kMinScreenShareBitrateKbps.toDouble(),
          kMaxScreenShareBitrateKbps.toDouble(),
        );
    final recommendedBitrate = recommendedScreenShareBitrateKbps(
      resolution: settings.screenShareResolution,
      fps: settings.screenShareFps,
      codec: settings.screenShareCodec,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.voiceScreenShareResolutionTitle, style: labelStyle),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: ScreenShareResolutionChips(
            keyPrefix: prefix,
            value: settings.screenShareResolution,
            onChanged: widget.onResolutionChanged,
          ),
        ),
        const SizedBox(height: 14),
        Text(l10n.voiceScreenShareFpsTitle, style: labelStyle),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: ScreenShareFpsChips(
            keyPrefix: prefix,
            value: settings.screenShareFps,
            onChanged: widget.onFpsChanged,
          ),
        ),
        const SizedBox(height: 10),
        ScreenShareSettingSlider(
          sliderKey: Key('$prefix.bitrateSlider'),
          title: l10n.voiceScreenShareBitrateTitle,
          titleStyle: widget.labelStyle,
          headerPadding: widget.sliderHeaderPadding,
          headerAction: Tooltip(
            message: l10n.voiceScreenShareBitrateAutoTooltip(
              recommendedBitrate,
            ),
            child: OutlinedButton.icon(
              key: Key('$prefix.bitrateAutoButton'),
              onPressed: () {
                if (_draggingBitrate != null) {
                  setState(() => _draggingBitrate = null);
                }
                widget.onBitrateChanged(recommendedBitrate);
              },
              icon: const Icon(Icons.auto_awesome, size: 14),
              label: Text(l10n.voiceScreenShareBitrateAutoAction),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.accentText,
                backgroundColor: colors.accentSurface,
                side: BorderSide(color: colors.accent),
                shape: const RoundedRectangleBorder(
                  borderRadius: MvRadius.brPill,
                ),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          formatValue: l10n.voiceScreenShareBitrateValue,
          min: kMinScreenShareBitrateKbps,
          max: kMaxScreenShareBitrateKbps,
          // 100 kbps 刻み。
          divisions:
              (kMaxScreenShareBitrateKbps - kMinScreenShareBitrateKbps) ~/
              kScreenShareBitrateStepKbps,
          value: bitrate,
          clampValue: clampScreenShareBitrateKbps,
          onChanged: (v) => setState(() => _draggingBitrate = v),
          onChangeEnd: (next) {
            setState(() => _draggingBitrate = null);
            widget.onBitrateChanged(next);
          },
        ),
      ],
    );
  }
}

/// コーデック（VP8 / VP9 / H.264）の選択部品。
///
/// テスト用キーは `'$keyPrefix.codec.<name>'`。
class ScreenShareCodecControls extends StatelessWidget {
  const ScreenShareCodecControls({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
    this.labelStyle,
  });

  final String keyPrefix;
  final ScreenShareCodec value;
  final ValueChanged<ScreenShareCodec> onChanged;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final text = context.appText;

    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.voiceScreenShareCodecTitle,
          style: labelStyle ?? text.section,
        ),
        const SizedBox(height: 6),
        ScreenShareCodecChips(
          keyPrefix: keyPrefix,
          value: value,
          onChanged: onChanged,
        ),
        const SizedBox(height: 4),
        Text(l10n.voiceScreenShareCodecNote, style: text.handle),
      ],
    );
  }
}
