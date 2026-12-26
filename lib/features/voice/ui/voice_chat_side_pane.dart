// ボイス通話画面の右側に表示するチャットサイドペイン（幅のドラッグ調整・スレッド対応）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/navigation.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../chat/thread_panel.dart';
import '../../chat/timeline_view.dart';

/// サイドペイン左端のドラッグリサイズハンドルの幅。
const double kVoiceChatResizeHandleWidth = MvSize.gap;

/// デスクトップのボイス通話画面右側に表示するチャットサイドペイン。
///
/// 左端のドラッグハンドルで幅を調整できる。サイドペイン内でスレッドを開いた場合は
/// [ThreadPanel] へ切り替わり、「チャットに戻る」で元のタイムラインに戻せる。
class VoiceChatSidePane extends ConsumerStatefulWidget {
  const VoiceChatSidePane({
    super.key,
    required this.roomId,
    required this.maxAvailableWidth,
  });

  final String roomId;

  /// メイン通話領域の最小幅を確保した上での、サイドペインに割り当て可能な最大幅。
  final double maxAvailableWidth;

  @override
  ConsumerState<VoiceChatSidePane> createState() => _VoiceChatSidePaneState();
}

class _VoiceChatSidePaneState extends ConsumerState<VoiceChatSidePane> {
  bool _hoveringHandle = false;
  bool _dragging = false;

  /// ドラッグ中の一時幅（毎フレームでシェル全体を再ビルドしないようにローカル保持する）。
  double? _dragWidth;

  void _commitDragWidth() {
    final committed = _dragWidth;
    setState(() {
      _dragging = false;
      _dragWidth = null;
    });
    if (committed != null) {
      ref.read(navProvider.notifier).setVoiceChatPaneWidth(committed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final storedWidth = ref.watch(
      navProvider.select((s) => s.voiceChatPaneWidth),
    );
    final threadRootId = ref.watch(navProvider.select((s) => s.threadRootId));
    final width = clampVoiceChatPaneWidth(
      _dragWidth ?? storedWidth,
      maxAvailable: widget.maxAvailableWidth,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ドラッグリサイズハンドル
        MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          onEnter: (_) => setState(() => _hoveringHandle = true),
          onExit: (_) => setState(() => _hoveringHandle = false),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) {
              setState(() {
                _dragging = true;
                _dragWidth = width;
              });
            },
            onHorizontalDragUpdate: (d) {
              final base = _dragWidth ?? width;
              // 左方向へのドラッグ（delta.dx < 0）でサイドペインを広げる。
              final next = clampVoiceChatPaneWidth(
                base - d.delta.dx,
                maxAvailable: widget.maxAvailableWidth,
              );
              setState(() => _dragWidth = next);
            },
            onHorizontalDragEnd: (_) => _commitDragWidth(),
            onHorizontalDragCancel: _commitDragWidth,
            child: SizedBox(
              width: kVoiceChatResizeHandleWidth,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: _dragging || _hoveringHandle ? 4 : 2,
                  height: _dragging || _hoveringHandle ? 120 : 48,
                  decoration: BoxDecoration(
                    color: _dragging
                        ? colors.accentBright
                        : _hoveringHandle
                        ? colors.borderStrong
                        : colors.border,
                    borderRadius: MvRadius.brPill,
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          width: width,
          child: MvCard(
            shadow: false,
            child: threadRootId != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 56,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            children: [
                              MvRoundButton(
                                icon: Icons.arrow_back,
                                tooltip: context.l10n.voiceBackToChat,
                                size: 32,
                                iconSize: 16,
                                onPressed: () => ref
                                    .read(navProvider.notifier)
                                    .closeThread(),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.forum_outlined,
                                size: 18,
                                color: colors.info,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  context.l10n.chatThreads,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.header,
                                ),
                              ),
                              MvRoundButton(
                                icon: Icons.close,
                                tooltip: context.l10n.voiceChatSidePaneClose,
                                size: 32,
                                iconSize: 16,
                                onPressed: () => ref
                                    .read(navProvider.notifier)
                                    .setVoiceChatPane(false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(),
                      Expanded(
                        child: ThreadPanel(
                          key: ValueKey('voice-thread:$threadRootId'),
                          roomId: widget.roomId,
                          rootId: threadRootId,
                          showHeader: false,
                        ),
                      ),
                    ],
                  )
                : ChatView(
                    key: ValueKey('voice-chat:${widget.roomId}'),
                    roomId: widget.roomId,
                    sidePane: true,
                    onExpandFromSidePane: () => ref
                        .read(navProvider.notifier)
                        .setMainView(MainView.chat),
                    onCloseSidePane: () =>
                        ref.read(navProvider.notifier).setVoiceChatPane(false),
                  ),
          ),
        ),
      ],
    );
  }
}
