// WHIP 統計カード。カウンタはピッカータブからこちらへ移動した。
//
// 画面共有設定の「統計」カテゴリで表示する。セッション中は受信側の
// リレー統計と LiveKit 配信側の outbound-rtp 統計を定期的に読み直す。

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

/// WHIP 統計カードのポーリング間隔。
const Duration kWhipStatsInterval = Duration(seconds: 2);

/// 画面共有設定の WHIP 統計カテゴリ。
class WhipStatsSection extends ConsumerStatefulWidget {
  const WhipStatsSection({super.key, this.keyPrefix = 'screenShareSettings'});

  final String keyPrefix;

  @override
  ConsumerState<WhipStatsSection> createState() => _WhipStatsSectionState();
}

class _WhipStatsSectionState extends ConsumerState<WhipStatsSection> {
  WhipRelayStats? _relayStats;
  WhipSendStats? _sendStats;
  WhipRelayStats? _lastLoggedRelay;
  WhipSendStats? _lastLoggedSend;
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
      unawaited(_refreshStats());
    } else {
      _statsTimer?.cancel();
      _statsTimer = null;
      _relayStats = null;
      _sendStats = null;
      _lastLoggedRelay = null;
      _lastLoggedSend = null;
    }
  }

  Future<void> _refreshStats() async {
    if (_statsBusy || !mounted) return;
    _statsBusy = true;
    try {
      final relayStats = await ref
          .read(whipRuntimeProvider.notifier)
          .currentStats();
      final sendStats = await ref
          .read(voiceControllerProvider)
          .refreshWhipSendStats();
      if (!mounted) return;
      setState(() {
        _relayStats = relayStats;
        _sendStats = sendStats;
      });
      _logStats(relayStats, sendStats);
    } on Object catch (e) {
      log('voice').fine('WHIP 統計の取得に失敗しました', e);
    } finally {
      _statsBusy = false;
    }
  }

  /// ステージ 0 計測: 受信 (リレー) と送信 (outbound-rtp) の差分と
  /// PLI / NACK / パケット送出の増分をログへ残す。UI のカウンターは
  /// 累積値だけなので、破棄が継続中かどうかは増分を見ないと判別できない。
  void _logStats(WhipRelayStats? relay, WhipSendStats? send) {
    if (relay == null || send == null) return;
    final prevRelay = _lastLoggedRelay;
    final prevSend = _lastLoggedSend;
    _lastLoggedRelay = relay;
    _lastLoggedSend = send;
    final targetMbps = send.targetBitrate == null
        ? '-'
        : (send.targetBitrate! / 1000000).toStringAsFixed(1);
    if (prevSend?.ssrc != null && send.ssrc != null) {
      if (prevSend!.ssrc != send.ssrc) {
        log('voice')
            .info('WHIP send SSRC changed: ${prevSend.ssrc} -> ${send.ssrc}');
      }
    }
    if (prevRelay == null || prevSend == null) {
      log('voice').info(
        'WHIP stats: relay(frames=${relay.frames}, key=${relay.keyFrames}, '
        'dropped=${relay.dropped}) '
        'send(ssrc=${send.ssrc}, active=${send.active}, '
        'framesSent=${send.framesSent}, fps=${send.framesPerSecond}, '
        'packetsSent=${send.packetsSent}, bytesSent=${send.bytesSent}, '
        'pli=${send.pliCount}, fir=${send.firCount}, '
        'nack=${send.nackCount}, retx=${send.retransmittedPacketsSent}, '
        'huge=${send.hugeFramesSent}, targetMbps=$targetMbps)',
      );
      return;
    }
    log('voice').info(
      'WHIP stats delta: '
      'relay(+${relay.frames - prevRelay.frames}, '
      'key+${relay.keyFrames - prevRelay.keyFrames}, '
      'dropped+${relay.dropped - prevRelay.dropped}) '
      'send(+${send.framesSent - prevSend.framesSent}, '
      'packets+${send.packetsSent - prevSend.packetsSent}, '
      'bytes+${send.bytesSent - prevSend.bytesSent}, '
      'pli+${send.pliCount - prevSend.pliCount}, '
      'fir+${send.firCount - prevSend.firCount}, '
      'nack+${send.nackCount - prevSend.nackCount}, '
      'retx+${send.retransmittedPacketsSent - prevSend.retransmittedPacketsSent}, '
      'active=${send.active}, '
      'gap=${relay.frames - send.framesSent})',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final runtime = ref.watch(whipRuntimeProvider);
    final session = runtime.session;
    final keyPrefix = widget.keyPrefix;

    _syncStatsTimer(session is WhipStateStreaming);

    return Column(
      key: Key('$keyPrefix.whipStatsSection'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.voiceWhipStatsTitle, style: MvText.section),
        const SizedBox(height: 2),
        Text(l10n.voiceWhipStatsDescription, style: MvText.dim),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: MvColors.cardRaised,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildStatus(l10n, session),
              if (session is WhipStateStreaming) ...[
                const SizedBox(height: 10),
                _buildStats(l10n, session),
                if (_sendStats == null) ...[
                  const SizedBox(height: 6),
                  Text(
                    l10n.voiceWhipSendStatsMissing,
                    key: Key('$keyPrefix.whipSendStatsMissing'),
                    style: MvText.dim,
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: Key('$keyPrefix.whipRequestKeyFrameButton'),
                    onPressed: () => unawaited(
                      ref.read(whipRuntimeProvider.notifier).requestKeyFrame(),
                    ),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(l10n.voiceWhipRequestKeyFrame),
                  ),
                ),
                if (_relayStats != null && _relayStats!.dropped > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.voiceWhipDroppedWarning(_relayStats!.dropped),
                    key: Key('$keyPrefix.whipDroppedWarning'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: MvColors.warning,
                    ),
                  ),
                ],
              ] else if (session != null) ...[
                const SizedBox(height: 10),
                Text(l10n.voiceWhipNoStats, style: MvText.dim),
              ] else ...[
                const SizedBox(height: 10),
                Text(l10n.voiceWhipIdle, style: MvText.dim),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatus(AppLocalizations l10n, WhipState? session) {
    return switch (session) {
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
      WhipStateStreaming() => _statusRow(
        icon: Icons.play_circle_outline,
        text: l10n.voiceWhipStreaming,
      ),
      WhipStateEnded(:final reason) => _statusRow(
        icon: Icons.error_outline,
        text: formatVoiceError(reason, l10n),
        color: MvColors.danger,
      ),
    };
  }

  Widget _buildStats(AppLocalizations l10n, WhipStateStreaming state) {
    final relayStats = _relayStats;
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        if (state.width > 0 && state.height > 0)
          _statChip(
            l10n.voiceWhipStatResolution,
            '${state.width}x${state.height}',
          ),
        if (relayStats != null) ...[
          _statChip(l10n.voiceWhipStatFrames, '${relayStats.frames}'),
          _statChip(l10n.voiceWhipStatKeyFrames, '${relayStats.keyFrames}'),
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
          _statChip(l10n.voiceWhipStatSendFrames, '${_sendStats!.framesSent}'),
          _statChip(
            l10n.voiceWhipStatSendFps,
            _sendStats!.framesPerSecond.toStringAsFixed(1),
          ),
          if (relayStats != null &&
              relayStats.frames - _sendStats!.framesSent > 0)
            _statChip(
              l10n.voiceWhipStatSendGap,
              '${relayStats.frames - _sendStats!.framesSent}',
              color: MvColors.warning,
            ),
          _statChip(l10n.voiceWhipStatSendPli, '${_sendStats!.pliCount}'),
          _statChip(l10n.voiceWhipStatSendFir, '${_sendStats!.firCount}'),
          _statChip(l10n.voiceWhipStatSendNack, '${_sendStats!.nackCount}'),
          _statChip(
            l10n.voiceWhipStatSendRetx,
            '${_sendStats!.retransmittedPacketsSent}',
          ),
          if (_sendStats!.hugeFramesSent > 0)
            _statChip(
              l10n.voiceWhipStatSendHugeFrames,
              '${_sendStats!.hugeFramesSent}',
            ),
          if (_sendStats!.targetBitrate != null)
            _statChip(
              l10n.voiceWhipStatSendTargetBitrate,
              '${(_sendStats!.targetBitrate! / 1000000).toStringAsFixed(1)} Mbps',
            ),
        ],
      ],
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

  Widget _statChip(String label, String value, {Color? color}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: MvText.dim),
      const SizedBox(width: 6),
      Text(
        value,
        style: TextStyle(fontSize: 12, color: color ?? MvColors.textStrong),
      ),
    ],
  );
}
