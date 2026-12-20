// 配信音声の音量・ミュート・フルスクリーンを調整するポップオーバー本体。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../voice_models.dart';

class StreamVolumePopover extends StatefulWidget {
  const StreamVolumePopover({
    super.key,
    required this.stream,
    required this.onVolumeChanged,
    required this.onMuteChanged,
    required this.isFullscreen,
    required this.onFullscreenChanged,
  });

  final VoiceVideoStream stream;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<bool> onMuteChanged;
  final bool isFullscreen;
  final ValueChanged<bool>? onFullscreenChanged;

  @override
  State<StreamVolumePopover> createState() => StreamVolumePopoverState();
}

class StreamVolumePopoverState extends State<StreamVolumePopover> {
  late double _volume = clampParticipantVolume(widget.stream.audioVolume);
  late bool _muted = widget.stream.isAudioMuted;

  void _setVolume(double v) {
    final rounded = clampParticipantVolume((v * 100).round() / 100);
    setState(() => _volume = rounded);
    widget.onVolumeChanged(rounded);
  }

  @override
  Widget build(BuildContext context) {
    final boosted = !_muted && _volume > kDefaultParticipantVolume;
    return Container(
      width: 268,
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
                    context.l10n.voiceStreamVolume(widget.stream.displayName),
                    overflow: TextOverflow.ellipsis,
                    style: MvText.user,
                  ),
                ),
                if (widget.stream.hasAudio)
                  Text(
                    '${(_volume * 100).round()}%',
                    style: boosted
                        ? MvText.code.copyWith(color: MvColors.warning)
                        : MvText.code,
                  ),
              ],
            ),
            if (!widget.stream.hasAudio) ...[
              const SizedBox(height: 8),
              Text(context.l10n.voiceNoStreamAudio, style: MvText.dim),
            ] else ...[
              Slider(
                min: kMinParticipantVolume,
                max: kMaxParticipantVolume,
                value: _volume,
                // ミュート中も音量は変えられる（#85）。解除したときにこの音量で鳴る。
                // ミュート中であることが分かるよう、色だけ落とす。
                activeColor: _muted
                    ? MvColors.textMuted
                    : (boosted ? MvColors.warning : null),
                onChanged: _setVolume,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('0%', style: MvText.handle),
                    InkWell(
                      borderRadius: MvRadius.brSm,
                      onTap: () => _setVolume(kDefaultParticipantVolume),
                      child: Tooltip(
                        message: context.l10n.voiceReset100,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            '100%',
                            style: MvText.handle.copyWith(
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
                  final next = v ?? false;
                  setState(() => _muted = next);
                  widget.onMuteChanged(next);
                },
                title: Text(
                  context.l10n.voiceStreamAudioMute,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
            if (widget.onFullscreenChanged != null)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: widget.isFullscreen,
                onChanged: (v) {
                  final next = v ?? false;
                  final callback = widget.onFullscreenChanged;
                  // このダイアログだけを閉じ、フルスクリーン側の pop と競合させない。
                  Navigator.of(context).pop();
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => callback?.call(next),
                  );
                },
                title: Text(
                  context.l10n.voiceFullscreen,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
