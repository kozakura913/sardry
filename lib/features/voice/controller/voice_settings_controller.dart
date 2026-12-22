// 音声設定・配信設定の適用とデバイス・マイクテストの制御。

import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/logging.dart';
import '../audio_backend.dart';
import '../audio_settings.dart';
import '../broadcast_settings.dart';
import '../voice_models.dart';
import 'voice_audio_output_controller.dart';
import 'voice_capture.dart';
import 'voice_mic_meter_controller.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// 音声設定・配信設定の適用（直列化を含む）とデバイス・マイクテストを管理する。
///
/// `VoiceController` の通話状態・ルーム・設定はコールバック経由で毎回参照し、
/// キャッシュしない。状態の反映や後続処理は注入されたコールバックに委ねる。
class VoiceSettingsController {
  VoiceSettingsController({
    required AudioSettings Function() settings,
    required void Function(AudioSettings) setSettings,
    required BroadcastSettings Function() broadcastSettings,
    required void Function(BroadcastSettings) setBroadcastSettings,
    required VoiceMicMeterController micMeter,
    required VoiceCallState Function() state,
    required void Function(VoiceCallState) emit,
    required bool Function() isSelfMuted,
    required bool Function() isDeafened,
    required bool Function() isGateOpen,
    required lk.Room? Function() lkRoom,
    required lk.LocalAudioTrack? Function() micTrack,
    required Iterable<lk.Room> Function() allLkRooms,
    required Future<void> Function() applyOwnKeyIndex,
    required Future<void> Function() applyTransmit,
    required Future<void> Function() applyNoiseSuppressionToAllRooms,
    required void Function() rebuildParticipants,
    required VoiceCameraFacing? Function() activeOrStartingCameraFacing,
    required Future<void> Function(bool enabled) setCameraEnabled,
    required bool Function() cameraActive,
    required Future<void> Function(BroadcastSettings) applyCameraEncoding,
    required bool Function() screenShareSharing,
    required Future<void> Function(BroadcastSettings) applyScreenShareEncoding,
    required VoiceAudioOutputController audioOutput,
    Future<List<lk.MediaDevice>> Function()? audioInputs,
    Future<List<lk.MediaDevice>> Function()? audioOutputs,
    Future<List<lk.MediaDevice>> Function()? enumerateAudioDevices,
    bool Function()? isAudioBackendAvailable,
  }) : _settings = settings,
       _setSettings = setSettings,
       _broadcastSettings = broadcastSettings,
       _setBroadcastSettings = setBroadcastSettings,
       _micMeter = micMeter,
       _state = state,
       _emit = emit,
       _isSelfMuted = isSelfMuted,
       _isDeafened = isDeafened,
       _isGateOpen = isGateOpen,
       _lkRoom = lkRoom,
       _micTrack = micTrack,
       _allLkRooms = allLkRooms,
       _applyOwnKeyIndex = applyOwnKeyIndex,
       _applyTransmit = applyTransmit,
       _applyNoiseSuppressionToAllRooms = applyNoiseSuppressionToAllRooms,
       _rebuildParticipants = rebuildParticipants,
       _activeOrStartingCameraFacing = activeOrStartingCameraFacing,
       _setCameraEnabled = setCameraEnabled,
       _cameraActive = cameraActive,
       _applyCameraEncoding = applyCameraEncoding,
       _screenShareSharing = screenShareSharing,
       _applyScreenShareEncoding = applyScreenShareEncoding,
       _audioOutput = audioOutput,
       _audioInputs = audioInputs,
       _audioOutputs = audioOutputs,
       _enumerateAudioDevices = enumerateAudioDevices,
       _isAudioBackendAvailable =
           isAudioBackendAvailable ?? (() => audioBackendAvailable);

  final AudioSettings Function() _settings;
  final void Function(AudioSettings) _setSettings;
  final BroadcastSettings Function() _broadcastSettings;
  final void Function(BroadcastSettings) _setBroadcastSettings;
  final VoiceMicMeterController _micMeter;
  final VoiceCallState Function() _state;
  final void Function(VoiceCallState) _emit;
  final bool Function() _isSelfMuted;
  final bool Function() _isDeafened;
  final bool Function() _isGateOpen;
  final lk.Room? Function() _lkRoom;
  final lk.LocalAudioTrack? Function() _micTrack;
  final Iterable<lk.Room> Function() _allLkRooms;
  final Future<void> Function() _applyOwnKeyIndex;
  final Future<void> Function() _applyTransmit;
  final Future<void> Function() _applyNoiseSuppressionToAllRooms;
  final void Function() _rebuildParticipants;
  final VoiceCameraFacing? Function() _activeOrStartingCameraFacing;
  final Future<void> Function(bool enabled) _setCameraEnabled;
  final bool Function() _cameraActive;
  final Future<void> Function(BroadcastSettings) _applyCameraEncoding;
  final bool Function() _screenShareSharing;
  final Future<void> Function(BroadcastSettings) _applyScreenShareEncoding;
  final VoiceAudioOutputController _audioOutput;
  final Future<List<lk.MediaDevice>> Function()? _audioInputs;
  final Future<List<lk.MediaDevice>> Function()? _audioOutputs;
  final Future<List<lk.MediaDevice>> Function()? _enumerateAudioDevices;
  final bool Function() _isAudioBackendAvailable;

