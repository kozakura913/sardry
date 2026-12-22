// ユーザー操作の状態（ミュート・スピーカーミュート・PTT）とリモート音声処理。

import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/logging.dart';
import '../audio_settings.dart';
import '../rtc/call_membership.dart';
import '../voice_models.dart';
import 'voice_audio_preferences.dart';
import 'voice_identity.dart' as voice_identity;
import 'voice_mic_meter_controller.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// ミュート・スピーカーミュート・PTT と、参加者音量・ノイズ除去・配信音声の
/// 適用を管理する。
///
/// `VoiceController` の通話状態・ルーム・設定はコールバック経由で毎回参照し、
/// キャッシュしない。状態の反映は `emit` や `rebuildParticipants` に委ねる。
class VoiceAudioControlController {
  VoiceAudioControlController({
    required VoiceAudioPreferences audioPreferences,
    required VoiceMicMeterController micMeter,
    required String deafenedAttribute,
    required AudioSettings Function() settings,
    required VoiceCallState Function() state,
    required void Function(VoiceCallState) emit,
    required Iterable<lk.Room> Function() allLkRooms,
    required lk.Room? Function() lkRoom,
    required lk.LocalAudioTrack? Function() micTrack,
    required String Function(String identity) keyForIdentity,
    required Set<String> Function() watchedStreamIds,
    required int Function() generation,
    required Future<void> Function() applyOwnKeyIndex,
    required void Function() syncTrackSubscriptions,
    required void Function() rebuildParticipants,
    void Function()? onVoiceFlagsChanged,
    required Future<void> Function(double volume, rtc.MediaStreamTrack track)
    applyRemoteVolume,
    required Future<bool> Function(
      bool enabled,
      rtc.MediaStreamTrack track, {
      double volume,
    })
    applyRemoteNoiseSuppression,
  }) : _audioPreferences = audioPreferences,
       _micMeter = micMeter,
       _deafenedAttribute = deafenedAttribute,
       _settings = settings,
       _state = state,
       _emit = emit,
       _allLkRooms = allLkRooms,
       _lkRoom = lkRoom,
       _micTrack = micTrack,
       _keyForIdentity = keyForIdentity,
       _watchedStreamIds = watchedStreamIds,
       _generation = generation,
       _applyOwnKeyIndex = applyOwnKeyIndex,
       _syncTrackSubscriptions = syncTrackSubscriptions,
       _rebuildParticipants = rebuildParticipants,
       _onVoiceFlagsChanged = onVoiceFlagsChanged,
       _applyRemoteVolume = applyRemoteVolume,
       _applyRemoteNoiseSuppression = applyRemoteNoiseSuppression;

  final VoiceAudioPreferences _audioPreferences;
  final VoiceMicMeterController _micMeter;
  final String _deafenedAttribute;
  final AudioSettings Function() _settings;
  final VoiceCallState Function() _state;
  final void Function(VoiceCallState) _emit;
  final Iterable<lk.Room> Function() _allLkRooms;
  final lk.Room? Function() _lkRoom;
  final lk.LocalAudioTrack? Function() _micTrack;
  final String Function(String identity) _keyForIdentity;
  final Set<String> Function() _watchedStreamIds;
  final int Function() _generation;
  final Future<void> Function() _applyOwnKeyIndex;
  final void Function() _syncTrackSubscriptions;
  final void Function() _rebuildParticipants;
  final void Function()? _onVoiceFlagsChanged;

  /// ネイティブへ変換済みのリニア振幅倍率（0.0〜2.0）を適用するコールバック。
  final Future<void> Function(double volume, rtc.MediaStreamTrack track)
  _applyRemoteVolume;

  /// ネイティブへノイズ除去と変換済みのリニア振幅倍率（0.0〜2.0）を適用するコールバック。
  final Future<bool> Function(
    bool enabled,
    rtc.MediaStreamTrack track, {
    double volume,
  })
  _applyRemoteNoiseSuppression;

  // _selfMuted / _deafened は join() のたびに設定の初期設定でリセットされる。
  bool _selfMuted = false;
  bool _deafened = false;
  bool _pttPressed = false;

  bool get selfMuted => _selfMuted;
  bool get deafened => _deafened;
  bool get pttPressed => _pttPressed;

  /// join() の開始時に初期ミュート状態へリセットする。
  void resetForJoin({required bool muted, required bool deafened}) {
    _selfMuted = muted;
    _deafened = deafened;
  }

