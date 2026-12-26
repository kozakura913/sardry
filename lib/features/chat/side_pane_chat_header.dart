// 通話横のチャットサイドペイン用ヘッダー。

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';

class SidePaneChatHeader extends StatelessWidget {
  const SidePaneChatHeader({
    super.key,
    required this.room,
    this.onExpand,
    this.onClose,
  });

  final Room room;
  final VoidCallback? onExpand;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 18,
              color: colors.accentBright,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.l10n.chatCallChat,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.header,
              ),
            ),
            if (room.encrypted) ...[
              const SizedBox(width: 8),
              const MvTag('E2EE', icon: Icons.lock_outline),
            ],
            const Spacer(),
            if (onExpand != null)
              MvRoundButton(
                icon: Icons.open_in_full,
                tooltip: context.l10n.chatOpenFullscreen,
                size: 32,
                iconSize: 16,
                onPressed: onExpand,
              ),
            if (onClose != null) ...[
              const SizedBox(width: 6),
              MvRoundButton(
                icon: Icons.close,
                tooltip: context.l10n.chatCloseSidePane,
                size: 32,
                iconSize: 16,
                onPressed: onClose,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