  MvAudioCaptureOptions captureOptions() =>
      buildAudioCaptureOptions(_settings());

  bool _updatingSettings = false;
  AudioSettings? _pendingSettings;

  /// 設定を反映する（保存は呼び出し側で AudioSettingsStore を使う）。
  ///
  /// 連続呼び出し（スライダーのドラッグ等）による `restartTrack` やメーター再起動の
  /// 並行競合を防ぐため、実行中は最新の設定を保留して直列に適用する。
  Future<void> updateSettings(AudioSettings next) async {
    _pendingSettings = next;
    if (_updatingSettings) return;
    _updatingSettings = true;
    try {
      while (_pendingSettings != null) {
        final target = _pendingSettings!;
        _pendingSettings = null;
        await _applySettings(target);
      }
    } finally {
      _updatingSettings = false;
    }
  }

  Future<void> _applySettings(AudioSettings next) async {
    final prev = _settings();
    final prevOpts = buildAudioCaptureOptions(prev);
    final nextOpts = buildAudioCaptureOptions(next);
    _setSettings(next);
    _micMeter.vadThresholdDb = next.vadThresholdDb;
    final gainChanged = prev.inputGainDb != next.inputGainDb;
    final capturerModeSwitched =
        rnnoiseDisablesAec &&
        (prevOpts.usesCustomCapturer != nextOpts.usesCustomCapturer);
    final captureChanged =
        prev.inputDeviceId != next.inputDeviceId ||
        prev.noiseSuppressionMode != next.noiseSuppressionMode ||
        prev.echoCancellation != next.echoCancellation ||
        prev.autoGainControl != next.autoGainControl ||
        capturerModeSwitched;
    if (captureChanged) {
      final lkRoom = _lkRoom();
      final inputId = next.inputDeviceId;
      if (lkRoom != null && inputId != null) {
        final dev = await findDevice(inputId, input: true);
        if (dev != null) await lkRoom.setAudioInputDevice(dev);
      }
      final track = _micTrack();
      if (track != null && !track.muted) {
        try {
          await track.restartTrack(nextOpts);
          if (identical(_micTrack(), track)) {
            // 新トラックは enabled=true で開始されるため、ゲート状態を即時反映して音漏れを防ぐ。
            track.mediaStreamTrack.enabled =
                !(_isSelfMuted() || _isDeafened()) && _isGateOpen();
            if (_state().e2ee) await _applyOwnKeyIndex();
          }
        } on Object catch (e) {
          // 失敗したら次のミュート解除で新しい設定が使われる。
          log('voice').warning('マイクトラックの再起動に失敗しました', e);
        }
      } else if (track != null) {
        track.currentOptions = nextOpts;
      }
      await _micMeter.restart();
    } else if (gainChanged &&
        (nextOpts.usesCustomCapturer ||
            (rnnoiseSupported && !rnnoiseDisablesAec))) {
      // ミュート解除時の restartTrack で旧ゲインへ巻き戻らないよう currentOptions も同期する。
      _micTrack()?.currentOptions = nextOpts;
      // カスタムキャプチャまたは Android の Capture Post-Processing 稼働中なら
      // トラック再起動なしでリアルタイムにゲインを反映。
      await rtc.Helper.setMicInputGain(nextOpts.inputGainDb);
    }
    if (prev.outputDeviceId != next.outputDeviceId) {
      await _audioOutput.apply(
        outputDeviceId: next.outputDeviceId,
        rooms: _allLkRooms(),
      );
    }
    if (prev.inputMode != next.inputMode) {
      _micMeter.resetGate();
      _emit(_state().copyWith(inputMode: next.inputMode));
    }
    if (prev.defaultRemoteNoiseSuppression !=
        next.defaultRemoteNoiseSuppression) {
      await _applyNoiseSuppressionToAllRooms();
      _rebuildParticipants();
    }
    await _applyTransmit();
    await _micMeter.update();
  }

