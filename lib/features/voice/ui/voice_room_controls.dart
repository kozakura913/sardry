// 通話画面下部のコントロールバーと PTT ボタン。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../settings/settings_page.dart';
import '../broadcast_settings.dart';
import '../voice_error_format.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import '../whip/whip_providers.dart';
import 'screen_share_picker_dialog.dart';
import 'voice_stream_feedback.dart';

class Controls extends ConsumerStatefulWidget {
  const Controls({
    super.key,
    required this.room,
    required this.call,
    required this.joined,
  });
  final Room room;
  final VoiceCallState call;
  final bool joined;

  @override
  ConsumerState<Controls> createState() => ControlsState();
}

class ControlsState extends ConsumerState<Controls> {
  bool _joining = false;

  @override
  void didUpdateWidget(covariant Controls oldWidget) {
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
      setCameraEnabledWithFeedback(context, ref, !call.cameraEnabled);

  /// 画面共有ボタン。未共有ならピッカーを開いて開始し、共有中なら停止する。
  Future<void> _toggleScreenShare(VoiceCallState call) async {
    if (call.screenShareEnabled) {
      await stopScreenShareWithFeedback(context, ref);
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
      await startPreparedScreenShareWithFeedback(
        context,
        ref,
        result.prepared!,
      );
      return;
    }
    if (result.whip) {
      await startWhipScreenShareWithFeedback(context, ref);
      return;
    }
    await startScreenShareWithFeedback(context, ref, result.source!);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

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
            key: const Key('voiceRoomView.joinButton'),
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
                key: const Key('voiceRoomView.cameraButton'),
                icon: call.cameraEnabled
                    ? Icons.videocam
                    : Icons.videocam_off_outlined,
                tooltip: cameraTooltip,
                size: 48,
                iconSize: 22,
                background: call.cameraEnabled
                    ? colors.accentSurface
                    : colors.input,
                foreground: call.cameraEnabled
                    ? colors.accentText
                    : colors.text,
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
                key: const Key('voiceRoomView.screenShareButton'),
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
                    ? colors.accentSurface
                    : colors.input,
                foreground: call.screenShareEnabled
                    ? colors.accentText
                    : colors.text,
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
            onPressed: () => unawaited(
              openSettings(context, section: SettingsSection.voice),
            ),
          ),
          const SizedBox(width: 14),
          MvRoundButton(
            icon: Icons.call_end,
            tooltip: context.l10n.voiceDisconnect,
            size: 48,
            iconSize: 22,
            background: colors.danger,
            foreground: Theme.of(context).colorScheme.onError,
            onPressed: () => unawaited(c.leave()),
          ),
        ],
      ),
    );
  }
}

/// 画面上の PTT ボタン（押している間だけ送信）。
class PttButton extends ConsumerWidget {
  const PttButton({super.key, required this.pressed});
  final bool pressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    final c = ref.read(voiceControllerProvider);
    return Listener(
      onPointerDown: (_) => c.setPttPressed(true),
      onPointerUp: (_) => c.setPttPressed(false),
      onPointerCancel: (_) => c.setPttPressed(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        height: 56,
        decoration: BoxDecoration(
          gradient: pressed ? null : colors.accentGradient,
          color: pressed ? colors.accentText : null,
          borderRadius: MvRadius.brPill,
          boxShadow: pressed
              ? [
                  BoxShadow(
                    color: colors.accent.withValues(alpha: 0.4),
                    blurRadius: 18,
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.mic, color: colors.onAccent),
            const SizedBox(width: 8),
            Text(
              pressed
                  ? context.l10n.voicePttSending
                  : context.l10n.voicePttHoldToTalk,
              style: TextStyle(
                color: colors.onAccent,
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
