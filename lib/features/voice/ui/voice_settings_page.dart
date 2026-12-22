// 音声設定（入出力デバイス・VAD 入力感度・プッシュトゥトーク・ノイズ抑制・入力ゲイン）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../platform/android_call_service.dart';
import '../audio_backend.dart';
import '../audio_settings.dart';
import '../voice_controller.dart';
import '../voice_error_format.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import 'voice_battery_optimization_card.dart';
import 'voice_input_gain_card.dart';
import 'voice_mode_switch.dart';
import 'voice_noise_suppression_switch.dart';
import 'voice_ptt_key_box.dart';
import 'voice_settings_widgets.dart';
import 'voice_vad_meter.dart';

class VoiceSettingsPage extends ConsumerStatefulWidget {
  const VoiceSettingsPage({super.key, this.embedded = false});
  final bool embedded;

  @override
  ConsumerState<VoiceSettingsPage> createState() => _VoiceSettingsPageState();
}

class _VoiceSettingsPageState extends ConsumerState<VoiceSettingsPage>
    with WidgetsBindingObserver {
  List<VoiceAudioDevice> _devices = const [];
  StreamSubscription<void>? _devSub;
  late final VoiceController _controller;

  /// バッテリー最適化の除外状態（Android のみ。読み込み中は null）。
  bool? _ignoringBatteryOptimizations;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(voiceControllerProvider);
    WidgetsBinding.instance.addObserver(this);
    _devSub = _controller.audioDevicesChanged.listen(
      (_) => unawaited(_loadDevices()),
    );
    if (ref.read(voiceSettingsAndroidProvider)) {
      unawaited(_loadBatteryOptimizations());
    }
    unawaited(_startInitialLoad());
  }

  /// 初回の権限要求・デバイス読み込み・マイクテスト開始を直列化する。
  ///
  /// Android は実行時権限ダイアログを同時に 1 つしか表示できないため、
  /// デバイス列挙（BLUETOOTH_CONNECT）の要求が終わってから
  /// マイクテスト（RECORD_AUDIO）を開始する。
  Future<void> _startInitialLoad() async {
    if (ref.read(voiceSettingsAndroidProvider)) {
      await ref.read(voiceBluetoothPermissionRequestProvider)();
      if (!mounted) return;
    }
    await _loadDevices();
    if (!mounted) return;
    // 設定画面を開いている間はマイクのレベルを測る（通話中でなくても使える）。
    await _controller.startMicTest();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_devSub?.cancel());
    unawaited(_controller.stopMicTest());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // OS の設定画面から戻ったときに除外状態を読み直す。
    if (state == AppLifecycleState.resumed &&
        ref.read(voiceSettingsAndroidProvider)) {
      unawaited(_loadBatteryOptimizations());
    }
  }

  Future<void> _loadBatteryOptimizations() async {
    final ignoring = await AndroidCallService.isIgnoringBatteryOptimizations();
    if (mounted) setState(() => _ignoringBatteryOptimizations = ignoring);
  }

  Future<void> _openBatteryOptimizationSettings() async {
    final ignoring = await AndroidCallService.openBatteryOptimizationSettings();
    if (ignoring != null && mounted) {
      setState(() => _ignoringBatteryOptimizations = ignoring);
    }
  }

  Future<void> _loadDevices() async {
    final list = await _controller.listAudioDevices();
    if (mounted) setState(() => _devices = list);
  }

  Future<void> _update(
    AudioSettings Function(AudioSettings) f, {
    bool persist = true,
  }) => ref.read(audioSettingsProvider.notifier).change(f, persist: persist);

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(audioSettingsProvider).value ?? const AudioSettings();
    final inputs = _devices.where((d) => d.isInput).toList();
    final outputs = _devices.where((d) => !d.isInput).toList();
    final wide = MediaQuery.sizeOf(context).width >= 700;

    Widget deviceBox(
      String title,
      List<VoiceAudioDevice> list,
      String? value,
      ValueChanged<String?> onChanged,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: MvText.dim),
        const SizedBox(height: 6),
        DropdownButtonFormField<String?>(
          initialValue: list.any((d) => d.id == value) ? value : null,
          isExpanded: true,
          dropdownColor: MvColors.cardRaised,
          items: [
            DropdownMenuItem(
              value: null,
              child: Text(context.l10n.voiceDefaultDevice),
            ),
            for (final d in list)
              DropdownMenuItem(
                value: d.id,
                child: Text(d.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: onChanged,
        ),
      ],
    );

    final inDev = deviceBox(
      context.l10n.voiceInputDevice,
      inputs,
      settings.inputDeviceId,
      (v) => unawaited(
        _update(
          (s) => s.copyWith(inputDeviceId: v, clearInputDevice: v == null),
        ),
      ),
    );
    final outDev = deviceBox(
      context.l10n.voiceOutputDevice,
      outputs,
      settings.outputDeviceId,
      (v) => unawaited(
        _update(
          (s) => s.copyWith(outputDeviceId: v, clearOutputDevice: v == null),
        ),
      ),
    );

    final body = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          context.l10n.voiceSettings,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(context.l10n.voiceSettingsDescription, style: MvText.dim),
        const SizedBox(height: 20),
        if (!audioBackendAvailable) ...[
          MvCard(
            shadow: false,
            color: MvColors.cardRaised,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: MvColors.warning,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    formatVoiceError(
                      const NoAudioBackendException(),
                      context.l10n,
                    ),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: inDev),
              const SizedBox(width: 16),
              Expanded(child: outDev),
            ],
          )
        else ...[
          inDev,
          const SizedBox(height: 14),
          outDev,
        ],
        const SizedBox(height: 22),
        Text(context.l10n.voiceInputMode, style: MvText.dim),
        const SizedBox(height: 6),
        VoiceModeSwitch(
          value: settings.inputMode,
          onChanged: (m) => unawaited(_update((s) => s.copyWith(inputMode: m))),
        ),
        const SizedBox(height: 22),
        if (settings.inputMode == VoiceInputMode.vad) ...[
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: context.l10n.voiceInputSensitivityPrefix,
                        style: MvText.dim,
                      ),
                      TextSpan(
                        text: context.l10n.voiceVadThresholdLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextSpan(
                        text: context.l10n.voiceInputSensitivitySuffix,
                        style: MvText.dim,
                      ),
                    ],
                  ),
                ),
              ),
              Text('${settings.vadThresholdDb.round()} dB', style: MvText.code),
            ],
          ),
          const SizedBox(height: 8),
          VoiceVadMeter(
            level: _controller.inputLevelDb,
            threshold: settings.vadThresholdDb,
            onChanged: (v) =>
                unawaited(_update((s) => s.copyWith(vadThresholdDb: v))),
          ),
          const SizedBox(height: 4),
          Text(context.l10n.voiceVadBelowThreshold, style: MvText.dim),
        ] else
          VoicePttKeyBox(
            keyName: settings.pttKey,
            onChanged: (k) => unawaited(_update((s) => s.copyWith(pttKey: k))),
          ),
        const SizedBox(height: 24),
        Text(context.l10n.voiceNoiseSuppression, style: MvText.dim),
        const SizedBox(height: 6),
        VoiceNoiseSuppressionSwitch(
          value: settings.noiseSuppressionMode,
          rnnoiseEnabled: rnnoiseSupported,
          onChanged: (m) =>
              unawaited(_update((s) => s.copyWith(noiseSuppressionMode: m))),
        ),
        if (settings.noiseSuppressionMode == NoiseSuppressionMode.rnnoise &&
            rnnoiseSupported) ...[
          const SizedBox(height: 6),
          Text(
            rnnoiseDisablesAec
                ? context.l10n.voiceRnnoiseNote
                : context.l10n.voiceRnnoiseWithAecNote,
            style: TextStyle(
              fontSize: 11,
              color: rnnoiseDisablesAec ? MvColors.warning : MvColors.textDim,
            ),
          ),
        ],
        const SizedBox(height: 16),
        VoiceInputGainCard(
          gainDb: settings.inputGainDb,
          enabled: rnnoiseSupported,
          liveUpdate:
              !rnnoiseDisablesAec ||
              settings.noiseSuppressionMode == NoiseSuppressionMode.rnnoise,
          onChanged: (v) => unawaited(
            _update((s) => s.copyWith(inputGainDb: v), persist: false),
          ),
          onChangeEnd: (v) =>
              unawaited(_update((s) => s.copyWith(inputGainDb: v))),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, c) {
            final customCapturerActive =
                rnnoiseDisablesAec &&
                (settings.noiseSuppressionMode ==
                        NoiseSuppressionMode.rnnoise ||
                    settings.inputGainDb.abs() > 0.05);
            final cards = [
              VoiceSettingsToggleCard(
                title: context.l10n.voiceEchoCancellation,
                sub: customCapturerActive
                    ? context.l10n.voiceRnnoiseGainDisablesAec
                    : context.l10n.voiceWebrtcAec,
                value: customCapturerActive ? false : settings.echoCancellation,
                onChanged: customCapturerActive
                    ? null
                    : (v) => unawaited(
                        _update((s) => s.copyWith(echoCancellation: v)),
                      ),
              ),
              VoiceSettingsToggleCard(
                title: context.l10n.voiceAutoGain,
                sub: context.l10n.voiceWebrtcAgc,
                value: settings.autoGainControl,
                onChanged: (v) =>
                    unawaited(_update((s) => s.copyWith(autoGainControl: v))),
              ),
            ];
            if (c.maxWidth < 520) {
              return Column(
                children: [
                  for (final w in cards)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: w,
                    ),
                ],
              );
            }
            return Row(
              children: [
                for (final (i, w) in cards.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: w),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        KeyedSubtree(
          key: const Key('voiceSettings.defaultRemoteNoiseSuppression'),
          child: VoiceSettingsToggleCard(
            title: context.l10n.voiceOtherUsersNoiseDefault,
            sub: context.l10n.voiceOtherUsersNoiseDefaultSub,
            value: settings.defaultRemoteNoiseSuppression,
            onChanged: (v) => unawaited(
              _update((s) => s.copyWith(defaultRemoteNoiseSuppression: v)),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(context.l10n.voiceJoinInitialState, style: MvText.dim),
        const SizedBox(height: 6),
        KeyedSubtree(
          key: const Key('voiceSettings.joinMuteMode'),
          child: DropdownButtonFormField<VoiceJoinMuteMode>(
            key: ValueKey(settings.joinMuteMode),
            initialValue: settings.joinMuteMode,
            isExpanded: true,
            dropdownColor: MvColors.cardRaised,
            items: [
              DropdownMenuItem(
                value: VoiceJoinMuteMode.speakerMuted,
                child: Text(
                  context.l10n.voiceJoinSpeakerMuted,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownMenuItem(
                value: VoiceJoinMuteMode.micMuted,
                child: Text(
                  context.l10n.voiceJoinMicMuted,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownMenuItem(
                value: VoiceJoinMuteMode.none,
                child: Text(
                  context.l10n.voiceJoinNone,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            onChanged: (v) {
              if (v != null) {
                unawaited(_update((s) => s.copyWith(joinMuteMode: v)));
              }
            },
          ),
        ),
        if (ref.watch(voiceSettingsAndroidProvider)) ...[
          const SizedBox(height: 24),
          Text(
            context.l10n.voiceSettingsBackgroundCallTitle,
            style: MvText.dim,
          ),
          const SizedBox(height: 6),
          VoiceBatteryOptimizationCard(
            ignoring: _ignoringBatteryOptimizations,
            onOpenSettings: () => unawaited(_openBatteryOptimizationSettings()),
          ),
        ],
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
