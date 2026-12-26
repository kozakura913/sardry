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
import '../spaces/space_hierarchy_cache.dart';
import '../spaces/space_tree.dart';
import 'category_section.dart';

class SpaceList extends ConsumerWidget {
  const SpaceList({super.key, required this.spaceId, this.onNavigate});
  final String spaceId;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.appText;

    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final space = client.getRoomById(RoomId(spaceId));
    if (space == null) {
      return Center(
        child: Text(context.l10n.shellSpaceNotFound, style: text.dim),
      );
    }
    final hierarchyAsync = ref.watch(spaceHierarchyProvider(spaceId));
    final cachedHierarchy = ref.watch(
      spaceHierarchyCacheProvider.select((m) => m[spaceId]),
    );
    final effectiveHierarchy = hierarchyAsync.value ?? cachedHierarchy;
    // 初回取得中は参加済みルームだけを先に描画しない（未参加ルームとの
    // 取得タイミング差による並びのずれ・誤タップを防ぐ）。
    // ただしキャッシュがある場合や既知の子ルームがすべて参加済みの場合は
    // 待たずに描画する。初回失敗後の再試行中は AsyncError のまま isLoading に
    // なるため、フォールバック表示と RefreshIndicator を維持する。
    final initialLoading =
        hierarchyAsync.isLoading &&
        effectiveHierarchy == null &&
        !hierarchyAsync.hasError &&
        !hasAllKnownChildrenJoined(space, client);

    final Widget content;
    if (initialLoading) {
      content = const Center(child: CircularProgressIndicator());
    } else {
      // 表示中の再取得は直前のツリーを維持し、初回失敗時は参加済みルームのみで
      // フォールバックする（オフラインでも利用可能にする）。
      final hierarchy = effectiveHierarchy ?? const {};
      final tree = buildSpaceTree(
        space,
        client,
        l10n: context.l10n,
        hierarchy: hierarchy,
      );
      final canManage = space.canChangeStateEvent(EventTypes.SpaceChild);
      content = RefreshIndicator(
        // スペース切替時に RefreshIndicator の State が再利用され、
        // 前のスペースの refresh future を待ち続けないようにする。
        key: ValueKey(spaceId),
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
              if (cat.rooms.isNotEmpty || (cat.isDefault && canManage))
                CategorySection(
                  key: ValueKey((spaceId, cat.id)),
                  category: cat,
                  space: space,
                  canManage: canManage,
                  onNavigate: onNavigate,
                ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SpaceHeader(space: space),
        const Divider(),
        Expanded(child: content),
      ],
    );
  }
}

class SpaceHeader extends ConsumerWidget {
  const SpaceHeader({super.key, required this.space});
  final Room space;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    return PopupMenuButton<String>(
      tooltip: l10n.shellSpaceMenu,
      offset: const Offset(0, 52),
      onSelected: (v) async {
        switch (v) {
          case 'text':
            await showCreateRoomDialog(context, ref, parent: space);
          case 'voice':
            await showCreateRoomDialog(
              context,
              ref,
              parent: space,
              kind: RoomKind.voice,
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
            final cache = ref.read(spaceHierarchyCacheProvider.notifier);
            final cacheGeneration = cache.generation;
            await runUiAction(context, () async {
              await space.leave();
              cache.remove(space.id, generation: cacheGeneration);
              nav.selectSpace(null);
            }, errorMessage: l10n.shellLeaveSpaceFailed);
        }
      },
      itemBuilder: (_) => [
        if (space.canChangeStateEvent(EventTypes.SpaceChild)) ...[
          PopupMenuItem(value: 'text', child: Text(l10n.shellCreateTextRoom)),
          PopupMenuItem(value: 'voice', child: Text(l10n.shellCreateVoiceRoom)),
        ],
        PopupMenuItem(value: 'invite', child: Text(l10n.shellInviteLink)),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'leave',
          child: Text(
            l10n.shellLeaveSpace,
            style: TextStyle(color: colors.danger),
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
                  style: text.header.copyWith(fontSize: 15),
                ),
              ),
              Icon(Icons.expand_more, size: 18, color: colors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
