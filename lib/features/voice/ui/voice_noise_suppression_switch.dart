// 音声設定のノイズ抑制切り替え。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../voice_models.dart';

class VoiceNoiseSuppressionSwitch extends StatelessWidget {
  const VoiceNoiseSuppressionSwitch({
    super.key,
    required this.value,
    required this.rnnoiseEnabled,
    required this.onChanged,
  });

  final NoiseSuppressionMode value;
  final bool rnnoiseEnabled;
  final ValueChanged<NoiseSuppressionMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    Widget seg(NoiseSuppressionMode m, String label, {bool enabled = true}) {
      final on = m == value;
      return Expanded(
        child: Tooltip(
          message: enabled ? '' : context.l10n.voiceRnnoiseNotSupported,
          child: GestureDetector(
            onTap: enabled ? () => onChanged(m) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                gradient: on ? colors.accentGradient : null,
                borderRadius: MvRadius.brPill,
              ),
              alignment: Alignment.center,
              child: Text(
                '${on ? '●' : '○'} $label',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: on
                      ? colors.onAccent
                      : enabled
                      ? colors.textMuted
                      : colors.textDim,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.input,
        borderRadius: MvRadius.brPill,
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          seg(NoiseSuppressionMode.off, context.l10n.voiceOff),
          seg(
            NoiseSuppressionMode.rnnoise,
            rnnoiseEnabled
                ? 'RNNoise'
                : context.l10n.voiceNoiseSuppressionWebrtc,
          ),
        ],
      ),
    );
  }
}
