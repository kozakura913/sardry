// 最左ペイン（スペースレール）。
//
// 上: ホーム（DM）、スペース一覧、スペースの追加
// 下: 設定ボタンと自分のアイコン（ステータス・アカウントメニュー）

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
import '../settings/settings_page.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';

class SpaceRail extends ConsumerWidget {
  const SpaceRail({super.key, this.onNavigate});

  /// モバイルで項目を選んだあとにドロワーを閉じないためのフック（任意）。
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final nav = ref.watch(navProvider);
    final l10n = context.l10n;
    final spaces = topLevelSpaces(client);
    final home = unreadOfDirectChats(client);

    void select(String? id) {
      ref.read(navProvider.notifier).selectSpace(id);
      onNavigate?.call();
    }

    return MvCard(
      shadow: false,
      child: SizedBox(
        width: MvSize.spaceRail,
        child: Column(
          children: [
            const SizedBox(height: 10),
            _RailItem(
              selected: nav.spaceId == null,
              unread: home,
              tooltip: l10n.shellHomeTooltip,
              onTap: () => select(null),
              child: const Text(
                'DM',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Divider(),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (final s in spaces)
                    _RailItem(
                      key: ValueKey(s.id),
                      selected: nav.spaceId == s.id,
                      unread: unreadOfSpace(s, client),
                      tooltip: s.getLocalizedDisplayname(),
                      onTap: () => select(s.id),
                      avatar: s.avatar,
                      name: s.getLocalizedDisplayname(),
                      seed: s.id,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Center(
                      child: Tooltip(
                        message: l10n.shellAddSpace,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () =>
                              unawaited(showAddSpaceDialog(context, ref)),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colors.accent,
                                width: 1.4,
                              ),
                            ),
                            child: Icon(Icons.add, color: colors.accentBright),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            MvRoundButton(
              icon: Icons.settings_outlined,
              tooltip: l10n.shellSettings,
              size: 40,
              onPressed: () => unawaited(openSettings(context)),
            ),
            const SizedBox(height: 12),
            const _SelfAvatar(),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }
}

class _RailItem extends StatefulWidget {
  const _RailItem({
    super.key,
    required this.selected,
    required this.unread,
    required this.tooltip,
    required this.onTap,
    this.child,
    this.avatar,
    this.name,
    this.seed,
  });

  final bool selected;
  final UnreadInfo unread;
  final String tooltip;
  final VoidCallback onTap;
  final Widget? child;
  final Uri? avatar;
  final String? name;
  final String? seed;

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final selected = widget.selected;
    const size = 46.0;
    final Widget face = widget.name != null
        ? MvAvatar(
            name: widget.name!,
            seed: widget.seed!,
            mxc: widget.avatar,
            size: size,
            square: true,
          )
        : Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: selected ? null : colors.input,
              gradient: selected ? colors.accentGradient : null,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: DefaultTextStyle.merge(
              style: TextStyle(color: selected ? colors.onAccent : colors.text),
              child: widget.child!,
            ),
          );

    final decorated = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected && widget.name != null
              ? colors.accentBright
              : colors.accentBright.withValues(alpha: 0),
          width: 2,
        ),
      ),
      child: face,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Tooltip(
        message: widget.tooltip,
        preferBelow: false,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onTap,
            child: SizedBox(
              width: MvSize.spaceRail,
              height: 54,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  // 左端のインジケーター（選択中は長いバー、未読は点）。
                  Positioned(
                    left: 0,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: 4,
                      height: selected
                          ? 36
                          : (_hover ? 18 : (widget.unread.unread ? 8 : 0)),
                      decoration: BoxDecoration(
                        color: colors.accentBright,
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  decorated,
                  if (widget.unread.mentions > 0)
                    Positioned(
                      right: 8,
                      bottom: 2,
                      child: MvCountBadge(widget.unread.mentions),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelfAvatar extends ConsumerWidget {
  const _SelfAvatar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final client = ref.watch(clientProvider);
    return FutureBuilder<Profile>(
      future: client.fetchOwnProfile(),
      builder: (context, snap) {
        final name = snap.data?.displayName ?? client.userID?.localpart ?? '?';
        return PopupMenuButton<String>(
          tooltip: client.userID ?? '',
          offset: const Offset(60, -100),
          onSelected: (v) async {
            switch (v) {
              case 'settings':
                await openSettings(context);
              case 'logout':
                await confirmLogout(context, client);
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              enabled: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: text.user),
                  Text(client.userID ?? '', style: text.handle),
                ],
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: 'settings',
              child: Text(context.l10n.shellSettings),
            ),
            PopupMenuItem(
              value: 'logout',
              child: Text(
                context.l10n.shellLogout,
                style: TextStyle(color: colors.danger),
              ),
            ),
          ],
          child: MvAvatar(
            name: name,
            seed: client.userID ?? '',
            mxc: snap.data?.avatarUrl,
            size: 40,
            presence: PresenceDot.online,
          ),
        );
      },
    );
  }
}
