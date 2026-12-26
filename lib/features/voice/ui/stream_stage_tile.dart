// 視聴中の配信タイル（単一ステージ／グリッド共用）。
// 左上に種別バッジと配信者名、右上に操作ボタンを重ねる。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../broadcast_settings.dart';
import '../voice_controller.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import 'fullscreen_video_view.dart';
import 'stream_control_buttons.dart';
import 'video_view_helpers.dart';
import 'voice_stream_feedback.dart';
import 'zoomable_video_viewport.dart';

/// 視聴中の配信 1 本を表示するタイル。
///
/// [zoomable] が true の単一ステージでは [ZoomableVideoViewport] でズーム・
/// ドラッグ移動できる。false のグリッドタイルではズームせず、ダブルクリック
/// （ダブルタップ）と右上のフルスクリーンボタンでフルスクリーン表示を開く。
/// シングルクリックでは何もしない。
class StreamStageTile extends ConsumerStatefulWidget {
  const StreamStageTile({
    super.key,
    required this.roomId,
    required this.stream,
    required this.broadcastSettings,
    required this.status,
    required this.cameraBusy,
    this.zoomable = false,
    this.compact = false,
  });

  final String roomId;
  final VoiceVideoStream stream;
  final BroadcastSettings broadcastSettings;
  final VoiceConnectionStatus status;
  final bool cameraBusy;
  final bool zoomable;
  final bool compact;

  @override
  ConsumerState<StreamStageTile> createState() => _StreamStageTileState();
}

class _StreamStageTileState extends ConsumerState<StreamStageTile> {
  final _viewportKey = GlobalKey<ZoomableVideoViewportState>();
  double _zoom = kMinVideoZoom;

  @override
  void didUpdateWidget(covariant StreamStageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stream.streamId != widget.stream.streamId) {
      _zoom = kMinVideoZoom;
    }
  }

  void _openFullscreen(VoiceController controller) {
    if (!mounted) return;
    controller.watchStream(widget.stream.streamId);
    unawaited(
      openFullscreenVideo(
        context,
        roomId: widget.roomId,
        streamId: widget.stream.streamId,
      ),
    );
  }

  void _openAudioMenu(VoiceController controller, Offset position) {
    final stream = widget.stream;
    unawaited(
      openStreamAudioMenu(
        context,
        controller,
        stream,
        position,
        onFullscreenChanged: (value) {
          if (value) _openFullscreen(controller);
        },
      ),
    );
  }

  void _stopWatching(VoiceController controller) {
    final stream = widget.stream;
    if (stream.isLocal) {
      unawaited(stopLocalStreamWithFeedback(context, ref, stream));
    } else {
      controller.unwatchStream(stream.streamId);
    }
  }

  Widget _buildVideo(VoiceController controller) {
    final stream = widget.stream;
    final colors = context.appColors;
    final video = buildStreamVideo(ref, context, controller, stream);
    if (!widget.zoomable) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => _openFullscreen(controller),
        onSecondaryTapDown: stream.isLocal
            ? null
            : (d) => _openAudioMenu(controller, d.globalPosition),
        onLongPressStart: stream.isLocal
            ? null
            : (d) => _openAudioMenu(controller, d.globalPosition),
        child: ClipRRect(
          borderRadius: MvRadius.brXl,
          child: ColoredBox(
            color: colors.background,
            child: SizedBox.expand(child: video),
          ),
        ),
      );
    }
    return GestureDetector(
      onSecondaryTapDown: stream.isLocal
          ? null
          : (d) => _openAudioMenu(controller, d.globalPosition),
      onLongPressStart: stream.isLocal
          ? null
          : (d) => _openAudioMenu(controller, d.globalPosition),
      child: ZoomableVideoViewport(
        key: _viewportKey,
        streamKey: stream.streamId,
        borderRadius: MvRadius.brXl,
        onZoomChanged: (z) => setState(() => _zoom = z),
        onDoubleTap: () => _openFullscreen(controller),
        child: video,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final controller = ref.read(voiceControllerProvider);
    final stream = widget.stream;
    final zoomed = widget.zoomable && _zoom > kMinVideoZoom + 0.01;
    final canSwitch = canSwitchLocalCamera(
      stream,
      widget.status,
      widget.broadcastSettings,
      widget.cameraBusy,
    );
    final borderColor = widget.zoomable
        ? colors.accent.withValues(alpha: 0.75)
        : colors.borderStrong;

    return Material(
      color: colors.background,
      shape: RoundedRectangleBorder(
        borderRadius: MvRadius.brXl,
        side: BorderSide(
          color: borderColor,
          width: widget.zoomable ? 1.5 : 1.2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildVideo(controller),
          // 上部オーバーレイ: 左（種別・配信者名）と右（ズームリセット・操作ボタン）
          Positioned(
            left: 12,
            right: 12,
            top: 12,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // 狭い画面でズームリセットや操作ボタンが並ぶときは、
                        // 種別バッジを省いて配信者名を優先し、行のオーバーフローを防ぐ。
                        final showSourceBadge = constraints.maxWidth >= 112;
                        return IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
                            decoration: BoxDecoration(
                              color: colors.background.withValues(alpha: 0.86),
                              borderRadius: MvRadius.brPill,
                              border: Border.all(color: colors.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (showSourceBadge) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.accentSurface,
                                      borderRadius: MvRadius.brPill,
                                    ),
                                    child: Text(
                                      stream.sourceLabel(context.l10n),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: colors.accentText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Flexible(
                                  child: Text(
                                    stream.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.user,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (zoomed) ...[
                  Tooltip(
                    message: context.l10n.voiceZoomReset,
                    child: Material(
                      color: colors.accentSurface,
                      shape: StadiumBorder(
                        side: BorderSide(color: colors.accentBright),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _viewportKey.currentState?.resetZoom(),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${_zoom.toStringAsFixed(1)}x',
                                style: text.code.copyWith(
                                  color: colors.accentText,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.refresh,
                                size: 14,
                                color: colors.accentText,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (canSwitch) ...[
                  StreamCameraSwitchButton(
                    key: const Key('voiceRoomView.switchCameraButton'),
                    compact: widget.compact,
                    onPressed: () =>
                        unawaited(confirmAndSwitchCamera(context, ref, stream)),
                  ),
                  const SizedBox(width: 8),
                ],
                StreamMinimizeButton(
                  compact: widget.compact,
                  onPressed: () => controller.minimizeStream(stream.streamId),
                ),
                const SizedBox(width: 8),
                StreamFullscreenButton(
                  compact: widget.compact,
                  onPressed: () => _openFullscreen(controller),
                ),
                const SizedBox(width: 8),
                StreamStopWatchingButton(
                  compact: widget.compact,
                  tooltip: stream.isLocal
                      ? switch (stream.source) {
                          VoiceVideoSource.camera =>
                            context.l10n.voiceCameraStop,
                          VoiceVideoSource.screenShare =>
                            context.l10n.voiceScreenShareStop,
                        }
                      : null,
                  onPressed: () => _stopWatching(controller),
                ),
              ],
            ),
          ),
          // 左下: ズーム操作ヒント（ズーム中のみ）
          if (zoomed)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.background.withValues(alpha: 0.74),
                      borderRadius: MvRadius.brPill,
                    ),
                    child: Text(
                      context.l10n.voiceZoomHint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.dim,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
