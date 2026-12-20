// 返信・編集のターゲットを示すバー。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'composer_state.dart';

class TargetBar extends StatelessWidget {
  const TargetBar({super.key, required this.target, required this.onCancel});
  final ComposerTarget target;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final editing = target.editing != null;
    final e = (target.editing ?? target.replyTo)!;
    final who = e.senderFromMemoryOrFallback.calcDisplayname();
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: MvColors.accentSurface.withValues(alpha: 0.6),
        borderRadius: MvRadius.brPill,
        border: Border.all(color: MvColors.accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(
            editing ? Icons.edit_outlined : Icons.reply,
            size: 14,
            color: MvColors.accentText,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              editing
                  ? context.l10n.chatEditingMessage
                  : context.l10n.chatReplyingTo(who),
              style: const TextStyle(
                color: MvColors.accentText,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          InkWell(
            onTap: onCancel,
            customBorder: const CircleBorder(),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.close, size: 14, color: MvColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
