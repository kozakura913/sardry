// 動画配信の真のフルスクリーン表示（アプリ全体を覆うルート）。
//
// 通常画面から開く場合は [openFullscreenVideo] を使う。フルスクリーン中は
// ホイールズーム・ドラッグ移動・ダブルタップリセット・配信音声ミュート・
// 右クリックメニューが使え、右上の終了ボタン・Esc・Android の戻る操作で閉じる。

import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../platform/video_fullscreen.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import 'video_stream_tile.dart';
import 'video_view_helpers.dart';
import 'zoomable_video_viewport.dart';

/// フルスクリーン表示のローディングスピナーの色。
///
/// 黒背景の上でテーマに依存せず一定のコントラストを保つため白 70% に固定する。
const _fullscreenLoadingColor = Colors.white70;

/// フルスクリーン表示の本体（配信名・操作ボタン・動画・ズーム）。
///
/// ルートやプロバイダーに依存しないため、テストではダミーの [video] を渡して
/// ボタン・ショートカットだけを検証できる。
class FullscreenVideoView extends StatefulWidget {
  const FullscreenVideoView({
    super.key,
    required this.stream,
    required this.video,
    required this.hasAudio,
    required this.isAudioMuted,
    required this.onToggleAudioMute,
    this.onOpenAudioMenu,
    required this.onExit,
  });

  final VoiceVideoStream stream;
  final Widget video;
  final bool hasAudio;
  final bool isAudioMuted;
  final VoidCallback onToggleAudioMute;

  /// 右クリック／長押しで音量メニューを開く。null なら開かない（ローカル配信など）。
  final ValueChanged<Offset>? onOpenAudioMenu;
  final VoidCallback onExit;

  @override
  State<FullscreenVideoView> createState() => _FullscreenVideoViewState();
}

