// 画面共有ピッカーの「OBS (WHIP)」タブ。
//
// 受信・配信のカウンタは設定画面の統計カテゴリへ移動した。ここには
// サーバー状態、プレビュー、セッション状態だけを表示する。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../voice_error_format.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import 'whip_preview_view.dart';

/// WHIP タブ本文。ピッカーから呼ばれる。
class ScreenShareWhipTab extends ConsumerWidget {
  const ScreenShareWhipTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final runtime = ref.watch(whipRuntimeProvider);
    final server = runtime.server;
    final session = runtime.session;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MvCard(
          key: const Key('screenShareWhip.serverState'),
          shadow: false,
          color: MvColors.cardRaised,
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
                        ? MvColors.danger
                        : MvColors.accentBright,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      switch (server) {
                        WhipServerListening(:final port) =>
                          l10n.voiceWhipListening(port),
                        WhipServerStartFailed(:final error) => formatVoiceError(
                          error,
                          l10n,
                        ),
                        WhipServerStopped() => l10n.voiceWhipNotListening,
                      },
                      style: TextStyle(
                        fontSize: 12,
                        color: server is WhipServerStartFailed
                            ? MvColors.danger
                            : MvColors.textSoft,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(l10n.voiceWhipUrlTitle, style: MvText.dim),
              const SizedBox(height: 2),
              SelectableText(
                whipUrl(
                  server is WhipServerListening
                      ? server.port
                      : ref.watch(whipConfigProvider).value?.port ??
                            kDefaultWhipPort,
                ),
                key: const Key('screenShareWhip.url'),
                style: const TextStyle(
                  fontSize: 12,
                  color: MvColors.textStrong,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (session != null) ...[
          _buildPreviewCard(),
          const SizedBox(height: 12),
        ],
        _buildSessionCard(l10n, session),
      ],
    );
  }

  Widget _buildPreviewCard() => const MvCard(
    key: Key('screenShareWhip.preview'),
    shadow: false,
    color: MvColors.cardRaised,
    padding: EdgeInsets.all(8),
    child: ClipRRect(
      borderRadius: MvRadius.brLg,
      child: AspectRatio(aspectRatio: 16 / 9, child: WhipPreviewView()),
    ),
  );

  Widget _buildSessionCard(AppLocalizations l10n, WhipState? session) {
    return MvCard(
      key: const Key('screenShareWhip.sessionState'),
      shadow: false,
      color: MvColors.cardRaised,
      padding: const EdgeInsets.all(14),
      child: switch (session) {
        null || WhipStateIdle() => _statusRow(
          icon: Icons.wifi_tethering_off,
          text: l10n.voiceWhipIdle,
        ),
        WhipStateConnecting() => _statusRow(
          icon: Icons.sync,
          text: l10n.voiceWhipConnecting,
        ),
        WhipStateConnected() => _statusRow(
          icon: Icons.link,
          text: l10n.voiceWhipConnected,
        ),
        final WhipStateStreaming streaming => _streamingBody(l10n, streaming),
        WhipStateEnded(:final reason) => _statusRow(
          icon: Icons.error_outline,
          text: formatVoiceError(reason, l10n),
          color: MvColors.danger,
        ),
      },
    );
  }

  Widget _statusRow({
    required IconData icon,
    required String text,
    Color? color,
  }) => Row(
    children: [
      Icon(icon, size: 16, color: color ?? MvColors.accentBright),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: TextStyle(fontSize: 12, color: color ?? MvColors.textSoft),
        ),
      ),
    ],
  );

  Widget _streamingBody(AppLocalizations l10n, WhipStateStreaming state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _statusRow(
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
              ),
            _statChip(l10n.voiceWhipStatCodec, state.codec.name.toUpperCase()),
            _statChip(
              l10n.voiceWhipStatAudio,
              state.hasAudio ? l10n.voiceWhipAudioYes : l10n.voiceWhipAudioNo,
            ),
          ],
        ),
        if (!state.hasAudio) ...[
          const SizedBox(height: 8),
          Text(
            l10n.voiceWhipNoAudioNote,
            style: const TextStyle(fontSize: 11.5, color: MvColors.textMuted),
          ),
        ],
      ],
    );
  }

  Widget _statChip(String label, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: MvText.dim),
      const SizedBox(width: 6),
      Text(
        value,
        style: const TextStyle(fontSize: 12, color: MvColors.textStrong),
      ),
    ],
  );
}