  bool _updatingBroadcastSettings = false;
  BroadcastSettings? _pendingBroadcastSettings;

  /// 配信設定を反映する（保存は呼び出し側で BroadcastSettingsStore を使う）。
  ///
  /// 連続呼び出しを直列化し、実行中は最新の設定を保留する。
  Future<void> updateBroadcastSettings(BroadcastSettings next) async {
    _pendingBroadcastSettings = next;
    if (_updatingBroadcastSettings) return;
    _updatingBroadcastSettings = true;
    try {
      while (_pendingBroadcastSettings != null) {
        final target = _pendingBroadcastSettings!;
        _pendingBroadcastSettings = null;
        await _applyBroadcastSettings(target);
      }
    } finally {
      _updatingBroadcastSettings = false;
    }
  }

  Future<void> _applyBroadcastSettings(BroadcastSettings next) async {
    final prev = _broadcastSettings();
    _setBroadcastSettings(next);
    // 配信中・開始処理中のカメラが無効化されたら、勝手に別の向きへ切り替えず停止する。
    final activeCameraFacing = _activeOrStartingCameraFacing();
    if (activeCameraFacing != null &&
        !next.isCameraFacingEnabled(activeCameraFacing)) {
      // 配信設定の反映（および呼び出し元）をカメラ停止待ちで遅らせない。
      // 停止要求は同期的に立ち、実際の解放はカメラ操作の直列キューで進む。
      unawaited(
        _setCameraEnabled(false).catchError((Object e, StackTrace s) {
          log('voice').warning('カメラの自動停止に失敗しました', e, s);
        }),
      );
    }
    // カメラ配信中にビットレート設定が変わったら、現在の回線に対応する
    // 送信エンコーディングへ即時反映する（解像度の変更は次回開始時）。
    if (_cameraActive() &&
        (prev.cameraWifiQuality.bitrateKbps !=
                next.cameraWifiQuality.bitrateKbps ||
            prev.cameraMobileQuality.bitrateKbps !=
                next.cameraMobileQuality.bitrateKbps)) {
      await _applyCameraEncoding(next);
    }
    // 画面共有中にフレームレート・ビットレートが変わったら、次回の開始を待たずに
    // 送信エンコーディングへ即時反映する。ただしネイティブのキャプチャ FPS は
    // 開始時に固定されるため、フレームレートは開始時の値以下への引き下げのみ効く。
    // 解像度・システム音声の有無・カーソル表示・コーデック・FPS の引き上げは
    // 次回開始時に反映される。
    if (_screenShareSharing() &&
        (prev.screenShareFps != next.screenShareFps ||
            prev.screenShareBitrateKbps != next.screenShareBitrateKbps)) {
      await _applyScreenShareEncoding(next);
    }
  }

  Future<lk.MediaDevice?> findDevice(String id, {required bool input}) async {
    if (!_isAudioBackendAvailable()) return null;
    try {
      final list = input
          ? await (_audioInputs ?? lk.Hardware.instance.audioInputs)()
          : await (_audioOutputs ?? lk.Hardware.instance.audioOutputs)();
      for (final d in list) {
        if (d.deviceId == id) return d;
      }
    } on Object catch (e, s) {
      log('voice').warning('音声デバイスの検索に失敗しました', e, s);
    }
    return null;
  }

  /// 入出力デバイスの一覧。
  Future<List<VoiceAudioDevice>> listAudioDevices() async {
    if (!_isAudioBackendAvailable()) return const [];
    try {
      final all =
          await (_enumerateAudioDevices ??
              lk.Hardware.instance.enumerateDevices)();
      return [
        for (final d in all)
          if (d.kind == 'audioinput' || d.kind == 'audiooutput')
            VoiceAudioDevice(
              id: d.deviceId,
              label: d.label,
              isInput: d.kind == 'audioinput',
            ),
      ];
    } on Object catch (e, s) {
      log('voice').warning('音声デバイスの列挙に失敗しました', e, s);
      return const [];
    }
  }

  /// デバイスの抜き差し。
  Stream<void> get audioDevicesChanged => _isAudioBackendAvailable()
      ? lk.Hardware.instance.onDeviceChange.stream.map((_) {})
      : const Stream<void>.empty();

  /// 設定画面のマイクテストを始める（通話していなくても使える）。
  Future<void> startMicTest() => _micMeter.startMicTest();

  Future<void> stopMicTest() => _micMeter.stopMicTest();
}
