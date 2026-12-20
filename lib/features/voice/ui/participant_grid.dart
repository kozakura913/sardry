// 通話参加者のアバターグリッド。

import 'package:material_ui/material_ui.dart';

import '../voice_models.dart';
import 'participant_tile.dart';

class ParticipantGrid extends StatelessWidget {
  const ParticipantGrid({
    super.key,
    required this.participants,
    required this.compact,
    this.enableAudioMenu = true,
  });
  final List<VoiceParticipant> participants;
  final bool compact;
  final bool enableAudioMenu;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = compact ? 2 : (c.maxWidth / 220).floor().clamp(2, 5);
      return GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: compact ? 1.0 : 1.15,
        ),
        itemCount: participants.length,
        itemBuilder: (_, i) => ParticipantTile(
          key: ValueKey(participants[i].key),
          participant: participants[i],
          compact: compact,
          enableAudioMenu: enableAudioMenu,
        ),
      );
    },
  );
}
