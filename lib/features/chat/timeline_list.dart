// メッセージタイムラインのリスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import 'date_separator.dart';
import 'message_grouping.dart';
import 'message_tile.dart';
import 'room_start.dart';
import 'timeline_controller.dart';

class TimelineList extends ConsumerStatefulWidget {
  const TimelineList({super.key, required this.roomId});
  final String roomId;

  @override
  ConsumerState<TimelineList> createState() => TimelineListState();
}

class TimelineListState extends ConsumerState<TimelineList> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  TimelineNotifier get _notifier =>
      ref.read(timelineProvider(widget.roomId).notifier);

  void _onScroll() {
    if (!_scroll.hasClients) return;
    // reverse: true なので maxScrollExtent が一番古い側。
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
      unawaited(_notifier.loadMore());
    }
    if (_scroll.position.pixels < 40) unawaited(_notifier.markRead());
  }

  @override
  Widget build(BuildContext context) {
    final text = context.appText;

    final async = ref.watch(timelineProvider(widget.roomId));
    return switch (async) {
      AsyncData(:final value) => _buildList(value),
      AsyncError(:final error) => Center(
        child: Text(
          context.l10n.chatTimelineLoadFailed('$error'),
          style: text.dim,
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _buildList(TimelineData data) {
    final rows = data.rows.reversed.toList();
    final threads = data.threadReplies;
    final callPresence = data.callPresence;
    // 開いたら既読にする。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (!_scroll.hasClients || _scroll.position.pixels < 40)) {
        unawaited(_notifier.markRead());
      }
    });
    final canLoadMore = data.timeline.canRequestHistory;
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      itemCount: rows.length + 1,
      itemBuilder: (context, i) {
        if (i == rows.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: data.loadingHistory
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : canLoadMore
                  ? TextButton(
                      onPressed: _notifier.loadMore,
                      child: Text(context.l10n.chatLoadOlderMessages),
                    )
                  : RoomStart(room: data.room),
            ),
          );
        }
        final row = rows[i];
        return switch (row) {
          DateSeparatorRow(:final date) => DateSeparator(date: date),
          MessageRow(:final item, :final isGroupStart) =>
            item.isMessage
                ? MessageTile(
                    key: ValueKey(item.value.eventId),
                    event: item.value,
                    timeline: data.timeline,
                    isGroupStart: isGroupStart,
                    threadReplies: threads[item.value.eventId] ?? const [],
                    onOpenThread: () => ref
                        .read(navProvider.notifier)
                        .openThread(item.value.eventId),
                  )
                : SystemEventTile(
                    key: ValueKey(item.value.eventId),
                    event: item.value,
                    callPresence: callPresence[item.value.eventId],
                  ),
        };
      },
    );
  }
}
