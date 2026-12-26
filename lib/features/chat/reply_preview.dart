// 返信先の 1 行プレビュー。

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/theme.dart';
import 'message_body.dart';
import 'timeline_event_builder.dart';

/// 返信先の 1 行プレビュー（「↩ Alice: ...」）。
class ReplyPreview extends StatelessWidget {
  const ReplyPreview({
    super.key,
    required this.room,
    required this.timeline,
    required this.eventId,
  });
  final Room room;
  final Timeline timeline;
  final EventId eventId;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return TimelineEventBuilder(
      timeline: timeline,
      eventId: eventId,
      builder: (context, e) {
        final text = e == null
            ? '…'
            : '${e.senderFromMemoryOrFallback.calcDisplayname()}: ${messageBodyOf(e.getDisplayEvent(timeline)).replaceAll('\n', ' ')}';
        return Container(
          margin: const EdgeInsets.only(bottom: 4, top: 2),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          constraints: const BoxConstraints(maxWidth: 520),
          decoration: BoxDecoration(
            color: colors.cardRaised,
            borderRadius: const BorderRadius.horizontal(right: MvRadius.sm),
            border: Border(
              left: BorderSide(color: colors.accentBright, width: 3),
            ),
          ),
          child: Text(
            '↩ $text',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: colors.textMuted),
          ),
        );
      },
    );
  }
}