  Future<void> setMuted(bool muted) async {
    _selfMuted = muted;
    if (!muted && _deafened) {
      // Discord と同じく、スピーカーミュート中にマイクを戻したら両方解除する。
      await setDeafened(false);
      return;
    }
    _emit(_state().copyWith(selfMuted: muted));
    await applyTransmit();
    await _micMeter.update();
    _rebuildParticipants();
    _onVoiceFlagsChanged?.call();
  }

  Future<void> setDeafened(bool deafened) async {
    _deafened = deafened;
    _emit(_state().copyWith(selfMuted: _selfMuted, selfDeafened: deafened));
    for (final r in _allLkRooms()) {
      for (final p in r.remoteParticipants.values) {
        for (final pub in p.audioTrackPublications) {
          final t = pub.track;
          if (t != null) {
            await applyRemoteAudio(p.identity, t, source: pub.source);
          }
        }
      }
    }
    _syncTrackSubscriptions();
    await publishDeafenedAttribute();
    await applyTransmit();
    await _micMeter.update();
    _rebuildParticipants();
    _onVoiceFlagsChanged?.call();
  }

  Future<void> publishDeafenedAttribute() async {
    final local = _lkRoom()?.localParticipant;
    if (local == null) return;
    try {
      await local.setAttributes({
        _deafenedAttribute: _deafened ? 'true' : 'false',
      });
    } on Object {
      // JWT に属性更新の権限が無い場合は共有できないだけ。
    }
  }

  /// PTT キーの押下状態。入力モードが PTT のときだけ送信に影響する。
  void setPttPressed(bool pressed) {
    if (_pttPressed == pressed) return;
    _pttPressed = pressed;
    _emit(_state().copyWith(pttPressed: pressed));
    unawaited(applyTransmit());
  }

  /// 参加者ごとの再生音量（0.0〜2.0、1.0 = 100%）。マイク音声のみを対象とする。
  Future<void> setParticipantVolume(
    String userId,
    String deviceId,
    double volume,
  ) async {
    final v = clampParticipantVolume(volume);
    final gain = participantVolumeToLinearGain(v);
    final key = '$userId|$deviceId';
    _audioPreferences.setParticipantVolume(key, v);
    if (!_deafened) {
      for (final r in _allLkRooms()) {
        for (final p in r.remoteParticipants.values) {
          if (_keyForIdentity(p.identity) != key) continue;
          for (final pub in p.audioTrackPublications) {
            if (pub.source == lk.TrackSource.screenShareAudio) continue;
            final t = pub.track;
            if (t == null) continue;
            try {
              await _applyRemoteVolume(gain, t.mediaStreamTrack);
            } on Object {
              // 非対応のプラットフォーム。
            }
          }
        }
      }
    }
    _rebuildParticipants();
  }

  /// 指定ユーザーに対する実効ノイズ除去設定（個別設定 > 全ユーザー既定値）。
  bool effectiveParticipantNoiseSuppression(String userId) =>
      _audioPreferences.participantNsOverride(userId) ??
      _settings().defaultRemoteNoiseSuppression;

  /// ユーザー単位のノイズ除去（RNNoise）を切り替える。マイク音声のみを対象とする。
  Future<void> setParticipantNoiseSuppression(
    String userId,
    String deviceId,
    bool enabled,
  ) async {
    _audioPreferences.updateParticipantNsOverride(
      userId,
      enabled,
      defaultValue: _settings().defaultRemoteNoiseSuppression,
    );
    if (!_deafened) {
      await applyNoiseSuppressionToUserRooms(userId);
    }
    _rebuildParticipants();
  }

  /// 保存済みのユーザー別ノイズ除去オーバーライドを復元する。
  Future<void> restoreParticipantNoiseSuppressionPreferences() =>
      _audioPreferences.restoreParticipantNoiseSuppressionPreferences();

  Future<void> applyNoiseSuppressionToUserRooms(String userId) async {
    final nsEnabled = effectiveParticipantNoiseSuppression(userId);
    for (final r in _allLkRooms()) {
      for (final p in r.remoteParticipants.values) {
        final participantKey = _keyForIdentity(p.identity);
        if (voice_identity.userIdFromParticipantKey(participantKey) != userId) {
          continue;
        }
        final v = _audioPreferences.participantVolume(participantKey);
        for (final pub in p.audioTrackPublications) {
          if (pub.source == lk.TrackSource.screenShareAudio) continue;
          final t = pub.track;
          if (t == null) continue;
          await applyRemoteMicAudioProcessing(
            t.mediaStreamTrack,
            volume: v,
            noiseSuppression: nsEnabled,
          );
        }
      }
    }
  }

