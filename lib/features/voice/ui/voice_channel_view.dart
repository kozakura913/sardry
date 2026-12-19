// ボイスチャンネルの画面（参加者のアバターグリッド・ビデオ配信視聴・通話コントロール）。
// 映像は受信視聴に加え、Android / iOS では自分のカメラを、Linux / Windows では
// 画面共有を LiveKit へ配信できる。

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../../app/l10n.dart';
import '../../../app/navigation.dart';
import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../core/client_manager.dart';
import '../../chat/unread_badges.dart';
import '../audio_settings.dart';
import '../broadcast_settings.dart';
import '../voice_controller.dart';
import '../voice_error_format.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import '../whip/whip_providers.dart';
import 'fullscreen_video_view.dart';
import 'participant_tile.dart';
import 'screen_share_picker_dialog.dart';
import 'video_stream_tile.dart';
import 'video_view_helpers.dart';
import 'voice_settings_page.dart';
import 'zoomable_video_viewport.dart';

class VoiceChannelView extends ConsumerWidget {
  const VoiceChannelView({
    super.key,
    required this.roomId,
    this.onOpenDrawer,
    this.onOpenMembers,
  });
  final String roomId;
  final VoidCallback? onOpenDrawer;
  final VoidCallback? onOpenMembers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(clientProvider);
    final room = client.getRoomById(RoomId(roomId));
    if (room == null) return const SizedBox.shrink();
    final call =
        ref.watch(voiceCallStateProvider).value ?? const VoiceCallState();
    final participants =
        ref.watch(roomVoiceParticipantsProvider(roomId)).value ?? const [];
    final joined = call.roomId == roomId && call.isActive;
    final compact = isCompactLayout(context);
    final audioSettings =
        ref.watch(audioSettingsProvider).value ?? const AudioSettings();
    final broadcastSettings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    final ptt = audioSettings.inputMode == VoiceInputMode.pushToTalk;
    final l10n = context.l10n;

    final streams = joined ? call.videoStreams : const <VoiceVideoStream>[];
    final focusedStream = joined && call.focusedStreamId != null
        ? streams.where((s) => s.streamId == call.focusedStreamId).firstOrNull
        : null;

    final statusLine = joined
        ? [
            switch (call.status) {
              VoiceConnectionStatus.connected => l10n.voiceStatusConnected,
              VoiceConnectionStatus.reconnecting =>
                l10n.voiceStatusReconnecting,
              _ => l10n.voiceStatusConnecting,
            },
            if (call.e2ee) 'E2EE',
            l10n.voiceParticipantCount(participants.length),
            if (streams.isNotEmpty) l10n.voiceStreamCount(streams.length),
          ].join(' ・ ')
        : participants.isEmpty
        ? l10n.voiceNoParticipants
        : l10n.voiceParticipantsActive(participants.length);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 60,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                if (onOpenDrawer != null)
                  IconButton(
                    onPressed: onOpenDrawer,
                    icon: const Icon(Icons.menu),
                  ),
                const Icon(Icons.volume_up, color: MvColors.accentBright),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.getLocalizedDisplayname(),
                        overflow: TextOverflow.ellipsis,
                        style: MvText.header.copyWith(fontSize: 16),
                      ),
                      Text(
                        statusLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MvText.dim.copyWith(
                          color: joined
                              ? MvColors.accentText
                              : MvColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _VoiceChatButton(room: room, compact: compact),
                if (onOpenMembers != null) ...[
                  const SizedBox(width: 6),
                  MvRoundButton(
                    icon: Icons.group_outlined,
                    tooltip: l10n.voiceMembers,
                    onPressed: onOpenMembers,
                  ),
                ],
              ],
            ),
          ),
        ),
        const Divider(),
        if (call.error != null && call.roomId == roomId)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              color: MvColors.dangerSurface,
              borderRadius: MvRadius.brLg,
            ),
            child: Text(call.error!, style: const TextStyle(fontSize: 12.5)),
          ),
        Expanded(
          child: participants.isEmpty && !joined
              ? const _EmptyCall()
              : streams.isEmpty
              ? _ParticipantGrid(
                  participants: participants,
                  compact: compact,
                  enableAudioMenu: joined,
                )
              : focusedStream != null
              ? _FocusedStreamLayout(
                  roomId: roomId,
                  focused: focusedStream,
                  otherStreams: [
                    for (final s in streams)
                      if (s.streamId != focusedStream.streamId) s,
                  ],
                  watchedStreamIds: call.watchedStreamIds,
                  participants: participants,
                  broadcastSettings: broadcastSettings,
                  status: call.status,
                  cameraBusy: call.cameraBusy,
                  compact: compact,
                )
              : _StreamSelectorLayout(
                  roomId: roomId,
                  streams: streams,
                  watchedStreamIds: call.watchedStreamIds,
                  participants: participants,
                  broadcastSettings: broadcastSettings,
                  status: call.status,
                  cameraBusy: call.cameraBusy,
                  compact: compact,
                ),
        ),
        _Controls(room: room, call: call, joined: joined),
        if (joined && ptt && (compact || Platform.isAndroid))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: _PttButton(pressed: call.pttPressed),
          ),
      ],
    );
  }
}

