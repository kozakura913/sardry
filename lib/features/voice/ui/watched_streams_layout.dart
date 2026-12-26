// 視聴中の配信があるときのレイアウト。
// 1 本なら単一ステージ、2 本以上ならグリッド表示し、下部に未視聴配信と参加者を並べる。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../broadcast_settings.dart';
import '../voice_models.dart';
import 'participant_grid.dart';
import 'stream_bottom_strip.dart';
import 'stream_grid_layout.dart';
import 'stream_stage_tile.dart';

/// 視聴中の配信を主領域に表示し、下部に未視聴の配信と参加者を並べるレイアウト。
class WatchedStreamsLayout extends ConsumerWidget {
  const WatchedStreamsLayout({
    super.key,
    required this.roomId,
    required this.watchedStreams,
    required this.minimizedStreams,
    required this.otherStreams,
    required this.participants,
    required this.broadcastSettings,
    required this.status,
    required this.cameraBusy,
    required this.compact,
  });

  final String roomId;
  final List<VoiceVideoStream> watchedStreams;
  final List<VoiceVideoStream> minimizedStreams;
  final List<VoiceVideoStream> otherStreams;
  final List<VoiceParticipant> participants;
  final BroadcastSettings broadcastSettings;
  final VoiceConnectionStatus status;
  final bool cameraBusy;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: watchedStreams.isEmpty
              ? ParticipantGrid(
                  participants: participants,
                  compact: compact,
                  enableAudioMenu: true,
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: watchedStreams.length == 1
                      ? StreamStageTile(
                          key: ValueKey(watchedStreams.first.streamId),
                          roomId: roomId,
                          stream: watchedStreams.first,
                          broadcastSettings: broadcastSettings,
                          status: status,
                          cameraBusy: cameraBusy,
                          zoomable: true,
                          compact: compact,
                        )
                      : StreamGridStage(
                          streams: watchedStreams,
                          tileBuilder: (context, stream) => StreamStageTile(
                            key: ValueKey(stream.streamId),
                            roomId: roomId,
                            stream: stream,
                            broadcastSettings: broadcastSettings,
                            status: status,
                            cameraBusy: cameraBusy,
                            compact: true,
                          ),
                        ),
                ),
        ),
        StreamBottomStrip(
          roomId: roomId,
          minimizedStreams: minimizedStreams,
          otherStreams: otherStreams,
          participants: participants,
          compact: compact,
        ),
      ],
    );
  }
}
