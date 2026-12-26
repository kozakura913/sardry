// メッセージ 1 件の表示（Discord 風 + Misskey 風のリアクションピル）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_avatar.dart';
import '../../app/widgets/mv_card.dart';
import 'emoji_packs.dart';
import 'emoji_packs_provider.dart';
import 'mention_view.dart';
import 'message_actions.dart';
import 'message_body.dart';
import 'message_grouping.dart';
import 'reactions.dart';
import 'reply_preview.dart';
import 'room_link_view.dart';
import 'send_error.dart';

export 'message_body.dart';
export 'system_event_tile.dart';
export 'timeline_event_builder.dart';

/// 権限レベルのタグ。
String? powerTagOf(Room room, String userId) {
  final level = room.getPowerLevelByUserId(UserId(userId)).level;
  if (level >= 100) return 'Admin';
  if (level >= 50) return 'Mod';
  return null;
}

class MessageTile extends ConsumerStatefulWidget {
  const MessageTile({
    super.key,
    required this.event,
    required this.timeline,
    required this.isGroupStart,
    this.threadReplies = const [],
    this.threadRootId,
    this.onOpenThread,
  });

  final Event event;
  final Timeline timeline;
  final bool isGroupStart;

  /// メインタイムラインで見えているスレッドの返信（スレッドの概要に使う）。
  final List<Event> threadReplies;

  /// スレッドパネル内のメッセージなら root の ID。
  final String? threadRootId;
  final VoidCallback? onOpenThread;

  @override
  ConsumerState<MessageTile> createState() => _MessageTileState();
}

class _MessageTileState extends ConsumerState<MessageTile> {
  bool _hover = false;
  String? _senderEmotesText;
  SenderEmoteSet? _senderEmotes;
  String? _mentionsFormattedText;
  bool? _mentionsRoom;
  List<String>? _mentionsUserIds;
  EventMentionSet? _mentions;
  String? _roomLinksFormattedText;
  EventRoomLinkSet? _roomLinks;

  Event get event => widget.event;

  SenderEmoteSet _senderEmotesOf(String? formattedText) {
    final cached = _senderEmotes;
    if (cached != null && _senderEmotesText == formattedText) return cached;
    _senderEmotesText = formattedText;
    return _senderEmotes = parseSenderEmotes(formattedText);
  }

  EventMentionSet _mentionsOf(Event display) {
    final formattedText = display.formattedText;
    final rawMentions = display.mentions;
    final cached = _mentions;
    if (cached != null &&
        _mentionsFormattedText == formattedText &&
        _mentionsRoom == rawMentions.room &&
        _sameStringList(_mentionsUserIds, rawMentions.userIds)) {
      return cached;
    }
    _mentionsFormattedText = formattedText;
    _mentionsRoom = rawMentions.room;
    _mentionsUserIds = List<String>.of(rawMentions.userIds);
    return _mentions = parseEventMentions(
      formattedBody: formattedText,
      mentionedUserIds: rawMentions.userIds,
      roomMention: rawMentions.room,
    );
  }

  EventRoomLinkSet _roomLinksOf(Event display) {
    final formattedText = display.formattedText;
    final cached = _roomLinks;
    if (cached != null && _roomLinksFormattedText == formattedText) {
      return cached;
    }
    _roomLinksFormattedText = formattedText;
    return _roomLinks = parseEventRoomLinks(formattedBody: formattedText);
  }