class _FullscreenVideoViewState extends State<FullscreenVideoView> {
  final _viewportKey = GlobalKey<ZoomableVideoViewportState>();
  double _zoom = kMinVideoZoom;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final stream = widget.stream;
    final zoomed = _zoom > kMinVideoZoom + 0.01;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onExit,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: Colors.black,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onSecondaryTapDown: widget.onOpenAudioMenu == null
                ? null
                : (d) => widget.onOpenAudioMenu!(d.globalPosition),
            onLongPressStart: widget.onOpenAudioMenu == null
                ? null
                : (d) => widget.onOpenAudioMenu!(d.globalPosition),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ZoomableVideoViewport(
                  key: _viewportKey,
                  streamKey: stream.streamId,
                  borderRadius: BorderRadius.zero,
                  backgroundColor: Colors.black,
                  onZoomChanged: (z) => setState(() => _zoom = z),
                  onDoubleTap: widget.onExit,
                  child: widget.video,
                ),
                Positioned.fill(
                  child: SafeArea(
                    child: Stack(
                      children: [
                        Positioned(
                          left: 12,
                          right: 12,
                          top: 12,
                          child: Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: IgnorePointer(
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(
                                        6,
                                        5,
                                        12,
                                        5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.background.withValues(
                                          alpha: 0.86,
                                        ),
                                        borderRadius: MvRadius.brPill,
                                        border: Border.all(
                                          color: colors.border,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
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
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (zoomed) ...[
                                _ZoomResetPill(
                                  zoom: _zoom,
                                  onPressed: () =>
                                      _viewportKey.currentState?.resetZoom(),
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (widget.hasAudio) ...[
                                StreamAudioMuteButton(
                                  muted: widget.isAudioMuted,
                                  onPressed: widget.onToggleAudioMute,
                                ),
                                const SizedBox(width: 8),
                              ],
                              StreamFullscreenButton(
                                fullscreen: true,
                                onPressed: widget.onExit,
                              ),
                            ],
                          ),
                        ),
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
                                    color: colors.background.withValues(
                                      alpha: 0.74,
                                    ),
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
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomResetPill extends StatelessWidget {
  const _ZoomResetPill({required this.zoom, required this.onPressed});

  final double zoom;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;
    return Tooltip(
      message: context.l10n.voiceZoomReset,
      child: Material(
        color: colors.accentSurface,
        shape: StadiumBorder(side: BorderSide(color: colors.accentBright)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${zoom.toStringAsFixed(1)}x',
                  style: text.code.copyWith(
                    color: colors.accentText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.refresh, size: 14, color: colors.accentText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// フルスクリーン表示のルート。対象の配信が終了した／通話から退出した／
/// 別ルームへ移動した場合は自動で閉じる。
class FullscreenVideoPage extends ConsumerStatefulWidget {
  const FullscreenVideoPage({
    super.key,
    required this.roomId,
    required this.streamId,
  });

  final String roomId;
  final String streamId;

  @override
  ConsumerState<FullscreenVideoPage> createState() =>
      _FullscreenVideoPageState();
}

class _FullscreenVideoPageState extends ConsumerState<FullscreenVideoPage> {
  bool _popping = false;

  void _close() {
    if (_popping || !mounted) return;
    _popping = true;
    final route = ModalRoute.of(context);
    if (route == null) return;
    // 戻る操作などですでに pop が始まっている場合、popUntil はこのルートを
    // 見つけられず下のルートまで閉じてしまう。pop の完了に任せる。
    if (!route.isActive) return;
    final navigator = Navigator.of(context);
    // 右クリックメニュー（ダイアログ）が上に残っている場合も、ページまで閉じる。
    if (!route.isCurrent) {
      navigator.popUntil((r) => r == route);
    }
    navigator.pop();
  }

  Widget _buildWaiting() {
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: Focus(
        autofocus: true,
        child: Material(
          color: Colors.black,
          child: Stack(
            children: [
              const Center(
                child: CircularProgressIndicator(
                  color: _fullscreenLoadingColor,
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: SafeArea(
                  child: StreamFullscreenButton(
                    fullscreen: true,
                    onPressed: _close,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final call = ref.watch(voiceCallStateProvider).value;
    // 読み込み中（値が null）はまだ閉じない。読み込みが長引いても
    // 終了ボタンと Esc で抜けられるようにしておく。
    if (call == null) return _buildWaiting();

    final stream = call.videoStreams.firstWhereOrNull(
      (s) => s.streamId == widget.streamId,
    );
    final shouldClose =
        stream == null || call.roomId != widget.roomId || !call.isActive;
    if (shouldClose) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _close();
      });
      return const ColoredBox(color: Colors.black);
    }

    final controller = ref.read(voiceControllerProvider);
    return FullscreenVideoView(
      stream: stream,
      video: buildStreamVideo(
        ref,
        context,
        controller,
        stream,
        loadingColor: _fullscreenLoadingColor,
      ),
      hasAudio: stream.hasAudio,
      isAudioMuted: stream.isAudioMuted,
      onToggleAudioMute: () => unawaited(
        controller.setStreamAudioMuted(stream.streamId, !stream.isAudioMuted),
      ),
      onOpenAudioMenu: stream.isLocal
          ? null
          : (position) => unawaited(
              openStreamAudioMenu(
                context,
                controller,
                stream,
                position,
                isFullscreen: true,
                onFullscreenChanged: (value) {
                  if (!value) _close();
                },
              ),
            ),
      onExit: _close,
    );
  }
}

/// ルートの現在の状態から動画配信のフルスクリーン表示を開く。
///
/// すでに別のルート（ダイアログ等）が前面にある場合は二重起動を避けるため
/// 何もしない。フルスクリーンから戻ったときは OS のウィンドウ状態を戻す。
Future<void> openFullscreenVideo(
  BuildContext context, {
  required String roomId,
  required String streamId,
  @visibleForTesting Future<VideoFullscreenSession> Function()? enterFullscreen,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = ModalRoute.of(context);
  if (route == null || !route.isCurrent) return;

  final session = await (enterFullscreen ?? enterVideoFullscreen)();
  // 呼び出し元のウィジェットは watchStream などで再構築される場合があるため、
  // context ではなく開始時に取得したルート／Navigator の状態で安全に判定する。
  // await 中に別ルートが開いた／戻る操作が始まった場合は起動しない。
  if (!route.isActive || !route.isCurrent) {
    await session.restore();
    return;
  }
  try {
    await navigator.push<void>(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: 'video-fullscreen'),
        opaque: true,
        transitionDuration: const Duration(milliseconds: 150),
        reverseTransitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (_, _, _) =>
            FullscreenVideoPage(roomId: roomId, streamId: streamId),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  } finally {
    await session.restore();
  }
}
