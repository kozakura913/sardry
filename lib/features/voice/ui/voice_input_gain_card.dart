// 音声設定の入力ゲインカード。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../voice_models.dart';

class VoiceInputGainCard extends StatefulWidget {
  const VoiceInputGainCard({
    super.key,
    required this.gainDb,
    required this.enabled,
    required this.liveUpdate,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double gainDb;
  final bool enabled;

  /// true のときドラッグ中にリアルタイム反映する（RNNoise 稼働中）。
  /// false のときは 0 dB 跨ぎのトラック再起動連発を防ぐため onChangeEnd で反映する。
  final bool liveUpdate;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  State<VoiceInputGainCard> createState() => _VoiceInputGainCardState();
}

class _VoiceInputGainCardState extends State<VoiceInputGainCard> {
  double? _draggingDb;

  static double _roundHalfDb(double db) => (db * 2).round() / 2;

  static String _formatDb(double db) {
    final rounded = _roundHalfDb(db);
    final sign = rounded >= 0 ? '+' : '';
    return '$sign${rounded.toStringAsFixed(1)} dB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final clamped = clampMicInputGainDb(_draggingDb ?? widget.gainDb);
    final boosted = widget.enabled && clamped > 0.05;
    return MvCard(
      shadow: false,
      color: colors.cardRaised,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.voiceMicGain,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _formatDb(clamped),
                style: boosted
                    ? text.code.copyWith(color: colors.warning)
                    : text.code,
              ),
            ],
          ),
          Slider(
            min: kMinMicInputGainDb,
            max: kMaxMicInputGainDb,
            value: clamped,
            activeColor: boosted ? colors.warning : null,
            onChanged: widget.enabled
                ? (v) {
                    final rounded = _roundHalfDb(v);
                    if (rounded == clamped) return;
                    if (widget.liveUpdate) {
                      widget.onChanged(rounded);
                    } else {
                      setState(() => _draggingDb = rounded);
                    }
                  }
                : null,
            onChangeEnd: widget.enabled
                ? (v) {
                    final rounded = _roundHalfDb(v);
                    if (_draggingDb != null) setState(() => _draggingDb = null);
                    widget.onChangeEnd(rounded);
                  }
                : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('-24 dB', style: text.handle),
                InkWell(
                  borderRadius: MvRadius.brSm,
                  onTap: widget.enabled
                      ? () {
                          if (_draggingDb != null) {
                            setState(() => _draggingDb = null);
                          }
                          widget.onChangeEnd(kDefaultMicInputGainDb);
                        }
                      : null,
                  child: Tooltip(
                    message: context.l10n.voiceResetGain,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        '0 dB',
                        style: widget.enabled
                            ? text.handle.copyWith(color: colors.textMuted)
                            : text.handle,
                      ),
                    ),
                  ),
                ),
                Text('+24 dB', style: text.handle),
              ],
            ),
          ),
          if (!widget.enabled) ...[
            const SizedBox(height: 6),
            Text(
              context.l10n.voiceMicGainUnsupported,
              style: TextStyle(fontSize: 11, color: colors.textDim),
            ),
          ],
        ],
      ),
    );
  }
}