  Future<void> applyNoiseSuppressionToAllRooms() async {
    if (_deafened) return;
    for (final r in _allLkRooms()) {
      for (final p in r.remoteParticipants.values) {
        final participantKey = _keyForIdentity(p.identity);
        final userId = voice_identity.userIdFromParticipantKey(participantKey);
        final v = _audioPreferences.participantVolume(participantKey);
        final nsEnabled = effectiveParticipantNoiseSuppression(userId);
        for (final pub in p.audioTrackPublications) {
          if (pub.source == lk.TrackSource.screenShareAudio) continue;
          final t = pub.track;
          if (t == null) continue;
          await applyRemoteMicAudioProcessing(
            t.mediaStreamTrack,
            volume: v,
            noiseSuppression: nsEnabled,
          );
        }
      }
    }
  }

  /// メンバーシップより先にハッシュ化 ID の音声トラックを受信していた場合に
  /// 個別音量・ノイズ除去（マイク）および配信音声ミュート（画面共有）を再適用する。
  Future<void> reapplyRemoteAudioStates(
    int gen,
    List<RtcCallMembership> memberships,
  ) async {
    if (gen != _generation() || _deafened) return;
    final idMap = voice_identity.buildIdentityKeyMap(memberships);
    for (final r in _allLkRooms()) {
      for (final p in r.remoteParticipants.values) {
        if (gen != _generation() || _deafened) return;
        final participantKey = voice_identity.lookupIdentityKey(
          p.identity,
          idMap,
        );
        final userId = voice_identity.userIdFromParticipantKey(participantKey);
        final v = _audioPreferences.participantVolume(participantKey);
        final nsEnabled = effectiveParticipantNoiseSuppression(userId);
        for (final pub in p.audioTrackPublications) {
          final t = pub.track;
          if (t == null) continue;
          if (pub.source == lk.TrackSource.screenShareAudio) {
            await applyRemoteAudio(p.identity, t, source: pub.source);
            continue;
          }
          await applyRemoteMicAudioProcessing(
            t.mediaStreamTrack,
            volume: v,
            noiseSuppression: nsEnabled,
          );
        }
      }
    }
  }

  Future<void> applyRemoteAudio(
    String identity,
    lk.RemoteAudioTrack track, {
    required lk.TrackSource source,
  }) async {
    try {
      final participantKey = _keyForIdentity(identity);
      if (source == lk.TrackSource.screenShareAudio) {
        final streamId = '$participantKey|${VoiceVideoSource.screenShare.name}';
        if (_deafened ||
            !_watchedStreamIds().contains(streamId) ||
            _audioPreferences.isStreamAudioMuted(streamId)) {
          track.mediaStreamTrack.enabled = false;
          await track.disable();
          await _applyRemoteVolume(0, track.mediaStreamTrack);
        } else {
          track.mediaStreamTrack.enabled = true;
          await track.enable();
          final v =
              _audioPreferences.streamAudioVolume(streamId) ??
              kDefaultParticipantVolume;
          await _applyRemoteVolume(
            participantVolumeToLinearGain(v),
            track.mediaStreamTrack,
          );
        }
        return;
      }
      if (_deafened) {
        track.mediaStreamTrack.enabled = false;
        await track.disable();
        await _applyRemoteVolume(0, track.mediaStreamTrack);
      } else {
        track.mediaStreamTrack.enabled = true;
        await track.enable();
        final v = _audioPreferences.participantVolume(participantKey);
        final userId = voice_identity.userIdFromParticipantKey(participantKey);
        final nsEnabled = effectiveParticipantNoiseSuppression(userId);
        await applyRemoteMicAudioProcessing(
          track.mediaStreamTrack,
          volume: v ?? kDefaultParticipantVolume,
          noiseSuppression: nsEnabled,
        );
      }
    } on Object {
      // 破棄済みのトラックなど。
    }
  }

