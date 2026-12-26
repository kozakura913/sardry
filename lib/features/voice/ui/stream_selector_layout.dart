// 状態 A: 配信はあるが視聴中の配信が 0 本のときの選択画面。
// すべての配信を未視聴プレースホルダとして表示し、タップで視聴を開始する。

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

/// 視聴中の配信がないときの配信選択画面。
class StreamSelectorLayout extends ConsumerWidget {
  const StreamSelectorLayout({
    super.key,
    required this.roomId,
    required this.streams,
    required this.participants,
    required this.compact,
  });

  final String roomId;
  final List<VoiceVideoStream> streams;
  final List<VoiceParticipant> participants;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final controller = ref.read(voiceControllerProvider);
    final tileWidth = compact ? 240.0 : 300.0;
    final tileHeight = compact ? 148.0 : 182.0;

    void openFullscreen(VoiceVideoStream stream) {
      if (!context.mounted) return;
      controller.watchStream(stream.streamId);
      unawaited(
        openFullscreenVideo(context, roomId: roomId, streamId: stream.streamId),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              context.l10n.voiceStreamsTitle(streams.length),
              style: text.user.copyWith(color: colors.textSoft),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: tileHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: streams.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final s = streams[i];
                return SizedBox(
                  width: tileWidth,
                  child: VideoStreamTile(
                    key: ValueKey(s.streamId),
                    stream: s,
                    compact: compact,
                    onSelect: () => controller.watchStream(s.streamId),
                    onFullscreen: () => openFullscreen(s),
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
              },
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
            child: Text(
              context.l10n.voiceParticipantsTitle(participants.length),
              style: text.user.copyWith(color: colors.textSoft),
            ),
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final cols = compact
                ? 2
                : (constraints.crossAxisExtent / 220).floor().clamp(2, 5);
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverGrid(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => ParticipantTile(
                    key: ValueKey(participants[i].key),
                    participant: participants[i],
                    compact: compact,
                  ),
                  childCount: participants.length,
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: compact ? 1.0 : 1.15,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
