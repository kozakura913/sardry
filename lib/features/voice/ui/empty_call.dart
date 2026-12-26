// 通話に誰も参加していないときの空表示。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';

class EmptyCall extends StatelessWidget {
  const EmptyCall({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: MvCard(
          shadow: false,
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.headset_mic_outlined,
                size: 44,
                color: colors.accentBright,
              ),
              const SizedBox(height: 12),
              Text(
                context.l10n.voiceEmptyTitle,
                style: text.header,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                context.l10n.voiceEmptyBody,
                style: text.dim,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
