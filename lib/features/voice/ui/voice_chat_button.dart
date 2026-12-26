// 通話画面ヘッダーのチャットボタン（未読ドット付き）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../../app/l10n.dart';
import '../../../app/navigation.dart';
import '../../../app/theme.dart';
import '../../../core/client_manager.dart';
import '../../chat/unread_badges.dart';

class VoiceChatButton extends ConsumerWidget {
  const VoiceChatButton({super.key, required this.room, required this.compact});
  final Room room;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    // 未読ドットだけリアルタイム更新するため、この小ウィジェット内で syncTick を監視する。
    ref.watch(syncTickProvider);
    final sidePaneOpen =
        !compact && ref.watch(navProvider.select((s) => s.showVoiceChatPane));
    final hasUnread = !sidePaneOpen && unreadOf(room).unread;
    final tooltip = compact
        ? context.l10n.voiceChatTooltip
        : sidePaneOpen
        ? context.l10n.voiceChatSidePaneClose
        : context.l10n.voiceChatSidePaneOpen;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Tooltip(
          message: tooltip,
          child: Material(
            color: sidePaneOpen ? colors.accentSurface : colors.input,
            shape: CircleBorder(
              side: BorderSide(
                color: sidePaneOpen
                    ? colors.accentBright
                    : colors.accentBright.withValues(alpha: 0),
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                final n = ref.read(navProvider.notifier);
                if (compact) {
                  n.setMainView(MainView.chat);
                } else {
                  n.toggleVoiceChatPane();
                }
              },
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  Icons.chat_bubble_outline,
                  size: 18,
                  color: sidePaneOpen ? colors.accentBright : colors.text,
                ),
              ),
            ),
          ),
        ),
        if (hasUnread)
          Positioned(
            right: 1,
            top: 1,
            child: IgnorePointer(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colors.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.card, width: 1.5),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
