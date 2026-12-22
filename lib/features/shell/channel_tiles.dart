// サイドバーのテキストチャンネル・ボイスチャンネルの行。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/client_manager.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';
import '../voice/voice_models.dart';
import '../voice/voice_providers.dart';
import 'sidebar_tile.dart';
import 'voice_participant_row.dart';

/// 参加処理中のルーム ID（同一チャンネルの二重タップで重複リクエストしない）。
final Set<String> _joiningRoomIds = {};

/// 未参加なら参加してから開く。参加できなければスナックバーで知らせて false を返す。
Future<bool> _openOrJoin(
  BuildContext context,
  WidgetRef ref,
  ChannelEntry ch, {
  MainView view = MainView.chat,
}) async {
  if (!_joiningRoomIds.add(ch.roomId)) return false;
  var ok = false;
  try {
    final client = ref.read(clientProvider);
    final nav = ref.read(navProvider.notifier);
    final spaceId = ref.read(navProvider).spaceId;
    await runUiAction(context, () async {
      if (!ch.joined) {
        await joinChannel(client, ch);
        // 未参加の子スペースに参加した場合だけ階層を取り直す。
        if (spaceId != null && !ch.parentSpaceJoined && context.mounted) {
          ref.invalidate(spaceHierarchyProvider(spaceId));
        }
      }
      nav.openRoom(ch.roomId, view: view);
      ok = true;
    }, errorMessage: context.l10n.shellJoinChannelFailed);
  } finally {
    _joiningRoomIds.remove(ch.roomId);
  }
  return ok;
}

class TextChannelTile extends ConsumerWidget {
  const TextChannelTile({
    super.key,
    required this.entry,
    required this.selected,
    this.onNavigate,
  });
  final ChannelEntry entry;
  final bool selected;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = entry.unread > 0 || entry.highlight > 0;
    final style = selected
        ? MvText.channel.copyWith(
            color: MvColors.accentText,
            fontWeight: FontWeight.w700,
          )
        : unread
        ? MvText.channel.copyWith(
            color: MvColors.textStrong,
            fontWeight: FontWeight.w700,
          )
        : entry.joined
        ? MvText.channel
        : MvText.channel.copyWith(color: MvColors.textDim);
    return SidebarTile(
      selected: selected,
      onTap: () async {
        if (!await _openOrJoin(context, ref, entry)) return;
        onNavigate?.call();
      },
      leading: Text(
        '#',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: selected ? MvColors.accentBright : MvColors.textDim,
        ),
      ),
      unreadDot: unread && !selected,
      title: Text(entry.name, overflow: TextOverflow.ellipsis, style: style),
      trailing: [
        if (entry.highlight > 0) MvCountBadge(entry.highlight),
        if (selected && entry.encrypted)
          const Icon(
            Icons.lock_outline,
            size: 14,
            color: MvColors.accentBright,
          ),
        if (!entry.joined)
          Text(
            context.l10n.shellJoin,
            style: const TextStyle(fontSize: 10.5, color: MvColors.textDim),
          ),
      ],
    );
  }
}

/// ボイスチャンネルと、その下の参加者（自分が参加していなくても表示する）。
class VoiceChannelTile extends ConsumerWidget {
  const VoiceChannelTile({
    super.key,
    required this.entry,
    required this.selected,
    this.onNavigate,
  });
  final ChannelEntry entry;
  final bool selected;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final participants =
        ref.watch(roomVoiceParticipantsProvider(entry.roomId)).value ??
        const [];
    final call =
        ref.watch(voiceCallStateProvider).value ?? const VoiceCallState();
    final inThis = call.roomId == entry.roomId && call.isActive;
    final streamingKeys = inThis
        ? {for (final s in call.videoStreams) s.participantKey}
        : const <String>{};
    final active = participants.isNotEmpty;

    final header = SidebarTile(
      selected: selected && !active,
      onTap: () async {
        if (!await _openOrJoin(context, ref, entry, view: MainView.voice)) {
          return;
        }
        onNavigate?.call();
      },
      leading: Icon(
        Icons.volume_up_outlined,
        size: 17,
        color: inThis || selected ? MvColors.accentBright : MvColors.textDim,
      ),
      title: Text(
        entry.name,
        overflow: TextOverflow.ellipsis,
        style: inThis || selected
            ? MvText.channel.copyWith(
                color: MvColors.accentText,
                fontWeight: FontWeight.w700,
              )
            : entry.joined
            ? MvText.channel
            : MvText.channel.copyWith(color: MvColors.textDim),
      ),
      trailing: [
        if (!entry.joined && !inThis)
          Text(
            context.l10n.shellJoin,
            style: const TextStyle(fontSize: 10.5, color: MvColors.textDim),
          ),
        if (active)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: inThis ? MvColors.accentSurface : MvColors.input,
              borderRadius: MvRadius.brPill,
            ),
            child: Text(
              context.l10n.shellParticipantCount(participants.length),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: inThis ? MvColors.accentText : MvColors.textMuted,
              ),
            ),
          ),
      ],
    );

    final list = [
      for (final p in participants)
        VoiceParticipantRow(
          key: ValueKey(p.key),
          participant: p,
          roomId: entry.roomId,
          isStreaming: inThis ? streamingKeys.contains(p.key) : p.isStreaming,
          enableAudioMenu: inThis,
        ),
    ];

    if (!active) return header;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: inThis
            ? MvColors.accentSurface.withValues(alpha: 0.35)
            : selected
            ? MvColors.accentSurface.withValues(alpha: 0.2)
            : MvColors.cardRaised,
        borderRadius: MvRadius.brLg,
        border: Border.all(
          color: inThis
              ? MvColors.accent
              : selected
              ? MvColors.accent.withValues(alpha: 0.6)
              : MvColors.border,
          width: inThis
              ? 1.5
              : selected
              ? 1.2
              : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, ...list],
      ),
    );
  }
}
