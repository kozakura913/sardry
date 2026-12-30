// 画面共有ピッカーの「OBS (WHIP)」タブ。
//
// 受信・配信のカウンタは設定画面の統計カテゴリへ移動した。ここには
// サーバー状態、待受けアドレスのチェックボックス、プレビュー、
// セッション状態だけを表示する。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../voice_error_format.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import 'whip_allow_remote_checkbox.dart';
import 'whip_preview_view.dart';

/// WHIP タブ本文。ピッカーから呼ばれる。
class ScreenShareWhipTab extends ConsumerWidget {
  const ScreenShareWhipTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    final runtime = ref.watch(whipRuntimeProvider);
    final server = runtime.server;
    final session = runtime.session;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MvCard(
          key: const Key('screenShareWhip.serverState'),
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    switch (server) {
                      WhipServerListening() => Icons.lan_outlined,
                      WhipServerStartFailed() => Icons.error_outline,
                      WhipServerStopped() => Icons.lan_outlined,
                    },
                    size: 16,
                    color: server is WhipServerStartFailed
                        ? colors.danger
                        : colors.accentBright,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      switch (server) {
                        final WhipServerListening listening =>
                          l10n.voiceWhipListening(
                            listening.bindHost,
                            listening.port,
                          ),
                        WhipServerStartFailed(:final error) => formatVoiceError(
                          error,
                          l10n,
                        ),
                        WhipServerStopped() => l10n.voiceWhipNotListening,
                      },
                      style: TextStyle(
                        fontSize: 12,
                        color: server is WhipServerStartFailed
                            ? colors.danger
                            : colors.textSoft,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(l10n.voiceWhipUrlTitle, style: text.dim),
              const SizedBox(height: 2),
              SelectableText(
                whipUrl(
                  server is WhipServerListening
                      ? server.port
                      : ref.watch(whipConfigProvider).value?.port ??
                            kDefaultWhipPort,
                ),
                key: const Key('screenShareWhip.url'),
                style: TextStyle(fontSize: 12, color: colors.textStrong),
              ),
              const WhipAllowRemoteCheckbox(
                checkboxKey: Key('screenShareWhip.allowRemote'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (session != null) ...[
          _buildPreviewCard(colors),
          const SizedBox(height: 12),
        ],
        _buildSessionCard(l10n, session, colors, text),
      ],
    );
  }

  Widget _buildPreviewCard(AppPalette colors) => MvCard(
    key: const Key('screenShareWhip.preview'),
    shadow: false,
    color: colors.cardRaised,
    padding: const EdgeInsets.all(8),
    child: const ClipRRect(
      borderRadius: MvRadius.brLg,
      child: AspectRatio(aspectRatio: 16 / 9, child: WhipPreviewView()),
    ),
  );

  Widget _buildSessionCard(
    AppLocalizations l10n,
    WhipState? session,
    AppPalette colors,
    AppTypography text,
  ) {
    return MvCard(
      key: const Key('screenShareWhip.sessionState'),
      shadow: false,
      color: colors.cardRaised,
      padding: const EdgeInsets.all(14),
      child: switch (session) {
        null || WhipStateIdle() => _statusRow(
          colors,
          icon: Icons.wifi_tethering_off,
          text: l10n.voiceWhipIdle,
        ),
        WhipStateConnecting() => _statusRow(
          colors,
          icon: Icons.sync,
          text: l10n.voiceWhipConnecting,
        ),
        WhipStateConnected() => _statusRow(
          colors,
          icon: Icons.link,
          text: l10n.voiceWhipConnected,
        ),
        final WhipStateStreaming streaming => _streamingBody(
          l10n,
          streaming,
          colors,
          text,
        ),
        WhipStateEnded(:final reason) => _statusRow(
          colors,
          icon: Icons.error_outline,
          text: formatVoiceError(reason, l10n),
          color: colors.danger,
        ),
      },
    );
  }

  Widget _statusRow(
    AppPalette colors, {
    required IconData icon,
    required String text,
    Color? color,
  }) => Row(
    children: [
      Icon(icon, size: 16, color: color ?? colors.accentBright),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: TextStyle(fontSize: 12, color: color ?? colors.textSoft),
        ),
      ),
    ],
  );

  Widget _streamingBody(
    AppLocalizations l10n,
    WhipStateStreaming state,
    AppPalette colors,
    AppTypography text,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _statusRow(
          colors,
          icon: Icons.play_circle_outline,
          text: l10n.voiceWhipStreaming,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            if (state.width > 0 && state.height > 0)
              _statChip(
                l10n.voiceWhipStatResolution,
                '${state.width}x${state.height}',
                colors,
                text,
              ),
            _statChip(
              l10n.voiceWhipStatCodec,
              state.codec.name.toUpperCase(),
              colors,
              text,
            ),
            _statChip(
              l10n.voiceWhipStatAudio,
              state.hasAudio ? l10n.voiceWhipAudioYes : l10n.voiceWhipAudioNo,
              colors,
              text,
            ),
          ],
        ),
        if (!state.hasAudio) ...[
          const SizedBox(height: 8),
          Text(
            l10n.voiceWhipNoAudioNote,
            style: TextStyle(fontSize: 11.5, color: colors.textMuted),
          ),
        ],
      ],
    );
  }

  Widget _statChip(
    String label,
    String value,
    AppPalette colors,
    AppTypography text,
  ) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: text.dim),
      const SizedBox(width: 6),
      Text(value, style: TextStyle(fontSize: 12, color: colors.textStrong)),
    ],
  );
}
