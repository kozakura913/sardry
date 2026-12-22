// サイドバーのスペース一覧（ヘッダーとカテゴリ）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../core/client_manager.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';
import 'category_section.dart';

class SpaceList extends ConsumerWidget {
  const SpaceList({super.key, required this.spaceId, this.onNavigate});
  final String spaceId;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final space = client.getRoomById(RoomId(spaceId));
    if (space == null) {
      return Center(
        child: Text(context.l10n.shellSpaceNotFound, style: MvText.dim),
      );
    }
    final hierarchy =
        ref.watch(spaceHierarchyProvider(spaceId)).value ?? const {};
    final tree = buildSpaceTree(
      space,
      client,
      l10n: context.l10n,
      hierarchy: hierarchy,
    );
    final canManage = space.canChangeStateEvent(EventTypes.SpaceChild);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SpaceHeader(space: space),
        const Divider(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(spaceHierarchyProvider(spaceId));
              try {
                await ref.read(spaceHierarchyProvider(spaceId).future);
              } catch (_) {
                // 一時的な通信エラー時は直前の表示を維持してリフレッシュを終了する。
              }
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              children: [
                for (final cat in tree)
                  if (cat.channels.isNotEmpty || (cat.isDefault && canManage))
                    CategorySection(
                      key: ValueKey((spaceId, cat.id)),
                      category: cat,
                      space: space,
                      canManage: canManage,
                      onNavigate: onNavigate,
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SpaceHeader extends ConsumerWidget {
  const SpaceHeader({super.key, required this.space});
  final Room space;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return PopupMenuButton<String>(
      tooltip: l10n.shellSpaceMenu,
      offset: const Offset(0, 52),
      onSelected: (v) async {
        switch (v) {
          case 'text':
            await showCreateChannelDialog(context, ref, parent: space);
          case 'voice':
            await showCreateChannelDialog(
              context,
              ref,
              parent: space,
              kind: ChannelKind.voice,
            );
          case 'invite':
            final link = await space.matrixToInviteLink();
            if (context.mounted) {
              await showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(l10n.shellInviteLink),
                  content: SelectableText(link.toString()),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(l10n.shellClose),
                    ),
                  ],
                ),
              );
            }
          case 'leave':
            // 退出するとこのヘッダーは破棄されるので、ref は await の前に読んでおく。
            final nav = ref.read(navProvider.notifier);
            await runUiAction(context, () async {
              await space.leave();
              nav.selectSpace(null);
            }, errorMessage: l10n.shellLeaveSpaceFailed);
        }
      },
      itemBuilder: (_) => [
        if (space.canChangeStateEvent(EventTypes.SpaceChild)) ...[
          PopupMenuItem(
            value: 'text',
            child: Text(l10n.shellCreateTextChannel),
          ),
          PopupMenuItem(
            value: 'voice',
            child: Text(l10n.shellCreateVoiceChannel),
          ),
        ],
        PopupMenuItem(value: 'invite', child: Text(l10n.shellInviteLink)),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'leave',
          child: Text(
            l10n.shellLeaveSpace,
            style: const TextStyle(color: MvColors.danger),
          ),
        ),
      ],
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  space.getLocalizedDisplayname(),
                  overflow: TextOverflow.ellipsis,
                  style: MvText.header.copyWith(fontSize: 15),
                ),
              ),
              const Icon(
                Icons.expand_more,
                size: 18,
                color: MvColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
