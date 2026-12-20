// カメラ設定（配信に使うリア／フロントカメラ・初期の向き・回線別画質）。
//
// Android / iOS で意味がある設定だが、表示制御は SettingsPage 側で行う。
// このウィジェットでは isMobilePlatformProvider で回線別タブの表示を分岐し、
// モバイル以外では Wi-Fi 側の画質設定だけを表示する。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../broadcast_settings.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import 'voice_settings_widgets.dart';

class CameraSettingsPage extends ConsumerStatefulWidget {
  const CameraSettingsPage({super.key, this.embedded = false});

  /// true のときはスクロール領域だけを返す（設定画面のサブページ用）。
  final bool embedded;

  @override
  ConsumerState<CameraSettingsPage> createState() => _CameraSettingsPageState();
}

class _CameraSettingsPageState extends ConsumerState<CameraSettingsPage> {
  CameraNetworkType _selectedNetwork = CameraNetworkType.wifi;

  /// スライダーのドラッグ中だけ使う表示用の値。null なら保存値を表示する。
  double? _draggingBitrate;

  void _update(BroadcastSettings Function(BroadcastSettings) f) {
    unawaited(ref.read(broadcastSettingsProvider.notifier).change(f));
  }

  void _selectNetwork(CameraNetworkType network) {
    if (_selectedNetwork == network) return;
    setState(() {
      _selectedNetwork = network;
      _draggingBitrate = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isMobile = ref.watch(isMobilePlatformProvider);
    final settings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    // モバイル以外では回線種別の切替 UI を出さないため、常に Wi-Fi 側を使う。
    final network = isMobile ? _selectedNetwork : CameraNetworkType.wifi;
    final quality = settings.cameraQualityFor(network);
    final bitrate = (_draggingBitrate ?? quality.bitrateKbps.toDouble()).clamp(
      kMinCameraBitrateKbps.toDouble(),
      kMaxCameraBitrateKbps.toDouble(),
    );

    final body = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          l10n.voiceCameraSettingsTitle,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(l10n.voiceCameraSettingsDescription, style: MvText.dim),
        const SizedBox(height: 20),
        // テストキーは音声設定にあった頃の voiceSettings.* を互換のため維持する。
        Column(
          children: [
            KeyedSubtree(
              key: const Key('voiceSettings.backCameraEnabled'),
              child: VoiceSettingsToggleCard(
                title: l10n.voiceCameraBackTitle,
                sub: l10n.voiceCameraBackSub,
                value: settings.backCameraEnabled,
                onChanged: (v) =>
                    _update((s) => s.copyWith(backCameraEnabled: v)),
              ),
            ),
            const SizedBox(height: 10),
            KeyedSubtree(
              key: const Key('voiceSettings.frontCameraEnabled'),
              child: VoiceSettingsToggleCard(
                title: l10n.voiceCameraFrontTitle,
                sub: l10n.voiceCameraFrontSub,
                value: settings.frontCameraEnabled,
                onChanged: (v) =>
                    _update((s) => s.copyWith(frontCameraEnabled: v)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(l10n.voiceCameraDefaultFacingTitle, style: MvText.dim),
        const SizedBox(height: 6),
        _CameraFacingSwitch(
          key: const Key('voiceSettings.defaultCameraFacing'),
          value: settings.defaultCameraFacing,
          backEnabled: settings.backCameraEnabled,
          frontEnabled: settings.frontCameraEnabled,
          onChanged: (f) => _update((s) => s.copyWith(defaultCameraFacing: f)),
        ),
        if (!settings.anyCameraEnabled) ...[
          const SizedBox(height: 6),
          Text(
            l10n.voiceCameraAllDisabledHint,
            style: const TextStyle(fontSize: 11, color: MvColors.warning),
          ),
        ],
        const SizedBox(height: 20),
        Text(l10n.voiceCameraQualitySectionTitle, style: MvText.section),
        const SizedBox(height: 8),
        if (isMobile)
          _CameraNetworkTabBar(value: network, onChanged: _selectNetwork)
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Semantics(
              header: true,
              child: Text(
                l10n.voiceCameraNetworkWifi,
                key: const Key('cameraSettings.networkHeading'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: MvColors.cardRaised,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: KeyedSubtree(
            // タブ切替時にスライダーのドラッグ状態を確実にリセットし、
            // マルチタッチで別回線側へ値が書き込まれるのを防ぐ。
            key: ValueKey(network),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.voiceCameraResolutionTitle,
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: CameraResolutionChips(
                    keyPrefix: 'cameraSettings',
                    value: quality.resolution,
                    onChanged: (resolution) => _update(
                      (s) => s.withCameraQuality(
                        network,
                        s
                            .cameraQualityFor(network)
                            .copyWith(resolution: resolution),
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: MvColors.border),
                ),
                ScreenShareSettingSlider(
                  sliderKey: const Key('cameraSettings.bitrateSlider'),
                  title: l10n.voiceCameraBitrateTitle,
                  formatValue: l10n.voiceCameraBitrateValue,
                  min: kMinCameraBitrateKbps,
                  max: kMaxCameraBitrateKbps,
                  // 100 kbps 刻み。
                  divisions:
                      (kMaxCameraBitrateKbps - kMinCameraBitrateKbps) ~/ 100,
                  value: bitrate,
                  clampValue: clampCameraBitrateKbps,
                  onChanged: (v) => setState(() => _draggingBitrate = v),
                  onChangeEnd: (next) {
                    setState(() => _draggingBitrate = null);
                    _update(
                      (s) => s.withCameraQuality(
                        network,
                        s.cameraQualityFor(network).copyWith(bitrateKbps: next),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 2),
                Text(
                  network == CameraNetworkType.wifi
                      ? l10n.voiceCameraWifiHint
                      : l10n.voiceCameraMobileHint,
                  style: MvText.handle,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        MvCard(
          shadow: false,
          color: MvColors.cardRaised,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isMobile
                    ? l10n.voiceCameraQualityApplyNote
                    : l10n.voiceCameraQualityApplyNoteWifiOnly,
                style: const TextStyle(fontSize: 11, color: MvColors.textMuted),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.voiceCameraBackgroundNote,
                style: const TextStyle(fontSize: 11, color: MvColors.textMuted),
              ),
            ],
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
}

/// 回線種別（Wi-Fi / モバイル回線）を切り替えるピル型タブバー。
class _CameraNetworkTabBar extends StatelessWidget {
  const _CameraNetworkTabBar({required this.value, required this.onChanged});

  final CameraNetworkType value;
  final ValueChanged<CameraNetworkType> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget tab(CameraNetworkType network, IconData icon, String label) {
      final selected = value == network;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: Key('cameraSettings.networkTab.${network.name}'),
              onTap: () => onChanged(network),
              borderRadius: MvRadius.brPill,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(
                  gradient: selected ? MvColors.accentGradient : null,
                  borderRadius: MvRadius.brPill,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: 14,
                      color: selected ? MvColors.onAccent : MvColors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? MvColors.onAccent
                              : MvColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: MvColors.input,
        borderRadius: MvRadius.brPill,
        border: Border.all(color: MvColors.border),
      ),
      child: Row(
        children: [
          tab(CameraNetworkType.wifi, Icons.wifi, l10n.voiceCameraNetworkWifi),
          tab(
            CameraNetworkType.mobile,
            Icons.signal_cellular_alt,
            l10n.voiceCameraNetworkMobile,
          ),
        ],
      ),
    );
  }
}

/// 初期カメラ向き（リア／フロント）のピル型セグメント。
///
/// 無効にしたカメラ側はグレーアウト＋ロックアイコンでタップできない。
/// 両方無効のときはどちらも選択表示にしない。
class _CameraFacingSwitch extends StatelessWidget {
  const _CameraFacingSwitch({
    super.key,
    required this.value,
    required this.backEnabled,
    required this.frontEnabled,
    required this.onChanged,
  });

  final VoiceCameraFacing value;
  final bool backEnabled;
  final bool frontEnabled;
  final ValueChanged<VoiceCameraFacing> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(VoiceCameraFacing facing, String label, bool enabled) {
      final on = enabled && facing == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          enabled: enabled,
          child: GestureDetector(
            key: Key('voiceSettings.defaultCameraFacing.${facing.name}'),
            onTap: enabled ? () => onChanged(facing) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                gradient: on ? MvColors.accentGradient : null,
                borderRadius: MvRadius.brPill,
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!enabled) ...[
                    const Icon(
                      Icons.lock_outline,
                      size: 13,
                      color: MvColors.textDim,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    '${on ? '●' : '○'} $label',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: on
                          ? MvColors.onAccent
                          : enabled
                          ? MvColors.textMuted
                          : MvColors.textDim,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: MvColors.input,
        borderRadius: MvRadius.brPill,
        border: Border.all(color: MvColors.border),
      ),
      child: Row(
        children: [
          seg(
            VoiceCameraFacing.back,
            context.l10n.voiceCameraFacingBack,
            backEnabled,
          ),
          seg(
            VoiceCameraFacing.front,
            context.l10n.voiceCameraFacingFront,
            frontEnabled,
          ),
        ],
      ),
    );
  }
}
