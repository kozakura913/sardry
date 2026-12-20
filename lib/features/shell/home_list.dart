// サイドバーのホーム一覧（DM とスペース外のルーム）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_avatar.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/client_manager.dart';
import '../chat/unread_badges.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';
import 'sidebar_tile.dart';

class HomeList extends ConsumerWidget {
  const HomeList({super.key, this.onNavigate});
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final nav = ref.watch(navProvider);
    final l10n = context.l10n;
    final invites = client.rooms
        .where((r) => r.membership == Membership.invite)
        .toList();
    final dms = client.rooms
        .where((r) => r.membership == Membership.join && r.isDirectChat)
        .toList();
    final others = orphanRooms(client);

    void open(Room r) {
      ref
          .read(navProvider.notifier)
          .openRoom(
            r.id,
            view: isVoiceRoom(r) ? MainView.voice : MainView.chat,
          );
      onNavigate?.call();
    }

    Widget roomTile(Room r, {bool dm = false}) {
      final u = unreadOf(r);
      final selected = nav.roomId == r.id;
      final name = r.getLocalizedDisplayname();
      return SidebarTile(
        selected: selected,
        onTap: () => open(r),
        unreadDot: u.unread && !selected,
        leading: dm
            ? MvAvatar(
                name: name,
                seed: r.directChatMatrixID ?? r.id,
                mxc: r.avatar,
                size: 22,
              )
            : isVoiceRoom(r)
            ? const Icon(
                Icons.volume_up_outlined,
                size: 17,
                color: MvColors.textDim,
              )
            : const Text(
                '#',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: MvColors.textDim,
                ),
              ),
        title: Text(
          name,
          overflow: TextOverflow.ellipsis,
          style: selected
              ? MvText.channel.copyWith(
                  color: MvColors.accentText,
                  fontWeight: FontWeight.w700,
                )
              : u.unread
              ? MvText.channel.copyWith(
                  color: MvColors.textStrong,
                  fontWeight: FontWeight.w700,
                )
              : MvText.channel,
        ),
        trailing: [if (u.mentions > 0) MvCountBadge(u.mentions)],
      );
    }

    Widget section(String title, {VoidCallback? onAdd}) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
      child: Row(
        children: [
          Expanded(child: Text(title, style: MvText.category)),
          if (onAdd != null)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: onAdd,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.add, size: 16, color: MvColors.textDim),
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(l10n.shellHome, style: MvText.header),
            ),
          ),
        ),
        const Divider(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            children: [
              if (invites.isNotEmpty) ...[
                section(l10n.shellInviteSection(invites.length)),
                for (final r in invites) roomTile(r, dm: r.isDirectChat),
              ],
              section(
                l10n.shellDirectMessages,
                onAdd: () => unawaited(showStartDirectChatDialog(context, ref)),
              ),
              if (dms.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(l10n.shellNoDms, style: MvText.dim),
                ),
              for (final r in dms) roomTile(r, dm: true),
              if (others.isNotEmpty) ...[
                section(l10n.shellOtherRooms),
                for (final r in others) roomTile(r),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
