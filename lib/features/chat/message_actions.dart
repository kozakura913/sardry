// メッセージのアクション（返信・編集・削除・リアクション・スレッド作成）。
// デスクトップはホバー時のツールバー、モバイルは長押しのボトムシート。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import 'composer_state.dart';
import 'reactions.dart';

class MessageActionsHandler {
  MessageActionsHandler(
    this.ref,
    this.event,
    this.timeline, {
    this.threadRootId,
  });

  final WidgetRef ref;
  final Event event;
  final Timeline timeline;

  /// スレッドパネル内のメッセージなら root の ID。
  final String? threadRootId;

  Room get room => event.room;
  bool get isMine => event.senderId == room.client.userID;
  bool get canReply => room.canSendDefaultMessages;
  bool get canEdit =>
      isMine &&
          event.type == EventTypes.Message &&
          event.messageType == MessageTypes.Text ||
      isMine && event.messageType == MessageTypes.Emote ||
      isMine && event.messageType == MessageTypes.Notice;
  bool get canDelete => event.canRedact && !event.redacted;
  bool get canThread => threadRootId == null && canReply;
  bool get canReact => room.canSendEvent(EventTypes.Reaction);

  String get _key => composerKey(room.id, threadRootId);

  void reply() => ref.read(composerTargetProvider(_key).notifier).reply(event);
  void edit() => ref.read(composerTargetProvider(_key).notifier).edit(event);
  void openThread() => ref.read(navProvider.notifier).openThread(event.eventId);

  Future<void> react(BuildContext context) => runUiAction(context, () async {
    final emoji = await pickEmoji(context);
    if (emoji != null) await toggleReaction(event, timeline, emoji);
  }, errorMessage: context.l10n.chatReactionFailed);

  Future<void> quickReact(BuildContext context, String emoji) => runUiAction(
    context,
    () => toggleReaction(event, timeline, emoji),
    errorMessage: context.l10n.chatReactionFailed,
  );

  Future<void> copyText() => Clipboard.setData(
    ClipboardData(text: event.getDisplayEvent(timeline).body),
  );

  Future<void> delete(BuildContext context) => runUiAction(
    context,
    () => _confirmAndDelete(context),
    errorMessage: context.l10n.chatDeleteMessageFailed,
  );

  Future<void> _confirmAndDelete(BuildContext context) async {
    final l10n = context.l10n;
    final colors = context.appColors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.chatDeleteConfirmTitle),
        content: Text(l10n.chatDeleteConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.danger,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.chatDelete),
          ),
        ],
      ),
    );
    if (ok == true) await event.redactEvent();
  }
}

/// ホバー時に右上に出るツールバー（デザイン案の Bob のメッセージ）。
class HoverToolbar extends StatelessWidget {
  const HoverToolbar({super.key, required this.actions});
  final MessageActionsHandler actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    Widget btn(IconData icon, String tip, VoidCallback onTap, {Color? color}) =>
        Tooltip(
          message: tip,
          child: InkWell(
            borderRadius: MvRadius.brSm,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(icon, size: 16, color: color ?? colors.textSoft),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: colors.cardRaised,
        borderRadius: MvRadius.brPill,
        border: Border.all(color: colors.borderStrong),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (actions.canReact)
            btn(
              Icons.add_reaction_outlined,
              context.l10n.chatReaction,
              () => unawaited(actions.react(context)),
            ),
          if (actions.canReply)
            btn(Icons.reply, context.l10n.chatReply, actions.reply),
          if (actions.canThread)
            btn(
              Icons.forum_outlined,
              context.l10n.chatCreateThread,
              actions.openThread,
            ),
          if (actions.canEdit)
            btn(Icons.edit_outlined, context.l10n.chatEdit, actions.edit),
          if (actions.canDelete)
            btn(
              Icons.delete_outline,
              context.l10n.chatDelete,
              () => unawaited(actions.delete(context)),
              color: colors.danger,
            ),
        ],
      ),
    );
  }
}

/// モバイルの長押しメニュー。
Future<void> showMessageActionSheet(
  BuildContext context,
  MessageActionsHandler a,
) {
  final colors = context.appColors;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: colors.card,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: MvRadius.card),
    ),
    builder: (sheetContext) {
      final l10n = sheetContext.l10n;
      void run(FutureOr<void> Function() f) {
        Navigator.pop(sheetContext);
        unawaited(Future.sync(f));
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (a.canReact)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final e in quickReactions)
                      InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          unawaited(a.quickReact(context, e));
                        },
                        child: CircleAvatar(
                          radius: 22,
                          backgroundColor: colors.input,
                          child: Text(e, style: const TextStyle(fontSize: 20)),
                        ),
                      ),
                  ],
                ),
              ),
            if (a.canReact)
              ListTile(
                leading: const Icon(Icons.add_reaction_outlined),
                title: Text(l10n.chatChooseReaction),
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(a.react(context));
                },
              ),
            if (a.canReply)
              ListTile(
                leading: const Icon(Icons.reply),
                title: Text(l10n.chatReply),
                onTap: () => run(a.reply),
              ),
            if (a.canThread)
              ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: Text(l10n.chatCreateThread),
                onTap: () => run(a.openThread),
              ),
            if (a.canEdit)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(l10n.chatEdit),
                onTap: () => run(a.edit),
              ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(l10n.chatCopyText),
              onTap: () => run(a.copyText),
            ),
            if (a.canDelete)
              ListTile(
                leading: Icon(Icons.delete_outline, color: colors.danger),
                title: Text(
                  l10n.chatDelete,
                  style: TextStyle(color: colors.danger),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(a.delete(context));
                },
              ),
          ],
        ),
      );
    },
  );
}
