// 一般設定の効果音音量カード。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../audio_settings.dart';

class VoiceSoundEffectVolumeCard extends StatelessWidget {
  const VoiceSoundEffectVolumeCard({
    super.key,
    required this.volume,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double volume;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  static double _roundPercent(double v) => (v * 100).round() / 100;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final clamped = clampSoundEffectVolume(volume);
    final percent = (clamped * 100).round();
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
                  context.l10n.voiceSoundEffectVolume,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text('$percent%', style: text.code),
            ],
          ),
          Slider(
            key: const Key('voiceSoundEffectVolume.slider'),
            min: kMinSoundEffectVolume,
            max: kMaxSoundEffectVolume,
            divisions: 100,
            value: clamped,
            label: '$percent%',
            onChanged: (v) {
              final next = _roundPercent(v);
              if (next == clamped) return;
              onChanged(next);
            },
            onChangeEnd: (v) => onChangeEnd(_roundPercent(v)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                Text('0%', style: text.handle),
                const Spacer(),
                InkWell(
                  key: const Key('voiceSoundEffectVolume.reset'),
                  borderRadius: MvRadius.brSm,
                  onTap: () => onChangeEnd(kDefaultSoundEffectVolume),
                  child: Tooltip(
                    message: context.l10n.voiceReset100,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        context.l10n.voiceReset100,
                        style: text.handle.copyWith(color: colors.textMuted),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Text('100%', style: text.handle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
