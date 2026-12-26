// 未選択配信タイルに表示するプレースホルダ（視聴するピル付き）。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_avatar.dart';
import '../voice_models.dart';

class StreamPlaceholderBody extends StatelessWidget {
  const StreamPlaceholderBody({
    super.key,
    required this.stream,
    required this.compact,
  });

  final VoiceVideoStream stream;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final avatarSize = compact ? 24.0 : 44.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(8, compact ? 16 : 24, 8, compact ? 18 : 28),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (stream.avatarUrl != null)
                MvAvatar(
                  name: stream.displayName,
                  seed: stream.userId,
                  mxc: stream.avatarUrl,
                  size: avatarSize,
                )
              else
                Container(
                  width: avatarSize,
                  height: avatarSize,
                  decoration: BoxDecoration(
                    color: colors.background,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    stream.source == VoiceVideoSource.screenShare
                        ? Icons.screen_share_outlined
                        : Icons.videocam_outlined,
                    size: compact ? 15 : 22,
                    color: colors.textSoft,
                  ),
                ),
              SizedBox(height: compact ? 4 : 8),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 12,
                  vertical: compact ? 2 : 4,
                ),
                decoration: BoxDecoration(
                  color: colors.accentSurface,
                  borderRadius: MvRadius.brPill,
                  border: Border.all(color: colors.accentBright),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_arrow_rounded,
                      size: compact ? 13 : 16,
                      color: colors.accentText,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      context.l10n.voiceStreamWatch,
                      style: TextStyle(
                        fontSize: compact ? 10.5 : 12,
                        fontWeight: FontWeight.w700,
                        color: colors.accentText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
