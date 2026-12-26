// ボイスルームの画面（参加者のアバターグリッド・ビデオ配信視聴・通話コントロール）。
// 映像は受信視聴に加え、Android / iOS では自分のカメラを、Linux / Windows では
// 画面共有を LiveKit へ配信できる。

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../../app/l10n.dart';
import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../core/client_manager.dart';
import '../audio_settings.dart';
import '../broadcast_settings.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import 'empty_call.dart';
import 'participant_grid.dart';
import 'stream_selector_layout.dart';
import 'voice_chat_button.dart';
import 'voice_room_controls.dart';
import 'watched_streams_layout.dart';

class VoiceRoomView extends ConsumerWidget {
  const VoiceRoomView({
    super.key,
    required this.roomId,
    this.onOpenDrawer,
    this.onOpenMembers,
  });
  final String roomId;
  final VoidCallback? onOpenDrawer;
  final VoidCallback? onOpenMembers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final room = client.getRoomById(RoomId(roomId));
    if (room == null) return const SizedBox.shrink();
    final call =
        ref.watch(voiceCallStateProvider).value ?? const VoiceCallState();
    final participants =
        ref.watch(roomVoiceParticipantsProvider(roomId)).value ?? const [];
    final joined = call.roomId == roomId && call.isActive;
    final compact = isCompactLayout(context);
    final audioSettings =
        ref.watch(audioSettingsProvider).value ?? const AudioSettings();
    final broadcastSettings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    final ptt = audioSettings.inputMode == VoiceInputMode.pushToTalk;
    final l10n = context.l10n;

    final streams = joined ? call.videoStreams : const <VoiceVideoStream>[];
    final watchedIds = joined ? call.watchedStreamIds : const <String>{};
    final minimizedIds = joined ? call.minimizedStreamIds : const <String>{};
    final watchedStreams = [
      for (final s in streams)
        if (watchedIds.contains(s.streamId) &&
            !minimizedIds.contains(s.streamId))
          s,
    ];
    final minimizedStreams = [
      for (final s in streams)
        if (watchedIds.contains(s.streamId) &&
            minimizedIds.contains(s.streamId))
          s,
    ];
    final otherStreams = [
      for (final s in streams)
        if (!watchedIds.contains(s.streamId)) s,
    ];

    final unjoinedStreamingCount = participants
        .where((p) => p.isStreaming)
        .length;
    final statusLine = joined
        ? [
            switch (call.status) {
              VoiceConnectionStatus.connected => l10n.voiceStatusConnected,
              VoiceConnectionStatus.reconnecting =>
                l10n.voiceStatusReconnecting,
              _ => l10n.voiceStatusConnecting,
            },
            if (call.e2ee) 'E2EE',
            l10n.voiceParticipantCount(participants.length),
            if (streams.isNotEmpty) l10n.voiceStreamCount(streams.length),
          ].join(' ・ ')
        : participants.isEmpty
        ? l10n.voiceNoParticipants
        : [
            l10n.voiceParticipantsActive(participants.length),
            if (unjoinedStreamingCount > 0)
              l10n.voiceStreamCount(unjoinedStreamingCount),
          ].join(' ・ ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 60,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                if (onOpenDrawer != null)
                  IconButton(
                    onPressed: onOpenDrawer,
                    icon: const Icon(Icons.menu),
                  ),
                Icon(Icons.volume_up, color: colors.accentBright),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.getLocalizedDisplayname(),
                        overflow: TextOverflow.ellipsis,
                        style: text.header.copyWith(fontSize: 16),
                      ),
                      Text(
                        statusLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.dim.copyWith(
                          color: joined ? colors.accentText : colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                VoiceChatButton(room: room, compact: compact),
                if (onOpenMembers != null) ...[
                  const SizedBox(width: 6),
                  MvRoundButton(
                    icon: Icons.group_outlined,
                    tooltip: l10n.voiceMembers,
                    onPressed: onOpenMembers,
                  ),
                ],
              ],
            ),
          ),
        ),
        const Divider(),
        if (call.error != null && call.roomId == roomId)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.dangerSurface,
              borderRadius: MvRadius.brLg,
            ),
            child: Text(call.error!, style: const TextStyle(fontSize: 12.5)),
          ),
        Expanded(
          child: participants.isEmpty && !joined
              ? const EmptyCall()
              : streams.isEmpty
              ? ParticipantGrid(
                  participants: participants,
                  compact: compact,
                  enableAudioMenu: joined,
                )
              : watchedStreams.isEmpty && minimizedStreams.isEmpty
              ? StreamSelectorLayout(
                  roomId: roomId,
                  streams: streams,
                  participants: participants,
                  compact: compact,
                )
              : WatchedStreamsLayout(
                  roomId: roomId,
                  watchedStreams: watchedStreams,
                  minimizedStreams: minimizedStreams,
                  otherStreams: otherStreams,
                  participants: participants,
                  broadcastSettings: broadcastSettings,
                  status: call.status,
                  cameraBusy: call.cameraBusy,
                  compact: compact,
                ),
        ),
        Controls(room: room, call: call, joined: joined),
        if (joined && ptt && (compact || Platform.isAndroid))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: PttButton(pressed: call.pttPressed),
          ),
      ],
    );
  }
}
