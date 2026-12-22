// 画面共有ピッカーの「OBS (WHIP)」タブ。
//
// フレームがネイティブなためローカルプレビューは出さず、状態カード
// (待機中 / 接続済み / 配信中 / エラー) と統計 (解像度、受信フレーム、
// キーフレーム、コーデック、音声の有無、破棄フレーム) を表示する。
// 配信中はキーフレーム要求ボタンも出す。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../core/logging.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../controller/voice_screen_share_controller.dart' show WhipSendStats;
import '../voice_error_format.dart';
import '../voice_providers.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import 'whip_preview_view.dart';

/// 統計の再取得間隔。
const Duration kWhipStatsInterval = Duration(seconds: 2);

/// WHIP タブ本文。ピッカーから呼ばれる。
class ScreenShareWhipTab extends ConsumerStatefulWidget {
  const ScreenShareWhipTab({super.key});

  @override
  ConsumerState<ScreenShareWhipTab> createState() => _ScreenShareWhipTabState();
}

class _ScreenShareWhipTabState extends ConsumerState<ScreenShareWhipTab> {
  /// 直近のリレー統計 (まだ未取得なら null)。
  WhipRelayStats? _stats;

  /// 直近の配信側 (LiveKit 送信) 統計。WHIP 共有を開始するまで null。
  WhipSendStats? _sendStats;

  Timer? _statsTimer;
  bool _statsBusy = false;

  @override
  void dispose() {
    _statsTimer?.cancel();
    super.dispose();
  }

  void _syncStatsTimer(bool streaming) {
    if (streaming) {
      if (_statsTimer != null) return;
      _statsTimer = Timer.periodic(kWhipStatsInterval, (_) => _refreshStats());
      _refreshStats();
    } else {
      _statsTimer?.cancel();
      _statsTimer = null;
      _stats = null;
      _sendStats = null;
    }
  }

  Future<void> _refreshStats() async {
    if (_statsBusy || !mounted) return;
    _statsBusy = true;
    try {
      final stats = await ref.read(whipRuntimeProvider.notifier).currentStats();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _sendStats = ref.read(voiceControllerProvider).whipSendStats;
      });
    } on Object catch (e) {
      log('voice').fine('WHIP 統計の取得に失敗しました', e);
    } finally {
      _statsBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final runtime = ref.watch(whipRuntimeProvider);
    final server = runtime.server;
    final session = runtime.session;

    _syncStatsTimer(session is WhipStateStreaming);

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
    final stats = _stats;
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
            if (stats != null) ...[
              _statChip(l10n.voiceWhipStatFrames, '${stats.frames}'),
              _statChip(l10n.voiceWhipStatKeyFrames, '${stats.keyFrames}'),
            ],
            _statChip(l10n.voiceWhipStatCodec, state.codec.name.toUpperCase()),
            _statChip(
              l10n.voiceWhipStatAudio,
              state.hasAudio ? l10n.voiceWhipAudioYes : l10n.voiceWhipAudioNo,
            ),
            if (_sendStats != null) ...[
              _statChip(
                l10n.voiceWhipStatSendCodec,
                (_sendStats!.codecName ?? '?').toUpperCase(),
              ),
              _statChip(
                l10n.voiceWhipStatSendEncoder,
                _sendStats!.encoderImplementation ?? '?',
              ),
              _statChip(
                l10n.voiceWhipStatSendFrames,
                '${_sendStats!.framesSent}',
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('screenShareWhip.requestKeyFrameButton'),
            onPressed: () => unawaited(
              ref.read(whipRuntimeProvider.notifier).requestKeyFrame(),
            ),
            icon: const Icon(Icons.refresh, size: 16),
            label: Text(l10n.voiceWhipRequestKeyFrame),
          ),
        ),
        if (stats != null && stats.dropped > 0) ...[
          const SizedBox(height: 8),
          Text(
            l10n.voiceWhipDroppedWarning(stats.dropped),
            key: const Key('screenShareWhip.droppedWarning'),
            style: const TextStyle(fontSize: 11.5, color: MvColors.warning),
          ),
        ],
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
