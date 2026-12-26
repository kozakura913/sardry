// ビデオ配信（画面共有・カメラ）のサムネイル／小画面カードとオーバーレイ操作ボタン。
// 右クリック（モバイルは長押し）で配信音声の音量・ミュート・フルスクリーンの
// ポップオーバーを開く。一覧カードのタップは拡大表示への選択に使う。

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../voice_models.dart';
import 'stream_control_buttons.dart';
import 'stream_placeholder_body.dart';
import 'stream_volume_popover.dart';

export 'stream_control_buttons.dart';

/// 未選択配信の一覧カード／小画面ストリップ用タイル。
///
/// [videoBuilder] が null の場合はライブ映像を描画せず、視聴開始用の
/// プレースホルダ（「視聴する」ピル付き）を表示する。
class VideoStreamTile extends StatelessWidget {
  const VideoStreamTile({
    super.key,
    required this.stream,
    this.videoBuilder,
    required this.onSelect,
    this.onToggleAudioMute,
    this.onOpenAudioMenu,
    this.onFullscreen,
    this.onStopWatching,
    this.onSwitchCamera,
    this.semanticsLabel,
    this.compact = false,
  });

  final VoiceVideoStream stream;
  final WidgetBuilder? videoBuilder;
  final VoidCallback onSelect;
  final VoidCallback? onToggleAudioMute;
  final ValueChanged<Offset>? onOpenAudioMenu;

  /// ライブ表示タイルの読み上げラベル。null なら配信者名などの表示内容に任せる。
  final String? semanticsLabel;

  /// 右上のフルスクリーンボタンを押したときの動作。null ならボタンを出さない。
  final VoidCallback? onFullscreen;

  /// 視聴中タイル右上の「視聴を終了（×）」ボタンを押したときの動作。null なら出さない。
  ///
  /// ローカル配信では「カメラをオフ」「画面共有を停止」として使う。
  final VoidCallback? onStopWatching;

  /// ローカルカメラ配信の向きを切り替えるボタン。null なら出さない。
  final VoidCallback? onSwitchCamera;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final radius = compact ? MvRadius.brLg : MvRadius.brXl;
    final isPlaceholder = videoBuilder == null;
    final semanticLabel = isPlaceholder
        ? '${stream.displayName} ${context.l10n.voiceStreamWatch}'
        : semanticsLabel;
    final hasExplicitSemantics = isPlaceholder || semanticsLabel != null;
    final showAudioMute =
        !isPlaceholder && stream.hasAudio && onToggleAudioMute != null;
    final showStopWatching = !isPlaceholder && onStopWatching != null;
    final showSwitchCamera = !isPlaceholder && onSwitchCamera != null;
    final nameLabel = stream.isLocal && stream.cameraFacing != null
        ? '${stream.displayName} '
              '(${switch (stream.cameraFacing!) {
                VoiceCameraFacing.back => context.l10n.voiceCameraFacingBack,
                VoiceCameraFacing.front => context.l10n.voiceCameraFacingFront,
              }})'
        : stream.displayName;
    final card = Material(
      color: isPlaceholder ? colors.cardRaised : colors.background,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.borderStrong, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            button: hasExplicitSemantics,
            label: semanticLabel,
            excludeSemantics: hasExplicitSemantics,
            child: InkWell(
              onTap: onSelect,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (videoBuilder != null)
                    videoBuilder!(context)
                  else
                    StreamPlaceholderBody(stream: stream, compact: compact),
                  // 左上: 配信種別バッジ
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 8 : 10,
                        vertical: compact ? 2 : 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.background.withValues(alpha: 0.84),
                        borderRadius: MvRadius.brPill,
                      ),
                      child: Text(
                        stream.sourceLabel(context.l10n),
                        style: TextStyle(
                          fontSize: compact ? 10 : 11,
                          fontWeight: FontWeight.w700,
                          color: colors.accentText,
                        ),
                      ),
                    ),
                  ),
                  // 下部: 配信者名
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 8 : 10,
                          vertical: compact ? 2 : 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.background.withValues(alpha: 0.86),
                          borderRadius: MvRadius.brPill,
                        ),
                        child: Text(
                          nameLabel,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 11 : 12,
                            fontWeight: FontWeight.w700,
                            color: colors.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // 右上: カメラ切替・配信音声ミュート・フルスクリーン・視聴終了（InkWell / Semantics の外に置き入れ子を避ける）
          if (showSwitchCamera ||
              showAudioMute ||
              onFullscreen != null ||
              showStopWatching)
            Positioned(
              right: 8,
              top: 8,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showSwitchCamera)
                    StreamCameraSwitchButton(
                      key: const Key('voiceRoomView.switchCameraButton'),
                      compact: compact,
                      onPressed: onSwitchCamera!,
                    ),
                  if (showAudioMute) ...[
                    if (showSwitchCamera) const SizedBox(width: 6),
                    StreamAudioMuteButton(
                      muted: stream.isAudioMuted,
                      compact: compact,
                      onPressed: onToggleAudioMute!,
                    ),
                  ],
                  if (onFullscreen != null) ...[
                    if (showSwitchCamera || showAudioMute)
                      const SizedBox(width: 6),
                    StreamFullscreenButton(
                      compact: compact,
                      onPressed: onFullscreen!,
                    ),
                  ],
                  if (showStopWatching) ...[
                    if (showSwitchCamera ||
                        showAudioMute ||
                        onFullscreen != null)
                      const SizedBox(width: 6),
                    StreamStopWatchingButton(
                      compact: compact,
                      tooltip: stream.isLocal
                          ? switch (stream.source) {
                              VoiceVideoSource.camera =>
                                context.l10n.voiceCameraStop,
                              VoiceVideoSource.screenShare =>
                                context.l10n.voiceScreenShareStop,
                            }
                          : null,
                      onPressed: onStopWatching!,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
    if (onOpenAudioMenu == null) return card;
    return GestureDetector(
      onSecondaryTapDown: (d) => onOpenAudioMenu!(d.globalPosition),
      onLongPressStart: (d) => onOpenAudioMenu!(d.globalPosition),
      child: card,
    );
  }
}

/// 配信音声の音量（0〜200%）とローカルミュートを調整するポップオーバーを表示する。
///
/// [isFullscreen] はポップオーバーを開いた時点でフルスクリーン表示中かどうか。
/// チェックを変更するとダイアログを閉じ、次のフレームで [onFullscreenChanged] を
/// 呼ぶ（フルスクリーンのルートを二重に pop しないため）。
Future<void> showStreamAudioVolumePopover(
  BuildContext context, {
  required VoiceVideoStream stream,
  required Offset position,
  required ValueChanged<double> onVolumeChanged,
  required ValueChanged<bool> onMuteChanged,
  bool isFullscreen = false,
  ValueChanged<bool>? onFullscreenChanged,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.transparent,
    builder: (context) {
      final size = MediaQuery.sizeOf(context);
      return Stack(
        children: [
          Positioned(
            left: position.dx.clamp(8.0, math.max(8.0, size.width - 276)),
            // 音量スライダー＋ミュート＋フルスクリーンのチェックボックスが収まる高さ。
            top: position.dy.clamp(8.0, math.max(8.0, size.height - 250)),
            child: Material(
              color: Colors.transparent,
              child: StreamVolumePopover(
                stream: stream,
                onVolumeChanged: onVolumeChanged,
                onMuteChanged: onMuteChanged,
                isFullscreen: isFullscreen,
                onFullscreenChanged: onFullscreenChanged,
              ),
            ),
          ),
        ],
      );
    },
  );
}
