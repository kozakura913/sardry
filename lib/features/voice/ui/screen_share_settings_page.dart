// 画面共有の設定（解像度・フレームレート・ビットレート・コーデック・システム音声・
// カーソル）。
//
// 画面共有はデスクトップ（Linux / Windows）専用の機能だが、表示制御は
// SettingsPage 側で行い、このウィジェット自体はプラットフォーム分岐を持たない。
// 値は [broadcastSettingsProvider] と同期し、変更のたびに保存する
// （配信中のフレームレート・ビットレートは VoiceController 側で即時反映される）。
// OBS (WHIP) 入力を使う環境では、待受けの URL・トークン・ポートもここで編集する。

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../broadcast_settings.dart';
import '../voice_error_format.dart';
import '../voice_providers.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import 'screen_share_quality_controls.dart';
import 'voice_settings_widgets.dart';
import 'whip_allow_remote_checkbox.dart';
import 'whip_stats_section.dart';

class ScreenShareSettingsPage extends ConsumerWidget {
  const ScreenShareSettingsPage({super.key, this.embedded = false});

  /// true のときはスクロール領域だけを返す（設定画面のサブページ用）。
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final settings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    void update(BroadcastSettings Function(BroadcastSettings) change) {
      // 変更は即時保存する（画面を離れる前に確定させる）。
      unawaited(ref.read(broadcastSettingsProvider.notifier).change(change));
    }

    final body = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          l10n.voiceScreenShareSettingsTitle,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(l10n.voiceScreenShareSettingsDescription, style: text.dim),
        const SizedBox(height: 20),
        _buildCard(
          colors,
          child: ScreenShareQualityControls(
            keyPrefix: 'screenShareSettings',
            settings: settings,
            onResolutionChanged: (resolution) =>
                update((s) => s.copyWith(screenShareResolution: resolution)),
            onFpsChanged: (fps) =>
                update((s) => s.copyWith(screenShareFps: fps)),
            onBitrateChanged: (bitrate) =>
                update((s) => s.copyWith(screenShareBitrateKbps: bitrate)),
          ),
        ),
        const SizedBox(height: 10),
        _buildCard(
          colors,
          child: ScreenShareCodecControls(
            keyPrefix: 'screenShareSettings',
            value: settings.screenShareCodec,
            onChanged: (codec) =>
                update((s) => s.copyWith(screenShareCodec: codec)),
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
                update((s) => s.copyWith(screenShareAudioEnabled: v)),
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
                update((s) => s.copyWith(screenShareShowCursor: v)),
          ),
        ),
        if (ref.watch(whipInputSupportedProvider).value == true) ...[
          const SizedBox(height: 20),
          const _WhipSettingsSection(),
          const SizedBox(height: 20),
          const WhipStatsSection(),
        ],
        const SizedBox(height: 12),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Text(
            l10n.voiceScreenShareApplyNote,
            style: TextStyle(fontSize: 11, color: colors.textMuted),
          ),
        ),
      ],
    );
    return embedded
        ? body
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: body,
            ),
          );
  }

  Widget _buildCard(AppPalette colors, {required Widget child}) => MvCard(
    shadow: false,
    color: colors.cardRaised,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    child: child,
  );
}

/// OBS (WHIP) 入力の設定節（URL・トークン・ポート・待受け状態・推奨設定）。
///
/// WHIP 入力をサポートする環境（エンコード済みリレーをサポートする
/// Linux または Windows ビルド）でのみ表示する。表示するかどうかは、
/// 呼び出し側が [whipInputSupportedProvider] を用いて決定する。
class _WhipSettingsSection extends ConsumerStatefulWidget {
  const _WhipSettingsSection();

  @override
  ConsumerState<_WhipSettingsSection> createState() =>
      _WhipSettingsSectionState();
}

class _WhipSettingsSectionState extends ConsumerState<_WhipSettingsSection> {
  /// WHIP 設定のポート入力欄（設定の読み込み完了後に生成する）。
  TextEditingController? _portController;

  TextEditingController _portControllerFor(int port) =>
      _portController ??= TextEditingController(text: '$port');

  @override
  void dispose() {
    _portController?.dispose();
    super.dispose();
  }

  Future<void> _copyText(String text, String copiedMessage) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(copiedMessage)));
  }

  Future<void> _savePort() async {
    final raw = int.tryParse(_portController?.text ?? '');
    if (raw == null) return;
    await ref.read(whipConfigProvider.notifier).setPort(clampWhipPort(raw));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    final config = ref.watch(whipConfigProvider).value;
    final runtime = ref.watch(whipRuntimeProvider);
    final server = runtime.server;
    final port = config?.port ?? kDefaultWhipPort;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.voiceWhipSettingsTitle, style: text.section),
        const SizedBox(height: 2),
        Text(l10n.voiceWhipSettingsDescription, style: text.dim),
        const SizedBox(height: 10),
        KeyedSubtree(
          key: const Key('screenShareSettings.whipPreviewToggle'),
          child: VoiceSettingsToggleCard(
            title: l10n.voiceWhipPreviewTitle,
            sub: l10n.voiceWhipPreviewSub,
            value:
                ref.watch(whipPreviewEnabledProvider).value ??
                kDefaultWhipPreviewEnabled,
            onChanged: (v) => unawaited(
              ref.read(whipPreviewEnabledProvider.notifier).setEnabled(v),
            ),
          ),
        ),
        const SizedBox(height: 10),
        MvCard(
          key: const Key('screenShareSettings.whipSection'),
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.voiceWhipUrlTitle, style: text.dim),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      whipUrl(
                        server is WhipServerListening ? server.port : port,
                      ),
                      key: const Key('screenShareSettings.whipUrl'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textStrong,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 16),
                    tooltip: l10n.e2eeRecoveryKeyCopy,
                    onPressed: () => unawaited(
                      _copyText(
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
              Text(l10n.voiceWhipTokenTitle, style: text.dim),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      config?.token ?? '',
                      key: const Key('screenShareSettings.whipToken'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textStrong,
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
                            _copyText(config.token, l10n.voiceWhipTokenCopied),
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
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
              const SizedBox(height: 10),
              Text(l10n.voiceWhipPortTitle, style: text.dim),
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
                    onPressed: () => unawaited(_savePort()),
                    child: Text(l10n.voiceWhipPortSave),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const WhipAllowRemoteCheckbox(
                checkboxKey: Key('screenShareSettings.whipAllowRemote'),
              ),
              const SizedBox(height: 8),
              Text(
                switch (server) {
                  final WhipServerListening listening =>
                    l10n.voiceWhipListening(listening.bindHost, listening.port),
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
                      ? colors.danger
                      : colors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.voiceWhipRecommendedTitle, style: text.dim),
              const SizedBox(height: 4),
              Text(
                l10n.voiceWhipRecommendedBody,
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
