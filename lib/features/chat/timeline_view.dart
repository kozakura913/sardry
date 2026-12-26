// チャット画面（ヘッダー・タイムライン・コンポーザ）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/client_manager.dart';
import 'chat_header.dart';
import 'composer.dart';
import 'invite_view.dart';
import 'side_pane_chat_header.dart';
import 'timeline_list.dart';

export 'chat_header.dart';

class ChatView extends ConsumerWidget {
  const ChatView({
    super.key,
    required this.roomId,
    this.onOpenDrawer,
    this.onOpenMembers,
    this.sidePane = false,
    this.onCloseSidePane,
    this.onExpandFromSidePane,
  });

  final String roomId;

  /// モバイルでヘッダーのメニューボタンを押したとき。
  final VoidCallback? onOpenDrawer;

  /// コンパクトレイアウトでメンバーボタンを押したとき。
  final VoidCallback? onOpenMembers;

  /// ボイス通話横のチャットサイドペインとして表示するか。
  final bool sidePane;
  final VoidCallback? onCloseSidePane;
  final VoidCallback? onExpandFromSidePane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.appText;

    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final room = client.getRoomById(RoomId(roomId));
    if (room == null) {
      return Center(
        child: Text(context.l10n.chatRoomNotFound, style: text.dim),
      );
    }
    if (room.membership == Membership.invite) {
      return InviteView(room: room);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sidePane)
          SidePaneChatHeader(
            room: room,
            onExpand: onExpandFromSidePane,
            onClose: onCloseSidePane,
          )
        else
          ChatHeader(
            room: room,
            onOpenDrawer: onOpenDrawer,
            onOpenMembers: onOpenMembers,
          ),
        const Divider(),
        Expanded(child: TimelineList(roomId: roomId)),
        Padding(
          padding: sidePane
              ? const EdgeInsets.fromLTRB(10, 6, 10, 10)
              : const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: Composer(key: ValueKey('composer:$roomId'), room: room),
        ),
      ],
    );
  }
}
