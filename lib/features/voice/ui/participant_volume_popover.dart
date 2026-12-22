// 参加者の音量・ローカルミュート・ノイズ除去を調整するポップオーバー。
// 通話画面の参加者カードと左サイドバーの参加者行の両方から利用する。

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../voice_models.dart';
import '../voice_providers.dart';

/// 指定したグローバル座標の近くに [ParticipantVolumePopover] を表示する。
Future<void> showParticipantVolumePopover(
  BuildContext context, {
  required VoiceParticipant participant,
  required Offset position,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.transparent,
    useSafeArea: false,
    builder: (context) {
      final size = MediaQuery.sizeOf(context);
      final padding = MediaQuery.paddingOf(context);
      final minLeft = padding.left + 8.0;
      final minTop = padding.top + 8.0;
      final maxLeft = math.max(minLeft, size.width - padding.right - 268.0);
      final maxTop = math.max(minTop, size.height - padding.bottom - 240.0);
      return Stack(
        children: [
          Positioned(
            left: position.dx.clamp(minLeft, maxLeft),
            top: position.dy.clamp(minTop, maxTop),
            child: ParticipantVolumePopover(participant: participant),
          ),
        ],
      );
    },
  );
}

class ParticipantVolumePopover extends ConsumerStatefulWidget {
  const ParticipantVolumePopover({super.key, required this.participant});
  final VoiceParticipant participant;

  @override
  ConsumerState<ParticipantVolumePopover> createState() =>
      _ParticipantVolumePopoverState();
}

class _ParticipantVolumePopoverState
    extends ConsumerState<ParticipantVolumePopover> {
  late double _volume = widget.participant.volume == 0
      ? kDefaultParticipantVolume
      : clampParticipantVolume(widget.participant.volume);
  late bool _muted = widget.participant.volume == 0;
  late bool _noiseSuppression = widget.participant.noiseSuppression;

  Future<void> _apply() => ref
      .read(voiceControllerProvider)
      .setParticipantVolume(
        widget.participant.userId,
        widget.participant.deviceId,
        _muted ? 0 : _volume,
      );

  Future<void> _applyNoiseSuppression(bool enabled) => ref
      .read(voiceControllerProvider)
      .setParticipantNoiseSuppression(
        widget.participant.userId,
        widget.participant.deviceId,
        enabled,
      );

  void _setVolume(double v) {
    final rounded = clampParticipantVolume((v * 100).round() / 100);
    setState(() => _volume = rounded);
    unawaited(_apply());
  }

  @override
  Widget build(BuildContext context) {
    final boosted = !_muted && _volume > kDefaultParticipantVolume;
    return Container(
      width: 260,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: MvColors.cardRaised,
        borderRadius: MvRadius.brLg,
        border: Border.all(color: MvColors.accent.withValues(alpha: 0.6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.voiceUserVolume(
                      widget.participant.displayName,
                    ),
                    overflow: TextOverflow.ellipsis,
                    style: MvText.user,
                  ),
                ),
                Text(
                  '${(_volume * 100).round()}%',
                  style: boosted
                      ? MvText.code.copyWith(color: MvColors.warning)
                      : MvText.code,
                ),
              ],
            ),
            Slider(
              min: kMinParticipantVolume,
              max: kMaxParticipantVolume,
              value: _volume,
              activeColor: boosted ? MvColors.warning : null,
              onChanged: _muted ? null : _setVolume,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('0%', style: MvText.handle),
                  InkWell(
                    borderRadius: MvRadius.brSm,
                    onTap: _muted
                        ? null
                        : () => _setVolume(kDefaultParticipantVolume),
                    child: Tooltip(
                      message: context.l10n.voiceReset100,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          '100%',
                          style: _muted
                              ? MvText.handle
                              : MvText.handle.copyWith(
                                  color: MvColors.textMuted,
                                ),
                        ),
                      ),
                    ),
                  ),
                  Text('200%', style: MvText.handle),
                ],
              ),
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _muted,
              onChanged: (v) {
                setState(() => _muted = v ?? false);
                unawaited(_apply());
              },
              title: Text(
                context.l10n.voiceLocalMute,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            CheckboxListTile(
              key: const Key('participantPopover.noiseSuppression'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _noiseSuppression,
              onChanged: (v) {
                final next = v ?? false;
                setState(() => _noiseSuppression = next);
                unawaited(_applyNoiseSuppression(next));
              },
              title: Text(
                context.l10n.voiceNoiseRemoval,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