/// ローカルカメラの向きを切り替えられる状態か。
///
/// 再接続中（コントローラ側が no-op になる）や切替処理中、片方のカメラが
/// 無効なときは切替ボタンを出さない。ローカル画面共有には向きが無いので出さない。
bool _canSwitchLocalCamera(
  VoiceVideoStream stream,
  VoiceConnectionStatus status,
  BroadcastSettings broadcastSettings,
  bool busy,
) =>
    stream.isLocal &&
    stream.source == VoiceVideoSource.camera &&
    status == VoiceConnectionStatus.connected &&
    broadcastSettings.canSwitchCamera &&
    !busy;

/// カメラ切替の確認ダイアログを出し、了承されたときだけ実際に切り替える。
///
/// 誤操作で配信映像が切り替わらないよう、現在の向きと切替先を本文で明示する。
Future<void> _confirmAndSwitchCamera(
  BuildContext context,
  WidgetRef ref,
  VoiceVideoStream stream,
) async {
  final l10n = context.l10n;
  final toFront = stream.cameraFacing == VoiceCameraFacing.back;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.voiceCameraSwitchConfirmTitle),
      content: Text(
        toFront
            ? l10n.voiceCameraSwitchConfirmToFront
            : l10n.voiceCameraSwitchConfirmToBack,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.voiceCameraSwitchConfirmAction),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    await ref.read(voiceControllerProvider).switchCamera();
  } on Object catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(formatVoiceError(e, context.l10n))));
  }
}

/// カメラの ON/OFF を実行し、失敗時は SnackBar で理由を表示する。
///
/// 下部バーのカメラボタンとローカル配信タイルの停止（×）で共通に使う。
Future<void> _setCameraEnabledWithFeedback(
  BuildContext context,
  WidgetRef ref,
  bool enabled,
) async {
  try {
    await ref.read(voiceControllerProvider).setCameraEnabled(enabled);
  } on Object catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(formatVoiceError(e, context.l10n))));
  }
}

/// 画面共有の失敗を SnackBar で表示する。
///
/// ピッカーやキャプチャをユーザー自身が取り消した [VoiceScreenShareErrorCode.cancelled]
/// は意図した操作なので何も表示しない（キャンセルは静かに扱う）。
void _showScreenShareError(BuildContext context, Object error) {
  if (error is VoiceScreenShareException &&
      error.code == VoiceScreenShareErrorCode.cancelled) {
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(formatVoiceError(error, context.l10n))),
  );
}

/// 選択した共有元で画面共有を開始し、失敗時は SnackBar で理由を表示する。
Future<void> _startScreenShareWithFeedback(
  BuildContext context,
  WidgetRef ref,
  VoiceScreenShareSource source,
) async {
  try {
    await ref
        .read(voiceControllerProvider)
        .startScreenShare(sourceId: source.id, sourceName: source.name);
  } on Object catch (e) {
    if (!context.mounted) return;
    _showScreenShareError(context, e);
  }
}

