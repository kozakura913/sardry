// ボイスルームの参加者 1 行。
// 参加中のルームでは右クリック（モバイルは長押し）で参加者ごとの音量調整。

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_avatar.dart';
import '../voice/ui/participant_volume_popover.dart';
import '../voice/voice_models.dart';

class VoiceParticipantRow extends StatelessWidget {
  const VoiceParticipantRow({
    super.key,
    required this.participant,
    required this.roomId,
    required this.isStreaming,
    this.enableAudioMenu = false,
  });
  final VoiceParticipant participant;
  final String roomId;
  final bool isStreaming;
  final bool enableAudioMenu;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final p = participant;
    final locallyMuted = !p.isLocal && p.volume == 0;
    final hasMuteIndicator = locallyMuted || p.isDeafened || p.isMuted;
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(28, 3, 8, 3),
      child: Row(
        children: [
          MvAvatar(
            name: p.displayName,
            seed: p.userId,
            mxc: p.avatarUrl,
            size: 22,
            speaking: p.isSpeaking,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              p.displayName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: p.isSpeaking ? colors.textStrong : colors.textSoft,
                fontWeight: p.isSpeaking ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          // 配信中の相手には赤い LIVE バッジを出す。
          if (isStreaming)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: colors.danger,
                borderRadius: MvRadius.brPill,
              ),
              child: Text(
                'LIVE',
                style: TextStyle(
                  fontSize: 9,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onError,
                ),
              ),
            ),
          if (isStreaming && hasMuteIndicator) const SizedBox(width: 4),
          // 自分がローカルミュート（音量 0）にしている相手（#119）。
          // 発話中でも隠さず、誰をミュートしているかが分かるようにする。
          if (locallyMuted)
            Tooltip(
              message: context.l10n.voiceLocalMute,
              child: Icon(Icons.volume_off, size: 14, color: colors.danger),
            ),
          if (locallyMuted && (p.isDeafened || p.isMuted))
            const SizedBox(width: 4),
          // 発話中はアバターの縁取りと太字で分かるため、タグは出さない。
          if (p.isDeafened)
            Icon(Icons.headset_off, size: 14, color: colors.textSoft)
          else if (p.isMuted)
            Icon(Icons.mic_off, size: 14, color: colors.textSoft),
        ],
      ),
    );
    if (p.isLocal || !enableAudioMenu) return row;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapDown: (d) => unawaited(
        showParticipantVolumePopover(
          context,
          participant: p,
          position: d.globalPosition,
        ),
      ),
      onLongPressStart: (d) => unawaited(
        showParticipantVolumePopover(
          context,
          participant: p,
          position: d.globalPosition,
        ),
      ),
      child: row,
    );
  }
}
