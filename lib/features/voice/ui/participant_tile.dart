// 通話画面の参加者カード（映像なしのアバタータイル）。
// 右クリック（モバイルは長押し）で参加者ごとの音量調整。

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_avatar.dart';
import '../voice_models.dart';
import 'participant_volume_popover.dart';

class ParticipantTile extends StatelessWidget {
  const ParticipantTile({
    super.key,
    required this.participant,
    this.compact = false,
    this.enableAudioMenu = true,
  });
  final VoiceParticipant participant;
  final bool compact;
  final bool enableAudioMenu;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final p = participant;
    final speaking = p.isSpeaking;
    final avatarSize = compact ? 64.0 : 72.0;
    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        color: speaking
            ? colors.accentSurface.withValues(alpha: 0.55)
            : colors.cardRaised,
        borderRadius: MvRadius.brCard,
        border: Border.all(
          color: speaking ? colors.accentBright : colors.border,
          width: speaking ? 2 : 1,
        ),
      ),
      child: Stack(
        children: [
          Center(
            child: MvAvatar(
              name: p.displayName,
              seed: p.userId,
              mxc: p.avatarUrl,
              size: avatarSize,
            ),
          ),
          Positioned(
            left: 10,
            bottom: 10,
            right: _statusIconCount(p) > 1 ? 70 : 44,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: speaking
                      ? colors.accentSurface
                      : colors.background.withValues(alpha: 0.85),
                  borderRadius: MvRadius.brPill,
                ),
                child: Text(
                  p.isLocal
                      ? context.l10n.voiceSelfName(p.displayName)
                      : p.displayName,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: speaking ? colors.accentText : colors.text,
                  ),
                ),
              ),
            ),
          ),
          Positioned(right: 10, bottom: 10, child: _StatusIcon(p: p)),
          if (p.isStreaming)
            Positioned(
              left: 10,
              top: 10,
              child: Container(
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
            ),
          if (p.quality == VoiceQuality.poor)
            Positioned(
              right: 10,
              top: 10,
              child: Tooltip(
                message: context.l10n.voicePoorConnection,
                child: Icon(
                  Icons.network_check,
                  size: 16,
                  color: colors.warning,
                ),
              ),
            ),
          if (speaking)
            Positioned(
              right: 10,
              top: 10,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colors.accentBright,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );

    if (p.isLocal || !enableAudioMenu) return tile;
    return GestureDetector(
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
      child: tile,
    );
  }
}

bool _isLocallyMuted(VoiceParticipant p) => !p.isLocal && p.volume == 0;

int _statusIconCount(VoiceParticipant p) =>
    (_isLocallyMuted(p) ? 1 : 0) + (p.isDeafened || p.isMuted ? 1 : 0);

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.p});
  final VoiceParticipant p;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final neutralBackground = colors.background.withValues(alpha: 0.85);
    final badges = <Widget>[
      if (_isLocallyMuted(p))
        _StatusBadge(
          icon: Icons.volume_off,
          foreground: colors.danger,
          background: colors.dangerSurface,
        ),
      if (p.isDeafened)
        _StatusBadge(
          icon: Icons.headset_off,
          foreground: colors.textSoft,
          background: neutralBackground,
        )
      else if (p.isMuted)
        _StatusBadge(
          icon: Icons.mic_off,
          foreground: colors.textSoft,
          background: neutralBackground,
        ),
    ];
    if (badges.isEmpty) {
      return p.isSpeaking
          ? Icon(Icons.graphic_eq, size: 18, color: colors.accentBright)
          : const SizedBox.shrink();
    }
    if (badges.length == 1) return badges.single;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [badges[0], const SizedBox(width: 4), badges[1]],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.icon,
    required this.foreground,
    required this.background,
  });
  final IconData icon;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(color: background, shape: BoxShape.circle),
    child: Icon(icon, size: 14, color: foreground),
  );
}
