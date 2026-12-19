// 画面共有の設定（解像度・フレームレート・ビットレート・システム音声・カーソル）。
//
// 画面共有はデスクトップ（Linux / Windows）専用の機能だが、表示制御は
// SettingsPage 側で行い、このウィジェット自体はプラットフォーム分岐を持たない。
// 値は [broadcastSettingsProvider] と同期し、変更のたびに保存する
// （配信中のフレームレート・ビットレートは VoiceController 側で即時反映される）。

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../broadcast_settings.dart';
import '../voice_error_format.dart';
import '../voice_providers.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import 'voice_settings_widgets.dart';

class ScreenShareSettingsPage extends ConsumerStatefulWidget {
  const ScreenShareSettingsPage({super.key, this.embedded = false});

  /// true のときはスクロール領域だけを返す（設定画面のサブページ用）。
  final bool embedded;

  @override
  ConsumerState<ScreenShareSettingsPage> createState() =>
      _ScreenShareSettingsPageState();
}

class _ScreenShareSettingsPageState
    extends ConsumerState<ScreenShareSettingsPage> {
  /// スライダーのドラッグ中だけ使う表示用の値。null なら保存値を表示する。
  double? _draggingFps;
  double? _draggingBitrate;

  void _update(BroadcastSettings Function(BroadcastSettings) change) {
    // 変更は即時保存する（画面を離れる前に確定させる）。
    unawaited(ref.read(broadcastSettingsProvider.notifier).change(change));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();

    final fps = (_draggingFps ?? settings.screenShareFps.toDouble()).clamp(
      kMinScreenShareFps.toDouble(),
      kMaxScreenShareFps.toDouble(),
    );
    final bitrate =
        (_draggingBitrate ?? settings.screenShareBitrateKbps.toDouble()).clamp(
          kMinScreenShareBitrateKbps.toDouble(),
          kMaxScreenShareBitrateKbps.toDouble(),
        );

    final body = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          l10n.voiceScreenShareSettingsTitle,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(l10n.voiceScreenShareSettingsDescription, style: MvText.dim),
        const SizedBox(height: 20),
        Text(l10n.voiceScreenShareResolutionTitle, style: MvText.section),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: ScreenShareResolutionChips(
            keyPrefix: 'screenShareSettings',
            value: settings.screenShareResolution,
            onChanged: (resolution) =>
                _update((s) => s.copyWith(screenShareResolution: resolution)),
          ),
        ),
        const SizedBox(height: 16),
        _buildSliderCard(
          child: ScreenShareSettingSlider(
            sliderKey: const Key('screenShareSettings.fpsSlider'),
            title: l10n.voiceScreenShareFpsTitle,
            formatValue: l10n.voiceScreenShareFpsValue,
            min: kMinScreenShareFps,
            max: kMaxScreenShareFps,
            divisions: kMaxScreenShareFps - kMinScreenShareFps,
            value: fps,
            clampValue: clampScreenShareFps,
            onChanged: (v) => setState(() => _draggingFps = v),
            onChangeEnd: (next) {
              setState(() => _draggingFps = null);
              _update((s) => s.copyWith(screenShareFps: next));
            },
          ),
        ),
        const SizedBox(height: 10),
        _buildSliderCard(
          child: ScreenShareSettingSlider(
            sliderKey: const Key('screenShareSettings.bitrateSlider'),
            title: l10n.voiceScreenShareBitrateTitle,
            formatValue: l10n.voiceScreenShareBitrateValue,
            min: kMinScreenShareBitrateKbps,
            max: kMaxScreenShareBitrateKbps,
            // 100 kbps 刻み。
            divisions:
                (kMaxScreenShareBitrateKbps - kMinScreenShareBitrateKbps) ~/
                100,
            value: bitrate,
            clampValue: clampScreenShareBitrateKbps,
            onChanged: (v) => setState(() => _draggingBitrate = v),
            onChangeEnd: (next) {
              setState(() => _draggingBitrate = null);
              _update((s) => s.copyWith(screenShareBitrateKbps: next));
            },
          ),
        ),
        const SizedBox(height: 14),
        KeyedSubtree(
          key: const Key('screenShareSettings.audioToggle'),
          child: VoiceSettingsToggleCard(
            title: l10n.voiceScreenShareAudioTitle,
            sub: l10n.voiceScreenShareAudioSub,
            value: settings.screenShareAudioEnabled,
            onChanged: (v) =>
                _update((s) => s.copyWith(screenShareAudioEnabled: v)),
          ),
        ),
        const SizedBox(height: 10),
        KeyedSubtree(
          key: const Key('screenShareSettings.cursorToggle'),
          child: VoiceSettingsToggleCard(
            title: l10n.voiceScreenShareCursorTitle,
            sub: l10n.voiceScreenShareCursorSub,
            value: settings.screenShareShowCursor,
            onChanged: (v) =>
                _update((s) => s.copyWith(screenShareShowCursor: v)),
          ),
        ),
        if (ref.watch(whipInputSupportedProvider).value == true) ...[
          const SizedBox(height: 20),
          _buildWhipSection(l10n),
        ],
        const SizedBox(height: 12),
        MvCard(
          shadow: false,
          color: MvColors.cardRaised,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Text(
            l10n.voiceScreenShareApplyNote,
            style: const TextStyle(fontSize: 11, color: MvColors.textMuted),
          ),
        ),
      ],
    );
    return widget.embedded
        ? body
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: body,
            ),
          );
  }

  Widget _buildSliderCard({required Widget child}) => MvCard(
    shadow: false,
    color: MvColors.cardRaised,
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
    child: child,
  );

  // ---------------------------------------------------------------- WHIP

  /// WHIP 設定のポート入力欄（設定の読み込み完了後に生成する）。
  TextEditingController? _portController;

  TextEditingController _portControllerFor(int port) =>
      _portController ??= TextEditingController(text: '$port');

  @override
  void dispose() {
    _portController?.dispose();
    super.dispose();
  }

  Future<void> _copyWhipText(String text, String copiedMessage) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(copiedMessage)));
  }

  Future<void> _saveWhipPort() async {
    final raw = int.tryParse(_portController?.text ?? '');
    if (raw == null) return;
    await ref.read(whipConfigProvider.notifier).setPort(clampWhipPort(raw));
  }

  Widget _buildWhipSection(AppLocalizations l10n) {
    final config = ref.watch(whipConfigProvider).value;
    final runtime = ref.watch(whipRuntimeProvider);
    final server = runtime.server;
    final port = config?.port ?? kDefaultWhipPort;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.voiceWhipSettingsTitle, style: MvText.section),
        const SizedBox(height: 2),
        Text(l10n.voiceWhipSettingsDescription, style: MvText.dim),
        const SizedBox(height: 10),
        MvCard(
          key: const Key('screenShareSettings.whipSection'),
          shadow: false,
          color: MvColors.cardRaised,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.voiceWhipUrlTitle, style: MvText.dim),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      whipUrl(
                        server is WhipServerListening ? server.port : port,
                      ),
                      key: const Key('screenShareSettings.whipUrl'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: MvColors.textStrong,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 16),
                    tooltip: l10n.e2eeRecoveryKeyCopy,
                    onPressed: () => unawaited(
                      _copyWhipText(
                        whipUrl(
                          server is WhipServerListening ? server.port : port,
                        ),
                        l10n.voiceWhipTokenCopied,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(l10n.voiceWhipTokenTitle, style: MvText.dim),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      config?.token ?? '',
                      key: const Key('screenShareSettings.whipToken'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: MvColors.textStrong,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('screenShareSettings.whipCopyToken'),
                    icon: const Icon(Icons.copy, size: 16),
                    tooltip: l10n.e2eeRecoveryKeyCopy,
                    onPressed: config == null
                        ? null
                        : () => unawaited(
                            _copyWhipText(
                              config.token,
                              l10n.voiceWhipTokenCopied,
                            ),
                          ),
                  ),
                  IconButton(
                    key: const Key('screenShareSettings.whipRegenerateToken'),
                    icon: const Icon(Icons.refresh, size: 16),
                    tooltip: l10n.voiceWhipTokenRegenerate,
                    onPressed: () => unawaited(
                      ref.read(whipConfigProvider.notifier).regenerateToken(),
                    ),
                  ),
                ],
              ),
              Text(
                l10n.voiceWhipTokenRegenerateNote,
                style: const TextStyle(fontSize: 11, color: MvColors.textMuted),
              ),
              const SizedBox(height: 10),
              Text(l10n.voiceWhipPortTitle, style: MvText.dim),
              const SizedBox(height: 4),
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: TextField(
                      key: const Key('screenShareSettings.whipPortField'),
                      controller: _portControllerFor(port),
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  TextButton(
                    key: const Key('screenShareSettings.whipPortSave'),
                    onPressed: () => unawaited(_saveWhipPort()),
                    child: Text(l10n.voiceWhipPortSave),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                switch (server) {
                  WhipServerListening() => l10n.voiceWhipListening(server.port),
                  WhipServerStartFailed(:final error) => formatVoiceError(
                    error,
                    l10n,
                  ),
                  WhipServerStopped() => l10n.voiceWhipNotListening,
                },
                key: const Key('screenShareSettings.whipServerState'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: server is WhipServerStartFailed
                      ? MvColors.danger
                      : MvColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: MvColors.cardRaised,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.voiceWhipRecommendedTitle, style: MvText.dim),
              const SizedBox(height: 4),
              Text(
                l10n.voiceWhipRecommendedBody,
                style: const TextStyle(fontSize: 11, color: MvColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