/// 事前取得済みの画面共有（Wayland）を公開し、失敗時は SnackBar で理由を表示する。
Future<void> _startPreparedScreenShareWithFeedback(
  BuildContext context,
  WidgetRef ref,
  PreparedScreenShare prepared,
) async {
  try {
    await ref.read(voiceControllerProvider).startPreparedScreenShare(prepared);
  } on Object catch (e) {
    if (!context.mounted) return;
    _showScreenShareError(context, e);
  }
}

/// WHIP（OBS 入力）の画面共有を開始し、失敗時は SnackBar で理由を表示する。
Future<void> _startWhipScreenShareWithFeedback(
  BuildContext context,
  WidgetRef ref,
) async {
  try {
    await ref
        .read(whipRuntimeProvider.notifier)
        .startShare(
          ref.read(voiceControllerProvider),
          sourceName: context.l10n.voiceWhipTab,
        );
  } on Object catch (e) {
    if (!context.mounted) return;
    _showScreenShareError(context, e);
  }
}

/// 画面共有を停止し、失敗時は SnackBar で理由を表示する。
Future<void> _stopScreenShareWithFeedback(
  BuildContext context,
  WidgetRef ref,
) async {
  try {
    await ref.read(voiceControllerProvider).stopScreenShare();
  } on Object catch (e) {
    if (!context.mounted) return;
    _showScreenShareError(context, e);
  }
}

/// ローカル配信タイルの停止（×）を、配信種別に応じた停止処理へ振り分ける。
///
/// カメラはカメラ配信の停止、画面共有は画面共有の停止でなければ止まらない。
Future<void> _stopLocalStreamWithFeedback(
  BuildContext context,
  WidgetRef ref,
  VoiceVideoStream stream,
) async {
  switch (stream.source) {
    case VoiceVideoSource.camera:
      await _setCameraEnabledWithFeedback(context, ref, false);
    case VoiceVideoSource.screenShare:
      await _stopScreenShareWithFeedback(context, ref);
  }
}

class _ParticipantGrid extends StatelessWidget {
  const _ParticipantGrid({
    required this.participants,
    required this.compact,
    this.enableAudioMenu = true,
  });
  final List<VoiceParticipant> participants;
  final bool compact;
  final bool enableAudioMenu;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = compact ? 2 : (c.maxWidth / 220).floor().clamp(2, 5);
      return GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: compact ? 1.0 : 1.15,
        ),
        itemCount: participants.length,
        itemBuilder: (_, i) => ParticipantTile(
          key: ValueKey(participants[i].key),
          participant: participants[i],
          compact: compact,
          enableAudioMenu: enableAudioMenu,
        ),
      );
    },
  );
}

/// 状態 A: 配信はあるがメイン未拡大（小画面で個別視聴／タップで拡大できる画面）。
class _StreamSelectorLayout extends ConsumerWidget {
  const _StreamSelectorLayout({
    required this.roomId,
    required this.streams,
    required this.watchedStreamIds,
    required this.participants,
    required this.broadcastSettings,
    required this.status,
    required this.cameraBusy,
    required this.compact,
  });

  final String roomId;
  final List<VoiceVideoStream> streams;
  final Set<String> watchedStreamIds;
  final List<VoiceParticipant> participants;
  final BroadcastSettings broadcastSettings;
  final VoiceConnectionStatus status;
  final bool cameraBusy;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(voiceControllerProvider);
    final tileWidth = compact ? 240.0 : 300.0;
    final tileHeight = compact ? 148.0 : 182.0;