  static bool _sameStringList(List<String>? a, List<String> b) {
    if (a == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final display = event.getDisplayEvent(widget.timeline);
    final actions = MessageActionsHandler(
      ref,
      event,
      widget.timeline,
      threadRootId: widget.threadRootId,
    );
    final compact = isCompactLayout(context);
    final sender = event.senderFromMemoryOrFallback;
    final name = sender.calcDisplayname();
    final reactions = collectReactions(
      event,
      widget.timeline,
      event.room.client.userID,
    );
    final edited = event.hasAggregatedEvents(
      widget.timeline,
      RelationshipTypes.edit,
    );
    final emojiCatalog = ref.watch(emojiCatalogProvider(event.room.id));
    // 送信者が formatted_body の img[data-mx-emoticon] で指定した画像を優先する。
    final senderEmotes = _senderEmotesOf(display.formattedText);
    final myUserId = event.room.client.userID;
    final mentions = _mentionsOf(display);
    final roomLinks = _roomLinksOf(display);
    final mentionHighlighted =
        !event.redacted &&
        isHighlightedForUser(display, myUserId, mentions: mentions);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.isGroupStart)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(name, style: text.user.copyWith(fontSize: 14)),
                if (!compact) Text(event.senderId, style: text.handle),
                if (powerTagOf(event.room, event.senderId) case final tag?)
                  MvTag(tag),
                Text(
                  formatRelativeTime(event.originServerTs, l10n) +
                      (edited ? ' ${l10n.chatEditedSuffix}' : ''),
                  style: text.time,
                ),
              ],
            ),
          ),
        if (event.inReplyToEventId() case final replyId?)
          ReplyPreview(
            room: event.room,
            timeline: widget.timeline,
            eventId: replyId,
          ),
        MessageBody(
          event: event,
          display: display,
          catalog: emojiCatalog,
          senderEmotes: senderEmotes,
          mentions: mentions,
          roomLinks: roomLinks,
        ),
        if (!widget.isGroupStart && edited)
          Text(l10n.chatEditedMarker, style: text.time),
        if (reactions.isNotEmpty) ...[
          const SizedBox(height: 6),
          ReactionChips(
            event: event,
            timeline: widget.timeline,
            groups: reactions,
            catalog: emojiCatalog,
            onPickMore: () => unawaited(actions.react(context)),
          ),
        ],
        if (widget.threadRootId == null) _threadSummary(),
        if (event.status.isError) SendError(event: event),
      ],
    );

    final row = Padding(
      padding: EdgeInsets.fromLTRB(16, widget.isGroupStart ? 10 : 1, 16, 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 40,
            child: widget.isGroupStart
                ? MvAvatar(
                    name: name,
                    seed: event.senderId,
                    mxc: sender.avatarUrl,
                    size: 40,
                  )
                : _hover
                ? Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _hm(event.originServerTs),
                      style: text.time.copyWith(fontSize: 9.5),
                      textAlign: TextAlign.center,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(child: content),
        ],
      ),
    );

    final highlighted = _hover && !compact;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onLongPress: compact
            ? () => unawaited(showMessageActionSheet(context, actions))
            : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 6),
              child: ClipRRect(
                borderRadius: MvRadius.brLg,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 80),
                  decoration: BoxDecoration(
                    color: mentionHighlighted
                        ? colors.accentSurface.withValues(
                            alpha: highlighted ? 0.72 : 0.45,
                          )
                        : highlighted
                        ? colors.cardRaised
                        : colors.cardRaised.withValues(alpha: 0),
                  ),
                  foregroundDecoration: mentionHighlighted
                      ? BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: colors.accentBright,
                              width: 3.5,
                            ),
                          ),
                        )
                      : null,
                  child: Opacity(
                    opacity: event.status.isSending ? 0.55 : 1,
                    child: row,
                  ),
                ),
              ),
            ),
            if (highlighted && !event.redacted && event.status.isSent)
              Positioned(
                right: 20,
                top: widget.isGroupStart ? -8 : -14,
                child: HoverToolbar(actions: actions),
              ),
          ],
        ),
      ),
    );
  }

  Widget _threadSummary() {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    final replies = widget.threadReplies;
    final serverCount = event.unsigned
        ?.tryGetMap<String, Object?>('m.relations')
        ?.tryGetMap<String, Object?>(RelationshipTypes.thread)
        ?.tryGet<int>('count');
    final count = [
      replies.length,
      serverCount ?? 0,
    ].reduce((a, b) => a > b ? a : b);
    if (count == 0) return const SizedBox.shrink();
    final last = replies.isNotEmpty ? replies.last.originServerTs : null;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: colors.cardRaised,
        shape: RoundedRectangleBorder(
          borderRadius: MvRadius.brLg,
          side: BorderSide(color: colors.accent.withValues(alpha: 0.35)),
        ),
        child: InkWell(
          borderRadius: MvRadius.brLg,
          onTap: widget.onOpenThread,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.forum_outlined, size: 16, color: colors.info),
                const SizedBox(width: 8),
                Text(
                  l10n.chatThreadReplyCount(count),
                  style: TextStyle(
                    color: colors.info,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                if (last != null) ...[
                  const SizedBox(width: 12),
                  Text(
                    l10n.chatThreadLastUpdated(formatRelativeTime(last, l10n)),
                    style: text.time,
                  ),
                ],
                const SizedBox(width: 24),
                Icon(Icons.chevron_right, size: 16, color: colors.textDim),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _hm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}
