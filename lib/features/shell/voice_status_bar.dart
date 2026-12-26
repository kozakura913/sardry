// ルームサイドバー下部の通話ステータスカード。
// 自分の名前は出さず、接続状態・PTT・ミュート・設定・切断に専念する（自分のアイコンはスペースレール）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/client_manager.dart';
import '../settings/settings_page.dart';
import '../voice/audio_settings.dart';
import '../voice/ptt_service.dart';
import '../voice/voice_models.dart';
import '../voice/voice_providers.dart';

class VoiceStatusBar extends ConsumerWidget {
  const VoiceStatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final call =
        ref.watch(voiceCallStateProvider).value ?? const VoiceCallState();
    final settings =
        ref.watch(audioSettingsProvider).value ?? const AudioSettings();
    final controller = ref.read(voiceControllerProvider);
    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final l10n = context.l10n;
    final room = call.roomId == null
        ? null
        : client.getRoomById(RoomId(call.roomId!));

    final (statusText, statusColor) = switch (call.status) {
      VoiceConnectionStatus.connected => (
        l10n.shellVoiceConnected,
        colors.accentBright,
      ),
      VoiceConnectionStatus.connecting => (
        l10n.shellVoiceConnecting,
        colors.warning,
      ),
      VoiceConnectionStatus.reconnecting => (
        l10n.shellVoiceReconnecting,
        colors.warning,
      ),
      VoiceConnectionStatus.failed => (l10n.shellVoiceFailed, colors.danger),
      VoiceConnectionStatus.disconnected => (
        l10n.shellVoiceDisconnected,
        colors.textMuted,
      ),
    };
    final latency = call.latencyMs == null ? '' : ' ${call.latencyMs}ms';

    return MvCard(
      shadow: false,
      borderColor: colors.accent.withValues(alpha: 0.7),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: MvRadius.brSm,
                  onTap: room == null
                      ? null
                      : () => ref
                            .read(navProvider.notifier)
                            .openRoom(room.id, view: MainView.voice),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.signal_cellular_alt,
                            size: 15,
                            color: statusColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              statusText,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                            ),
                          ),
                          if (call.e2ee) ...[
                            const SizedBox(width: 6),
                            const MvTag('E2EE'),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        call.error ??
                            '${room?.getLocalizedDisplayname() ?? ''} ・ LiveKit$latency',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.dim,
                      ),
                    ],
                  ),
                ),
              ),
              MvRoundButton(
                icon: Icons.call_end,
                tooltip: l10n.shellVoiceDisconnect,
                background: colors.dangerSurface,
                foreground: colors.danger,
                onPressed: () => unawaited(controller.leave()),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: call.transmitting
                      ? colors.accentSurface
                      : colors.input,
                  borderRadius: MvRadius.brPill,
                  border: Border.all(
                    color: call.transmitting
                        ? colors.accentBright
                        : colors.border,
                  ),
                ),
                child: Text(
                  settings.inputMode == VoiceInputMode.pushToTalk
                      ? 'PTT: ${PttKeys.label(settings.pttKey)}'
                      : 'VAD',
                  style: text.handle.copyWith(
                    color: call.transmitting
                        ? colors.accentText
                        : colors.textMuted,
                    fontSize: 10.5,
                  ),
                ),
              ),
              const Spacer(),
              MvRoundButton(
                icon: call.selfMuted || call.selfDeafened
                    ? Icons.mic_off
                    : Icons.mic_none,
                tooltip: call.selfMuted || call.selfDeafened
                    ? l10n.shellVoiceUnmute
                    : l10n.shellVoiceMute,
                active: call.selfMuted || call.selfDeafened,
                size: 30,
                iconSize: 16,
                onPressed: () => unawaited(
                  controller.setMuted(!(call.selfMuted || call.selfDeafened)),
                ),
              ),
              const SizedBox(width: 6),
              MvRoundButton(
                icon: call.selfDeafened
                    ? Icons.headset_off
                    : Icons.headset_outlined,
                tooltip: call.selfDeafened
                    ? l10n.shellVoiceUndeafen
                    : l10n.shellVoiceDeafen,
                active: call.selfDeafened,
                size: 30,
                iconSize: 16,
                onPressed: () =>
                    unawaited(controller.setDeafened(!call.selfDeafened)),
              ),
              const SizedBox(width: 6),
              MvRoundButton(
                icon: Icons.settings_outlined,
                tooltip: l10n.shellVoiceSettings,
                size: 30,
                iconSize: 16,
                onPressed: () => unawaited(
                  openSettings(context, section: SettingsSection.voice),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