    void openFullscreen(VoiceVideoStream stream) {
      controller.setFocusedStream(stream.streamId);
      unawaited(
        openFullscreenVideo(context, roomId: roomId, streamId: stream.streamId),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              context.l10n.voiceStreamsTitle(streams.length),
              style: MvText.user.copyWith(color: MvColors.textSoft),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: tileHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: streams.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final s = streams[i];
                final watched = watchedStreamIds.contains(s.streamId);
                final isLocal = s.isLocal;
                final canSwitch = _canSwitchLocalCamera(
                  s,
                  status,
                  broadcastSettings,
                  cameraBusy,
                );
                return SizedBox(
                  width: tileWidth,
                  child: VideoStreamTile(
                    key: ValueKey(s.streamId),
                    stream: s,
                    compact: compact,
                    videoBuilder: watched
                        ? (_) => buildLivekitVideo(controller, s)
                        : null,
                    onSelect: watched
                        ? () => controller.setFocusedStream(s.streamId)
                        : () => controller.watchStream(s.streamId),
                    onFullscreen: () => openFullscreen(s),
                    onSwitchCamera: canSwitch
                        ? () => unawaited(
                            _confirmAndSwitchCamera(context, ref, s),
                          )
                        : null,
                    onToggleAudioMute: watched && s.hasAudio
                        ? () => unawaited(
                            controller.setStreamAudioMuted(
                              s.streamId,
                              !s.isAudioMuted,
                            ),
                          )
                        : null,
                    onStopWatching: isLocal
                        ? () => unawaited(
                            _stopLocalStreamWithFeedback(context, ref, s),
                          )
                        : watched
                        ? () => controller.unwatchStream(s.streamId)
                        : null,
                    onOpenAudioMenu: isLocal
                        ? null
                        : (pos) => unawaited(
                            openStreamAudioMenu(
                              context,
                              controller,
                              s,
                              pos,
                              onFullscreenChanged: (value) {
                                if (value) openFullscreen(s);
                              },
                            ),
                          ),
                  ),
                );
              },
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
            child: Text(
              context.l10n.voiceParticipantsTitle(participants.length),
              style: MvText.user.copyWith(color: MvColors.textSoft),
            ),
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final cols = compact
                ? 2
                : (constraints.crossAxisExtent / 220).floor().clamp(2, 5);
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverGrid(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => ParticipantTile(
                    key: ValueKey(participants[i].key),
                    participant: participants[i],
                    compact: compact,
                  ),
                  childCount: participants.length,
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: compact ? 1.0 : 1.15,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// 状態 B: 選択中の配信をメインステージで大きく表示し、未選択の他配信を下部に小画面表示する。
class _FocusedStreamLayout extends ConsumerStatefulWidget {
  const _FocusedStreamLayout({
    required this.roomId,
    required this.focused,
    required this.otherStreams,
    required this.watchedStreamIds,
    required this.participants,
    required this.broadcastSettings,
    required this.status,
    required this.cameraBusy,
    required this.compact,
  });

  final String roomId;
  final VoiceVideoStream focused;
  final List<VoiceVideoStream> otherStreams;
  final Set<String> watchedStreamIds;
  final List<VoiceParticipant> participants;
  final BroadcastSettings broadcastSettings;
  final VoiceConnectionStatus status;
  final bool cameraBusy;
  final bool compact;

  @override
  ConsumerState<_FocusedStreamLayout> createState() =>
      _FocusedStreamLayoutState();
}

class _FocusedStreamLayoutState extends ConsumerState<_FocusedStreamLayout> {
  final _viewportKey = GlobalKey<ZoomableVideoViewportState>();
  double _zoom = kMinVideoZoom;

  @override
  void didUpdateWidget(covariant _FocusedStreamLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focused.streamId != widget.focused.streamId) {
      _zoom = kMinVideoZoom;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(voiceControllerProvider);
    final focused = widget.focused;
    final zoomed = _zoom > kMinVideoZoom + 0.01;
    final stripHeight = widget.compact ? 104.0 : 120.0;
    final smallStreamWidth = widget.compact ? 172.0 : 204.0;
    final participantWidth = widget.compact ? 100.0 : 114.0;

    void openFullscreen(VoiceVideoStream stream) {
      controller.setFocusedStream(stream.streamId);
      unawaited(
        openFullscreenVideo(
          context,
          roomId: widget.roomId,
          streamId: stream.streamId,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: MvRadius.brXl,
                border: Border.all(
                  color: MvColors.accent.withValues(alpha: 0.75),
                  width: 1.5,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    onSecondaryTapDown: focused.isLocal
                        ? null
                        : (d) => unawaited(
                            openStreamAudioMenu(
                              context,
                              controller,
                              focused,
                              d.globalPosition,
                              onFullscreenChanged: (value) {
                                if (value) openFullscreen(focused);
                              },
                            ),
                          ),
                    onLongPressStart: focused.isLocal
                        ? null
                        : (d) => unawaited(
                            openStreamAudioMenu(
                              context,
                              controller,
                              focused,
                              d.globalPosition,
                              onFullscreenChanged: (value) {
                                if (value) openFullscreen(focused);
                              },
                            ),
                          ),
                    child: ZoomableVideoViewport(
                      key: _viewportKey,
                      streamKey: focused.streamId,
                      onZoomChanged: (z) => setState(() => _zoom = z),
                      onDoubleTap: () => openFullscreen(focused),
                      child: buildLivekitVideo(controller, focused),
                    ),
                  ),
                  // 上部オーバーレイ: 左（種別・配信者名）と右（ズームリセット・配信ミュート・フルスクリーン・閉じる）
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
                                padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
                                decoration: BoxDecoration(
                                  color: MvColors.background.withValues(
                                    alpha: 0.86,
                                  ),
                                  borderRadius: MvRadius.brPill,
                                  border: Border.all(color: MvColors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: const BoxDecoration(
                                        color: MvColors.accentSurface,
                                        borderRadius: MvRadius.brPill,
                                      ),
                                      child: Text(
                                        focused.sourceLabel(context.l10n),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: MvColors.accentText,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        focused.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: MvText.user,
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
                          Tooltip(
                            message: context.l10n.voiceZoomReset,
                            child: Material(
                              color: MvColors.accentSurface,
                              shape: const StadiumBorder(
                                side: BorderSide(color: MvColors.accentBright),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () =>
                                    _viewportKey.currentState?.resetZoom(),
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
                                        style: MvText.code.copyWith(
                                          color: MvColors.accentText,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.refresh,
                                        size: 14,
                                        color: MvColors.accentText,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (focused.hasAudio) ...[
                          StreamAudioMuteButton(
                            muted: focused.isAudioMuted,
                            onPressed: () => unawaited(
                              controller.setStreamAudioMuted(
                                focused.streamId,
                                !focused.isAudioMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (_canSwitchLocalCamera(
                          focused,
                          widget.status,
                          widget.broadcastSettings,
                          widget.cameraBusy,
                        )) ...[
                          StreamCameraSwitchButton(
                            key: const Key(
                              'voiceChannelView.switchCameraButton',
                            ),
                            onPressed: () => unawaited(
                              _confirmAndSwitchCamera(context, ref, focused),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        StreamFullscreenButton(
                          onPressed: () => openFullscreen(focused),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: context.l10n.voiceCloseFocusedStream,
                          child: Material(
                            color: MvColors.background.withValues(alpha: 0.86),
                            shape: const CircleBorder(
                              side: BorderSide(color: MvColors.borderStrong),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => controller.setFocusedStream(null),
                              child: const SizedBox(
                                width: 36,
                                height: 36,
                                child: Icon(
                                  Icons.close,
                                  size: 18,
                                  color: MvColors.text,
                                ),
                              ),
                            ),
                          ),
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
                              color: MvColors.background.withValues(
                                alpha: 0.74,
                              ),
                              borderRadius: MvRadius.brPill,
                            ),
                            child: Text(
                              context.l10n.voiceZoomHint,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MvText.dim,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // 下部ストリップ: 未選択の他配信（小画面）＋参加者コンパクトタイル
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Text(
            widget.otherStreams.isNotEmpty
                ? context.l10n.voiceOthersAndParticipants(
                    widget.otherStreams.length,
                    widget.participants.length,
                  )
                : context.l10n.voiceParticipantsTitle(
                    widget.participants.length,
                  ),
            style: MvText.dim.copyWith(color: MvColors.textSoft),
          ),
        ),
        SizedBox(
          height: stripHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            itemCount: widget.otherStreams.length + widget.participants.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              if (index < widget.otherStreams.length) {
                final s = widget.otherStreams[index];
                final watched = widget.watchedStreamIds.contains(s.streamId);
                final isLocal = s.isLocal;
                final canSwitch = _canSwitchLocalCamera(
                  s,
                  widget.status,
                  widget.broadcastSettings,
                  widget.cameraBusy,
                );
                return SizedBox(
                  width: smallStreamWidth,
                  child: VideoStreamTile(
                    key: ValueKey('small:${s.streamId}'),
                    stream: s,
                    compact: true,
                    videoBuilder: watched
                        ? (_) => buildLivekitVideo(controller, s)
                        : null,
                    onSelect: watched
                        ? () => controller.setFocusedStream(s.streamId)
                        : () => controller.watchStream(s.streamId),
                    onSwitchCamera: canSwitch
                        ? () => unawaited(
                            _confirmAndSwitchCamera(context, ref, s),
                          )
                        : null,
                    onToggleAudioMute: watched && s.hasAudio
                        ? () => unawaited(
                            controller.setStreamAudioMuted(
                              s.streamId,
                              !s.isAudioMuted,
                            ),
                          )
                        : null,
                    onStopWatching: isLocal
                        ? () => unawaited(
                            _stopLocalStreamWithFeedback(context, ref, s),
                          )
                        : watched
                        ? () => controller.unwatchStream(s.streamId)
                        : null,
                    onOpenAudioMenu: isLocal
                        ? null
                        : (pos) => unawaited(
                            openStreamAudioMenu(
                              context,
                              controller,
                              s,
                              pos,
                              onFullscreenChanged: (value) {
                                if (value) openFullscreen(s);
                              },
                            ),
                          ),
                  ),
                );
              }
              final p = widget.participants[index - widget.otherStreams.length];
              return SizedBox(
                width: participantWidth,
                child: ParticipantTile(
                  key: ValueKey('strip:${p.key}'),
                  participant: p,
                  compact: true,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _VoiceChatButton extends ConsumerWidget {
  const _VoiceChatButton({required this.room, required this.compact});
  final Room room;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 未読ドットだけリアルタイム更新するため、この小ウィジェット内で syncTick を監視する。
    ref.watch(syncTickProvider);
    final sidePaneOpen =
        !compact && ref.watch(navProvider.select((s) => s.showVoiceChatPane));
    final hasUnread = !sidePaneOpen && unreadOf(room).unread;
    final tooltip = compact
        ? context.l10n.voiceChatTooltip
        : sidePaneOpen
        ? context.l10n.voiceChatSidePaneClose
        : context.l10n.voiceChatSidePaneOpen;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Tooltip(
          message: tooltip,
          child: Material(
            color: sidePaneOpen ? MvColors.accentSurface : MvColors.input,
            shape: CircleBorder(
              side: BorderSide(
                color: sidePaneOpen
                    ? MvColors.accentBright
                    : Colors.transparent,
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                final n = ref.read(navProvider.notifier);
                if (compact) {
                  n.setMainView(MainView.chat);
                } else {
                  n.toggleVoiceChatPane();
                }
              },
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  Icons.chat_bubble_outline,
                  size: 18,
                  color: sidePaneOpen ? MvColors.accentBright : MvColors.text,
                ),
              ),
            ),
          ),
        ),
        if (hasUnread)
          Positioned(
            right: 1,
            top: 1,
            child: IgnorePointer(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: MvColors.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: MvColors.card, width: 1.5),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _EmptyCall extends StatelessWidget {
  const _EmptyCall();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: MvCard(
        shadow: false,
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.headset_mic_outlined,
              size: 44,
              color: MvColors.accentBright,
            ),
            const SizedBox(height: 12),
            Text(
              context.l10n.voiceEmptyTitle,
              style: MvText.header,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              context.l10n.voiceEmptyBody,
              style: MvText.dim,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}

class _Controls extends ConsumerStatefulWidget {
  const _Controls({
    required this.room,
    required this.call,
    required this.joined,
  });
  final Room room;
  final VoiceCallState call;
  final bool joined;

  @override
  ConsumerState<_Controls> createState() => _ControlsState();
}

class _ControlsState extends ConsumerState<_Controls> {
  bool _joining = false;

  @override
  void didUpdateWidget(covariant _Controls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room.id != widget.room.id || widget.joined) {
      _joining = false;
    }
  }

  Future<void> _handleJoin() async {
    if (_joining) return;
    setState(() => _joining = true);
    try {
      await ref.read(voiceControllerProvider).join(widget.room);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _toggleCamera(VoiceCallState call) =>
      _setCameraEnabledWithFeedback(context, ref, !call.cameraEnabled);

  /// 画面共有ボタン。未共有ならピッカーを開いて開始し、共有中なら停止する。
  Future<void> _toggleScreenShare(VoiceCallState call) async {
    if (call.screenShareEnabled) {
      await _stopScreenShareWithFeedback(context, ref);
      return;
    }
    // ダイアログ表示中にこの State が破棄されても事前取得済みトラックを確実に
    // 解放できるよう、await より前に controller を取り出しておく。
    final controller = ref.read(voiceControllerProvider);
    final result = await showScreenSharePickerDialog(context);
    // キャンセル（null）は何も通知せず閉じる。
    if (result == null) return;
    if (!mounted) {
      if (result.prepared != null) {
        unawaited(controller.discardPreparedScreenShare(result.prepared!));
      }
      return;
    }
    // ピッカーを開いている間に切断・再接続・別ルーム移動が起きていることがある。
    // build 時の call ではなく現在の状態を見て、このルームで開始できないなら理由を通知する
    // （コントローラ側は未接続で静かに return するため、何も出ないままになる）。
    final currentCall = controller.state;
    if (currentCall.status != VoiceConnectionStatus.connected ||
        currentCall.roomId != widget.room.id) {
      if (result.prepared != null) {
        unawaited(controller.discardPreparedScreenShare(result.prepared!));
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.voiceScreenShareNotConnected)),
      );
      return;
    }
    if (result.prepared != null) {
      await _startPreparedScreenShareWithFeedback(
        context,
        ref,
        result.prepared!,
      );
      return;
    }
    if (result.whip) {
      await _startWhipScreenShareWithFeedback(context, ref);
      return;
    }
    await _startScreenShareWithFeedback(context, ref, result.source!);
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.read(voiceControllerProvider);
    final call = widget.call;
    // WHIP セッションが共有中に終わった (OBS の停止・切断など) とき、
    // ピッカーが閉じていても理由を SnackBar で出す。
    ref.listen(whipRuntimeProvider, (prev, next) {
      if (next.endedSeq == (prev?.endedSeq ?? 0)) return;
      final reason = next.endedReason;
      if (reason == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatVoiceError(reason, context.l10n))),
      );
    });
    if (!widget.joined) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 18, top: 6),
        child: Center(
          child: FilledButton.icon(
            key: const Key('voiceChannelView.joinButton'),
            onPressed: _joining ? null : () => unawaited(_handleJoin()),
            icon: const Icon(Icons.call),
            label: Text(
              call.isActive
                  ? context.l10n.voiceMoveToCall
                  : context.l10n.voiceJoinCall,
            ),
          ),
        ),
      );
    }
    final broadcastSettings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    final cameraUiSupported = ref.watch(voiceCameraUiSupportedProvider);
    final cameraUnavailable =
        !call.cameraEnabled && !broadcastSettings.anyCameraEnabled;
    final cameraDisabled =
        cameraUnavailable ||
        call.cameraBusy ||
        (!call.cameraEnabled && call.status != VoiceConnectionStatus.connected);
    final cameraTooltip = cameraUnavailable
        ? context.l10n.voiceCameraDisabledTooltip
        : call.cameraEnabled
        ? context.l10n.voiceCameraStop
        : context.l10n.voiceCameraStart;
    final screenShareUiSupported = ref.watch(
      voiceScreenShareUiSupportedProvider,
    );
    // 未接続（再接続中を含む）では開始できないが、共有中の停止はいつでもできる。
    final screenShareDisabled =
        call.screenShareBusy ||
        (!call.screenShareEnabled &&
            call.status != VoiceConnectionStatus.connected);
    final effectiveMuted = call.selfMuted || call.selfDeafened;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18, top: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          MvRoundButton(
            icon: effectiveMuted ? Icons.mic_off : Icons.mic_none,
            tooltip: effectiveMuted
                ? context.l10n.voiceUnmute
                : context.l10n.voiceMute,
            active: effectiveMuted,
            size: 48,
            iconSize: 22,
            onPressed: () => unawaited(c.setMuted(!effectiveMuted)),
          ),
          const SizedBox(width: 14),
          MvRoundButton(
            icon: call.selfDeafened
                ? Icons.headset_off
                : Icons.headset_outlined,
            tooltip: call.selfDeafened
                ? context.l10n.voiceUndeafen
                : context.l10n.voiceDeafen,
            active: call.selfDeafened,
            size: 48,
            iconSize: 22,
            onPressed: () => unawaited(c.setDeafened(!call.selfDeafened)),
          ),
          // カメラは下部バーでは ON/OFF のみ。向きの切替は配信カードから行う（誤タップ防止）。
          if (cameraUiSupported) ...[
            const SizedBox(width: 14),
            Opacity(
              opacity: cameraDisabled ? 0.4 : 1,
              child: MvRoundButton(
                key: const Key('voiceChannelView.cameraButton'),
                icon: call.cameraEnabled
                    ? Icons.videocam
                    : Icons.videocam_off_outlined,
                tooltip: cameraTooltip,
                size: 48,
                iconSize: 22,
                background: call.cameraEnabled
                    ? MvColors.accentSurface
                    : MvColors.input,
                foreground: call.cameraEnabled
                    ? MvColors.accentText
                    : MvColors.text,
                onPressed: cameraDisabled
                    ? null
                    : () => unawaited(_toggleCamera(call)),
              ),
            ),
          ],
          // 画面共有はデスクトップ専用（Linux / Windows）。共有中は停止、
          // 未共有ならピッカーを開いて開始する。
          if (screenShareUiSupported) ...[
            const SizedBox(width: 14),
            Opacity(
              opacity: screenShareDisabled ? 0.4 : 1,
              child: MvRoundButton(
                key: const Key('voiceChannelView.screenShareButton'),
                icon: call.screenShareEnabled
                    ? Icons.stop_screen_share_outlined
                    : Icons.screen_share_outlined,
                tooltip: call.screenShareEnabled
                    ? (call.screenShareSourceName != null &&
                              call.screenShareSourceName!.isNotEmpty
                          ? context.l10n.voiceScreenShareStopWithSource(
                              call.screenShareSourceName!,
                            )
                          : context.l10n.voiceScreenShareStop)
                    : context.l10n.voiceScreenShareStart,
                size: 48,
                iconSize: 22,
                background: call.screenShareEnabled
                    ? MvColors.accentSurface
                    : MvColors.input,
                foreground: call.screenShareEnabled
                    ? MvColors.accentText
                    : MvColors.text,
                onPressed: screenShareDisabled
                    ? null
                    : () => unawaited(_toggleScreenShare(call)),
              ),
            ),
          ],
          const SizedBox(width: 14),
          MvRoundButton(
            icon: Icons.settings_outlined,
            tooltip: context.l10n.voiceSettings,
            size: 48,
            iconSize: 22,
            onPressed: () => unawaited(openVoiceSettings(context)),
          ),
          const SizedBox(width: 14),
          MvRoundButton(
            icon: Icons.call_end,
            tooltip: context.l10n.voiceDisconnect,
            size: 48,
            iconSize: 22,
            background: MvColors.danger,
            foreground: Colors.white,
            onPressed: () => unawaited(c.leave()),
          ),
        ],
      ),
    );
  }
}

/// 画面上の PTT ボタン（押している間だけ送信）。
class _PttButton extends ConsumerWidget {
  const _PttButton({required this.pressed});
  final bool pressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(voiceControllerProvider);
    return Listener(
      onPointerDown: (_) => c.setPttPressed(true),
      onPointerUp: (_) => c.setPttPressed(false),
      onPointerCancel: (_) => c.setPttPressed(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        height: 56,
        decoration: BoxDecoration(
          gradient: pressed ? null : MvColors.accentGradient,
          color: pressed ? MvColors.accentText : null,
          borderRadius: MvRadius.brPill,
          boxShadow: pressed
              ? const [BoxShadow(color: Color(0x6686B300), blurRadius: 18)]
              : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.mic, color: MvColors.onAccent),
            const SizedBox(width: 8),
            Text(
              pressed
                  ? context.l10n.voicePttSending
                  : context.l10n.voicePttHoldToTalk,
              style: const TextStyle(
                color: MvColors.onAccent,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
