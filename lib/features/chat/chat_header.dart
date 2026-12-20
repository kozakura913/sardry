// チャット画面のヘッダー。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../spaces/space_tree.dart';
import 'members_toggle.dart';

class ChatHeader extends ConsumerWidget {
  const ChatHeader({
    super.key,
    required this.room,
    this.onOpenDrawer,
    this.onOpenMembers,
  });
  final Room room;
  final VoidCallback? onOpenDrawer;
  final VoidCallback? onOpenMembers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = isCompactLayout(context);
    final isDesktop = ref.watch(isDesktopPlatformProvider);
    final voice = isVoiceRoom(room);
    final title = room.getLocalizedDisplayname();
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            if (onOpenDrawer != null)
              IconButton(onPressed: onOpenDrawer, icon: const Icon(Icons.menu)),
            if (room.isDirectChat)
              const Icon(
                Icons.alternate_email,
                size: 20,
                color: MvColors.textDim,
              )
            else if (voice)
              const Icon(
                Icons.volume_up,
                size: 20,
                color: MvColors.accentBright,
              )
            else
              const Text(
                '#',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: MvColors.accentBright,
                ),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: MvText.header.copyWith(fontSize: 16),
                    ),
                  ),
                  if (room.encrypted) ...[
                    const SizedBox(width: 8),
                    const MvTag('E2EE', icon: Icons.lock_outline),
                  ],
                  if (!compact && room.topic.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Flexible(
                      flex: 2,
                      child: Text(
                        room.topic,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MvText.dim.copyWith(fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (voice)
              MvRoundButton(
                icon: Icons.graphic_eq,
                tooltip: context.l10n.chatCallView,
                onPressed: () =>
                    ref.read(navProvider.notifier).setMainView(MainView.voice),
              ),
            if (isDesktop) ...[
              if (voice) const SizedBox(width: 6),
              MembersToggle(onOpenMembers: compact ? onOpenMembers : null),
            ],
          ],
        ),
      ),
    );
  }
}
