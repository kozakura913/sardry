// 招待されているルームの参加・辞退画面。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mv_card.dart';

class InviteView extends ConsumerWidget {
  const InviteView({super.key, required this.room});
  final Room room;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.appText;

    final l10n = context.l10n;
    return Center(
      child: MvCard(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              room.getLocalizedDisplayname(),
              style: text.header.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(l10n.chatInviteBody, style: text.dim),
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: () => unawaited(
                    runUiAction(context, () async {
                      // 辞退するとこの画面は破棄されるので、ref は await の前に読んでおく。
                      final nav = ref.read(navProvider.notifier);
                      await room.leave();
                      nav.clearRoom();
                    }, errorMessage: l10n.chatDeclineInviteFailed),
                  ),
                  child: Text(l10n.chatDeclineInvite),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () => unawaited(
                    runUiAction(
                      context,
                      () => room.join(),
                      errorMessage: l10n.chatJoinRoomFailed,
                    ),
                  ),
                  child: Text(l10n.chatJoin),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
