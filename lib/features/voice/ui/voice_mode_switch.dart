// 音声設定の入力モード切り替え（VAD / プッシュトゥトーク）。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../voice_models.dart';

class VoiceModeSwitch extends StatelessWidget {
  const VoiceModeSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final VoiceInputMode value;
  final ValueChanged<VoiceInputMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    Widget seg(VoiceInputMode m, String label) {
      final on = m == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(m),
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
                color: on ? colors.onAccent : colors.textMuted,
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
          seg(VoiceInputMode.vad, context.l10n.voiceInputModeVad),
          seg(VoiceInputMode.pushToTalk, context.l10n.voiceInputModePtt),
        ],
      ),
    );
  }
}
