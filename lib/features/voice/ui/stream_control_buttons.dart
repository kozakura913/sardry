// 配信タイル／フルスクリーンで使う操作ボタン群。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';

/// 配信音声のみをローカルミュート／解除する丸ボタン。
class StreamAudioMuteButton extends StatelessWidget {
  const StreamAudioMuteButton({
    super.key,
    required this.muted,
    required this.onPressed,
    this.compact = false,
  });

  final bool muted;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 32.0 : 36.0;
    final label = muted
        ? context.l10n.voiceStreamAudioUnmute
        : context.l10n.voiceStreamAudioMute;
    return Semantics(
      button: true,
      toggled: muted,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: muted
              ? MvColors.dangerSurface
              : MvColors.background.withValues(alpha: 0.84),
          shape: CircleBorder(
            side: BorderSide(
              color: muted ? MvColors.danger : MvColors.borderStrong,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                muted ? Icons.volume_off : Icons.volume_up,
                size: compact ? 16 : 18,
                color: muted ? MvColors.danger : MvColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 配信をフルスクリーンで表示する丸ボタン。
///
/// フルスクリーン表示中は [fullscreen] を true にして終了アイコンを出す。
class StreamFullscreenButton extends StatelessWidget {
  const StreamFullscreenButton({
    super.key,
    required this.onPressed,
    this.fullscreen = false,
    this.compact = false,
  });

  final VoidCallback onPressed;
  final bool fullscreen;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 32.0 : 36.0;
    final label = fullscreen
        ? context.l10n.voiceExitFullscreen
        : context.l10n.voiceEnterFullscreen;
    return Semantics(
      button: true,
      toggled: fullscreen,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: MvColors.background.withValues(alpha: 0.84),
          shape: const CircleBorder(
            side: BorderSide(color: MvColors.borderStrong),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                size: compact ? 16 : 18,
                color: MvColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ローカルカメラ配信の向きを切り替える丸ボタン。
///
/// [onPressed] が null のときはグレーアウトして押せなくする（切替処理中など）。
class StreamCameraSwitchButton extends StatelessWidget {
  const StreamCameraSwitchButton({
    super.key,
    required this.onPressed,
    this.compact = false,
  });

  final VoidCallback? onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 32.0 : 36.0;
    final enabled = onPressed != null;
    final label = context.l10n.voiceCameraSwitch;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: MvColors.background.withValues(alpha: 0.84),
          shape: const CircleBorder(
            side: BorderSide(color: MvColors.borderStrong),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                Icons.cameraswitch_outlined,
                size: compact ? 16 : 18,
                color: enabled ? MvColors.text : MvColors.textDim,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 配信の視聴（購読）を終了する丸ボタン。ローカルカメラでは「カメラをオフ」に使う。
class StreamStopWatchingButton extends StatelessWidget {
  const StreamStopWatchingButton({
    super.key,
    required this.onPressed,
    this.compact = false,
    this.tooltip,
  });

  final VoidCallback onPressed;
  final bool compact;

  /// ツールチップの文言。null なら「視聴を終了」。
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 32.0 : 36.0;
    final label = tooltip ?? context.l10n.voiceStreamStopWatching;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: MvColors.background.withValues(alpha: 0.84),
          shape: const CircleBorder(
            side: BorderSide(color: MvColors.borderStrong),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                Icons.close,
                size: compact ? 16 : 18,
                color: MvColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
