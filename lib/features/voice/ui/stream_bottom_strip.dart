// 視聴中ステージの下部に並べる、未視聴の他配信プレースホルダと参加者ストリップ。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import 'fullscreen_video_view.dart';
import 'participant_tile.dart';
import 'video_stream_tile.dart';
import 'video_view_helpers.dart';

/// 未視聴の配信（プレースホルダカード）と参加者のコンパクトタイルを
/// 横スクロールで表示する下部ストリップ。
class StreamBottomStrip extends ConsumerWidget {
  const StreamBottomStrip({
    super.key,
    required this.roomId,
    required this.otherStreams,
    required this.participants,
    required this.compact,
  });

  final String roomId;
  final List<VoiceVideoStream> otherStreams;
  final List<VoiceParticipant> participants;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(voiceControllerProvider);
    final stripHeight = compact ? 104.0 : 120.0;
    final smallStreamWidth = compact ? 172.0 : 204.0;
    final participantWidth = compact ? 100.0 : 114.0;

    void openFullscreen(VoiceVideoStream stream) {
      if (!context.mounted) return;
      controller.watchStream(stream.streamId);
      unawaited(
        openFullscreenVideo(context, roomId: roomId, streamId: stream.streamId),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Text(
            otherStreams.isNotEmpty
                ? context.l10n.voiceOthersAndParticipants(
                    otherStreams.length,
                    participants.length,
                  )
                : context.l10n.voiceParticipantsTitle(participants.length),
            style: MvText.dim.copyWith(color: MvColors.textSoft),
          ),
        ),
        SizedBox(
          height: stripHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            itemCount: otherStreams.length + participants.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              if (index < otherStreams.length) {
                final s = otherStreams[index];
                return SizedBox(
                  width: smallStreamWidth,
                  child: VideoStreamTile(
                    key: ValueKey('small:${s.streamId}'),
                    stream: s,
                    compact: true,
                    onSelect: () => controller.watchStream(s.streamId),
                    onOpenAudioMenu: s.isLocal
                        ? null
                        : (pos) => unawaited(
                            openStreamAudioMenu(
                              context,
                              controller,
                              s,
                              pos,
                              onFullscreenChanged: (value) {
                                if (value) openFullscreen(s);
                              },
                            ),
                          ),
                  ),
                );
              }
              final p = participants[index - otherStreams.length];
              return SizedBox(
                width: participantWidth,
                child: ParticipantTile(
                  key: ValueKey('strip:${p.key}'),
                  participant: p,
                  compact: true,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
