// スレッド（m.thread）の右パネル。
//
// SDK にはスレッド用のタイムラインがないので、
// 1) /relations/{root}/m.thread で過去の返信を取得し、
// 2) メインタイムラインに届いた新しい返信（TimelineData.threadReplies）と合わせて表示する。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../core/client_manager.dart';
import '../../core/logging.dart';
import 'composer.dart';
import 'message_grouping.dart';
import 'message_tile.dart';
import 'timeline_controller.dart';

/// スレッドの過去の返信（サーバーから取得したもの）。
final threadHistoryProvider = FutureProvider.autoDispose
    .family<List<Event>, ({String roomId, String rootId})>((ref, key) async {
      // timelineProvider を watch すると、タイムラインが更新されるたびに作り直されて
      // /relations を取り直してしまう。ルームはクライアントから直接引く
      // （新しい返信は ThreadPanel 側で TimelineData.threadReplies から合流させる）。
      final client = ref.watch(clientProvider);
      final room = client.getRoomById(RoomId(key.roomId));
      if (room == null) throw StateError('ルームが見つかりません: ${key.roomId}');
      final result = <Event>[];
      String? from;
      // 1 スレッドあたり最大 5 ページ（250 件）まで。
      for (var page = 0; page < 5; page++) {
        final res = await client.getRelatingEventsWithRelType(
          RoomId(room.id),
          EventId(key.rootId),
          RelationshipTypes.thread,
          from: from,
          limit: 50,
          dir: Direction.b,
        );
        for (final m in res.chunk) {
          var e = Event.fromMatrixEvent(m, room);
          if (e.type == EventTypes.Encrypted && client.encryption != null) {
            try {
              e = await client.encryption!.decryptRoomEvent(e);
            } catch (err) {
              log('chat').fine('スレッドのイベントを復号できません: $err');
            }
          }
          result.add(e);
        }
        from = res.nextBatch;
        if (from == null) break;
      }
      return result.reversed.toList();
    });

class ThreadPanel extends ConsumerWidget {
  const ThreadPanel({
    super.key,
    required this.roomId,
    required this.rootId,
    this.showHeader = true,
  });
  final String roomId;
  final String rootId;

  /// 自前の「スレッド」ヘッダーを表示するか（サイドペイン側で統合ヘッダーを出す場合は false）。
  final bool showHeader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final data = ref.watch(timelineProvider(roomId)).value;
    final history = ref.watch(
      threadHistoryProvider((roomId: roomId, rootId: rootId)),
    );
    if (data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final timeline = data.timeline;
    final live = data.threadReplies[rootId] ?? const <Event>[];

    // 過去分とライブ分を ID で重複排除して時系列に並べる。
    final byId = <String, Event>{
      for (final e in history.value ?? const <Event>[]) e.eventId: e,
      for (final e in live) e.eventId: e,
    };
    final replies =
        byId.values
            .where(
              (e) =>
                  e.type == EventTypes.Message ||
                  e.type == EventTypes.Sticker ||
                  e.type == EventTypes.Encrypted,
            )
            .toList()
          ..sort((a, b) => a.originServerTs.compareTo(b.originServerTs));
    final rows = groupMessages([for (final e in replies) toGroupable(e)]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Icon(Icons.forum_outlined, size: 18, color: colors.info),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.chatThreads, style: text.header)),
                IconButton(
                  tooltip: l10n.commonClose,
                  onPressed: () => ref.read(navProvider.notifier).closeThread(),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
          const Divider(),
        ],
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              TimelineEventBuilder(
                timeline: timeline,
                eventId: EventId(rootId),
                builder: (context, root) => root == null
                    ? const SizedBox(height: 40)
                    : MessageTile(
                        event: root,
                        timeline: timeline,
                        isGroupStart: true,
                        threadRootId: rootId,
                      ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Text(
                      l10n.chatThreadReplyCount(replies.length),
                      style: text.dim,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(child: Divider()),
                  ],
                ),
              ),
              if (history.isLoading)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              for (final row in rows)
                if (row case MessageRow<Event>(
                  :final item,
                  :final isGroupStart,
                ))
                  MessageTile(
                    event: item.value,
                    timeline: timeline,
                    isGroupStart: isGroupStart,
                    threadRootId: rootId,
                  ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Composer(
            key: ValueKey('composer:${data.room.id}:$rootId'),
            room: data.room,
            threadRootId: rootId,
            threadLastEventId: () =>
                replies.isEmpty ? null : replies.last.eventId,
            hint: l10n.chatThreadReplyHint,
          ),
        ),
      ],
    );
  }
}