  /// リモートマイク音声へノイズ除去と知覚音量 [volume]（0.0〜2.0）を適用する。
  Future<void> applyRemoteMicAudioProcessing(
    rtc.MediaStreamTrack mediaTrack, {
    required double? volume,
    required bool noiseSuppression,
  }) async {
    final effectiveVolume = volume ?? kDefaultParticipantVolume;
    final gain = participantVolumeToLinearGain(effectiveVolume);
    try {
      await _applyRemoteNoiseSuppression(
        noiseSuppression,
        mediaTrack,
        volume: gain,
      );
    } on Object {
      // 非対応または破棄済み。
    }
    if (!noiseSuppression && volume != null) {
      try {
        await _applyRemoteVolume(gain, mediaTrack);
      } on Object {
        // 非対応または破棄済み。
      }
    }
  }

  /// メンバーシップ遅延到着でハッシュ化 ID が解決されたときに、
  /// 配信音声のミュート・音量・操作履歴を正規キーへ移行する。
  void migrateStreamAudioKeys(Map<String, String> identityMap) {
    final migrated = _audioPreferences.migrateStreamAudioKeys(identityMap);
    if (migrated.isNotEmpty) {
      for (final streamId in migrated) {
        unawaited(applyStreamAudioToRooms(streamId));
      }
      _syncTrackSubscriptions();
    }
  }

  /// 配信（画面共有）の独立音声トラックのみをローカルミュート／解除する。
  ///
  /// 配信者のマイク音声（`TrackSource.microphone`）には影響しない。
  Future<void> setStreamAudioMuted(String streamId, bool muted) async {
    _audioPreferences.setStreamAudioMuted(streamId, muted);
    await applyStreamAudioToRooms(streamId);
    _syncTrackSubscriptions();
    _rebuildParticipants();
  }

  /// 配信（画面共有）の独立音声トラックの再生音量（0.0〜2.0、1.0 = 100%）を設定する。
  ///
  /// 配信者のマイク音声（`TrackSource.microphone`）には影響しない。
  Future<void> setStreamAudioVolume(String streamId, double volume) async {
    _audioPreferences.setStreamAudioVolume(
      streamId,
      clampParticipantVolume(volume),
    );
    await applyStreamAudioToRooms(streamId);
    _rebuildParticipants();
  }

  /// 保存済みの配信音声設定（音量・ローカルミュート）を復元する。
  ///
  /// 既に購読中の画面共有音声があれば再適用し、参加者一覧にも反映する。
  /// 復元の完了前にユーザーが操作した設定は上書きしない。
  Future<void> restoreStreamAudioPreferences() =>
      _audioPreferences.restoreStreamAudioPreferences();

  Future<void> applyStreamAudioToRooms(String streamId) async {
    final suffix = '|${VoiceVideoSource.screenShare.name}';
    if (!streamId.endsWith(suffix)) return;
    final participantKey = streamId.substring(
      0,
      streamId.length - suffix.length,
    );
    for (final r in _allLkRooms()) {
      for (final p in r.remoteParticipants.values) {
        if (_keyForIdentity(p.identity) != participantKey) continue;
        for (final pub in p.audioTrackPublications) {
          if (pub.source != lk.TrackSource.screenShareAudio) continue;
          final t = pub.track;
          if (t != null) {
            await applyRemoteAudio(p.identity, t, source: pub.source);
          }
        }
      }
    }
  }

  bool gateOpen() => _settings().inputMode == VoiceInputMode.vad
      ? _micMeter.vadGateOpen
      : _pttPressed;

  /// ミュート・VAD・PTT を送信トラックに反映する。
  Future<void> applyTransmit() async {
    final effectiveMuted = _selfMuted || _deafened;
    final gateOpen = this.gateOpen();
    final track = _micTrack();
    if (track != null) {
      try {
        if (effectiveMuted) {
          if (!track.muted) await track.mute();
        } else {
          if (track.muted) {
            await track.unmute();
            if (_state().e2ee) await _applyOwnKeyIndex();
          }
          track.mediaStreamTrack.enabled = gateOpen;
        }
      } on Object catch (e) {
        // トラックが破棄された直後など。
        log('voice').fine('送信トラックの更新をスキップ: $e');
      }
    }
    final transmitting =
        track != null &&
        _state().status != VoiceConnectionStatus.disconnected &&
        !effectiveMuted &&
        gateOpen;
    if (transmitting != _state().transmitting) {
      log('voice').fine(
        '送信状態変更: transmitting=$transmitting mode=${_settings().inputMode.name} '
        'gateOpen=$gateOpen muted=$effectiveMuted',
      );
      _emit(_state().copyWith(transmitting: transmitting));
      _rebuildParticipants();
    }
  }
}
