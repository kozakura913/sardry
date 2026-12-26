// 配信音声・参加者ノイズ除去・参加者音量の永続設定管理。

import 'dart:async';

import '../../../core/logging.dart';
import '../participant_audio_settings.dart';
import '../stream_audio_settings.dart';
import '../voice_models.dart';
import 'voice_identity.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// 配信音声・参加者ノイズ除去・参加者音量の状態と永続化を管理する。
///
/// `VoiceController` の通話状態・ルーム・設定はコールバック経由で毎回参照し、
/// キャッシュしない。復元時の再適用や参加者一覧の更新は注入されたコールバックに委ねる。
class VoiceAudioPreferences {
  VoiceAudioPreferences({
    required StreamAudioSettingsStore streamAudioSettingsStore,
    required ParticipantNoiseSuppressionStore participantNoiseSuppressionStore,
    required Future<void> Function(String streamId) applyStreamAudioToRooms,
    required void Function() syncTrackSubscriptions,
    required void Function() rebuildParticipants,
    required bool Function() isDeafened,
    required Future<void> Function(String userId)
    applyNoiseSuppressionToUserRooms,
    Duration streamAudioSaveDebounce = const Duration(milliseconds: 200),
  }) : _streamAudioSettingsStore = streamAudioSettingsStore,
       _participantNoiseSuppressionStore = participantNoiseSuppressionStore,
       _applyStreamAudioToRooms = applyStreamAudioToRooms,
       _syncTrackSubscriptions = syncTrackSubscriptions,
       _rebuildParticipants = rebuildParticipants,
       _isDeafened = isDeafened,
       _applyNoiseSuppressionToUserRooms = applyNoiseSuppressionToUserRooms,
       _streamAudioSaveDebounce = streamAudioSaveDebounce;

  final StreamAudioSettingsStore _streamAudioSettingsStore;
  final ParticipantNoiseSuppressionStore _participantNoiseSuppressionStore;
  final Future<void> Function(String streamId) _applyStreamAudioToRooms;
  final void Function() _syncTrackSubscriptions;
  final void Function() _rebuildParticipants;
  final bool Function() _isDeafened;
  final Future<void> Function(String userId) _applyNoiseSuppressionToUserRooms;
  final Duration _streamAudioSaveDebounce;

  final Set<String> _mutedStreamAudios = {};
  final Map<String, double> _streamAudioVolumes = {};

  /// 配信音声設定の復元処理（多重起動防止のため Future を保持する）。
  Future<void>? _streamAudioRestore;
  bool _streamAudioRestoreStarted = false;
  bool _streamAudioRestored = false;

  /// 復元前にユーザーがミュートを操作した配信 ID。
  ///
  /// 解除は集合から消すだけなので、操作した事実を別に覚えておかないと
  /// 遅れて届いた保存値で再ミュートされてしまう。
  final Set<String> _streamAudioMutedTouched = {};

  Timer? _streamAudioSaveTimer;

  /// 配信音声設定の保存を直列化するための実行中 Future。
  Future<void>? _streamAudioSave;
  bool _streamAudioSavePending = false;

  final Map<String, double> _volumes = {};
  final Map<String, bool> _participantNoiseSuppressionOverrides = {};
  Future<void>? _participantNsRestore;
  bool _participantNsRestoreStarted = false;
  bool _participantNsRestored = false;
  final Set<String> _participantNsTouched = {};
  Timer? _participantNsSaveTimer;
  Future<void>? _participantNsSave;
  bool _participantNsSavePending = false;

  bool isStreamAudioMuted(String streamId) =>
      _mutedStreamAudios.contains(streamId);

  double? streamAudioVolume(String streamId) => _streamAudioVolumes[streamId];

  bool get hasStreamAudioState =>
      _mutedStreamAudios.isNotEmpty || _streamAudioVolumes.isNotEmpty;

  double? participantVolume(String participantKey) => _volumes[participantKey];

  bool? participantNsOverride(String userId) =>
      _participantNoiseSuppressionOverrides[userId];

  bool get hasParticipantNsOverrides =>
      _participantNoiseSuppressionOverrides.isNotEmpty;

  bool get hasAnyRemoteAudioCustomization =>
      _volumes.isNotEmpty || hasParticipantNsOverrides || hasStreamAudioState;

  /// 配信（画面共有）の独立音声トラックのみをローカルミュート／解除する。
  ///
  /// 復元が遅れて届いても、この操作を打ち消さないように操作履歴を記録する。
  void setStreamAudioMuted(String streamId, bool muted) {
    _streamAudioMutedTouched.add(streamId);
    if (muted) {
      _mutedStreamAudios.add(streamId);
    } else {
      _mutedStreamAudios.remove(streamId);
    }
    _scheduleStreamAudioSave();
  }

  /// 配信（画面共有）の独立音声トラックの再生音量（0.0〜2.0）を記録する。
  void setStreamAudioVolume(String streamId, double volume) {
    _streamAudioVolumes[streamId] = clampParticipantVolume(volume);
    _scheduleStreamAudioSave();
  }

  /// 参加者ごとの再生音量（0.0〜2.0）を記録する。
  void setParticipantVolume(String key, double volume) {
    _volumes[key] = volume;
  }

  /// ユーザー単位のノイズ除去オーバーライドを更新する。
  void updateParticipantNsOverride(
    String userId,
    bool enabled, {
    required bool defaultValue,
  }) {
    if (_participantNsRestoreStarted && !_participantNsRestored) {
      _participantNsTouched.add(userId);
    }
    if (enabled == defaultValue) {
      _participantNoiseSuppressionOverrides.remove(userId);
    } else {
      _participantNoiseSuppressionOverrides[userId] = enabled;
    }
    _scheduleParticipantNoiseSuppressionSave();
  }

  /// 保存済みのユーザー別ノイズ除去オーバーライドを復元する。
  Future<void> restoreParticipantNoiseSuppressionPreferences() =>
      _participantNsRestore ??=
          _restoreParticipantNoiseSuppressionPreferences();

  Future<void> _restoreParticipantNoiseSuppressionPreferences() async {
    _participantNsRestoreStarted = true;
    try {
      final saved = await _participantNoiseSuppressionStore.load();
      for (final entry in saved.entries) {
        if (_participantNsTouched.contains(entry.key)) continue;
        _participantNoiseSuppressionOverrides[entry.key] = entry.value;
      }
      if (!_isDeafened()) {
        for (final userId in saved.keys) {
          await _applyNoiseSuppressionToUserRooms(userId);
        }
      }
      _rebuildParticipants();
    } finally {
      _participantNsRestored = true;
      _participantNsTouched.clear();
      if (_participantNsSavePending) {
        _scheduleParticipantNoiseSuppressionSave();
      }
    }
  }

  void _scheduleParticipantNoiseSuppressionSave() {
    _participantNsSavePending = true;
    if (_participantNsRestoreStarted && !_participantNsRestored) return;
    if (_participantNsSave != null) return;
    _participantNsSaveTimer ??= Timer(const Duration(milliseconds: 200), () {
      _participantNsSaveTimer = null;
      _startParticipantNoiseSuppressionSave();
    });
  }

  void _startParticipantNoiseSuppressionSave() {
    if (!_participantNsSavePending) return;
    _participantNsSavePending = false;
    final snapshot = Map<String, bool>.of(
      _participantNoiseSuppressionOverrides,
    );
    late final Future<void> save;
    save = _participantNoiseSuppressionStore.save(snapshot).whenComplete(() {
      if (identical(_participantNsSave, save)) {
        _participantNsSave = null;
        if (_participantNsSavePending) {
          _startParticipantNoiseSuppressionSave();
        }
      }
    });
    _participantNsSave = save;
  }

  /// 進行中の復元・保存・保留中の保存が落ち着くまで待つ。
  Future<void> waitForParticipantNsSettled() async {
    if (_participantNsRestoreStarted && !_participantNsRestored) {
      await _participantNsRestore;
    }
    for (;;) {
      _participantNsSaveTimer?.cancel();
      _participantNsSaveTimer = null;
      final save = _participantNsSave;
      if (save != null) {
        await save;
        continue;
      }
      if (!_participantNsSavePending) break;
      _startParticipantNoiseSuppressionSave();
    }
  }

  /// 予約済みの保存をキャンセルして即座に書き込む（退出・終了時用）。
  Future<void> flushParticipantNoiseSuppressionSave() async {
    _participantNsSaveTimer?.cancel();
    _participantNsSaveTimer = null;
    await waitForParticipantNsSettled();
  }

  /// 保存済みの配信音声設定（音量・ローカルミュート）を復元する。
  ///
  /// 既に購読中の画面共有音声があれば再適用し、参加者一覧にも反映する。
  /// 復元の完了前にユーザーが操作した設定は上書きしない。
  Future<void> restoreStreamAudioPreferences() =>
      _streamAudioRestore ??= _restoreStreamAudioPreferences();

  Future<void> _restoreStreamAudioPreferences() async {
    _streamAudioRestoreStarted = true;
    try {
      final saved = await _streamAudioSettingsStore.load();
      for (final entry in saved.entries) {
        final setting = entry.value;
        // 復元前にユーザーが解除していた場合は、その操作を優先する。
        if (setting.muted && !_streamAudioMutedTouched.contains(entry.key)) {
          _mutedStreamAudios.add(entry.key);
        }
        // 復元前にユーザーが音量を変更していた場合は、その値を優先する。
        if (setting.volume != kDefaultParticipantVolume &&
            !_streamAudioVolumes.containsKey(entry.key)) {
          _streamAudioVolumes[entry.key] = setting.volume;
        }
      }
      // 復元より先に参加・購読していたトラックにも反映する。
      for (final streamId in saved.keys) {
        await _applyStreamAudioToRooms(streamId);
      }
      _syncTrackSubscriptions();
      _rebuildParticipants();
    } finally {
      _streamAudioRestored = true;
      _streamAudioMutedTouched.clear();
      // 復元中に保留したユーザー操作があれば、ここでまとめて保存する。
      if (_streamAudioSavePending) _scheduleStreamAudioSave();
    }
  }

  /// 現在の音量・ローカルミュートを保存用の設定にまとめる。
  ///
  /// 既定値（100%・ミュート解除）のエントリは含めない。
  Map<String, StreamAudioSettings> _streamAudioSettingsSnapshot() {
    final streamIds = <String>{
      ..._streamAudioVolumes.keys,
      ..._mutedStreamAudios,
    };
    final out = <String, StreamAudioSettings>{};
    for (final id in streamIds) {
      final setting = StreamAudioSettings(
        volume: _streamAudioVolumes[id] ?? kDefaultParticipantVolume,
        muted: _mutedStreamAudios.contains(id),
      );
      if (!setting.isDefault) out[id] = setting;
    }
    return out;
  }

  /// 保存を予約する。実行中の保存があれば、その完了後に最新状態を保存し直す。
  ///
  /// スライダーのドラッグなどで連続して呼ばれても、保存の順序が逆転しない。
  /// 復元完了までは保存しない（未復元のエントリを空のスナップショットで
  /// 上書きしてしまわないため）。
  void _scheduleStreamAudioSave() {
    _streamAudioSavePending = true;
    if (_streamAudioRestoreStarted && !_streamAudioRestored) return;
    if (_streamAudioSave != null) return;
    _streamAudioSaveTimer ??= Timer(_streamAudioSaveDebounce, () {
      _streamAudioSaveTimer = null;
      _startStreamAudioSave();
    });
  }

  /// メンバーシップ遅延到着でハッシュ化 ID が解決されたときに、
  /// 配信音声のミュート・音量・操作履歴を正規キーへ移行する。
  ///
  /// 返り値は再適用が必要な移行先の配信 ID 集合。
  Set<String> migrateStreamAudioKeys(Map<String, String> identityMap) {
    final migratedStreamIds = <String>{};
    if (identityMap.isEmpty) return migratedStreamIds;
    var streamAudioMigrated = false;
    if (_mutedStreamAudios.isNotEmpty) {
      final migrated = <String>{};
      for (final id in _mutedStreamAudios) {
        final next = migrateStreamId(id, identityMap);
        if (next != id) {
          streamAudioMigrated = true;
          migratedStreamIds.add(next);
        }
        migrated.add(next);
      }
      _mutedStreamAudios
        ..clear()
        ..addAll(migrated);
    }
    if (_streamAudioMutedTouched.isNotEmpty) {
      final migrated = <String>{
        for (final id in _streamAudioMutedTouched)
          migrateStreamId(id, identityMap),
      };
      _streamAudioMutedTouched
        ..clear()
        ..addAll(migrated);
    }
    if (_streamAudioVolumes.isNotEmpty) {
      // 挿入順に依存せず、ハッシュ化 ID 側（今回の通話での操作）で正規キー側を上書きする。
      final preserved = <String, double>{};
      final overrides = <String, double>{};
      for (final e in _streamAudioVolumes.entries) {
        final next = migrateStreamId(e.key, identityMap);
        if (next != e.key) {
          streamAudioMigrated = true;
          migratedStreamIds.add(next);
          overrides[next] = e.value;
        } else {
          preserved[e.key] = e.value;
        }
      }
      _streamAudioVolumes
        ..clear()
        ..addAll(preserved)
        ..addAll(overrides);
    }
    // 正規化したキーを保存データにも反映する。
    if (streamAudioMigrated) {
      _scheduleStreamAudioSave();
    }
    return migratedStreamIds;
  }

  void _startStreamAudioSave() {
    _streamAudioSaveTimer?.cancel();
    _streamAudioSaveTimer = null;
    if (_streamAudioSave != null) return;
    _streamAudioSave = _runStreamAudioSave();
  }

  Future<void> _runStreamAudioSave() async {
    try {
      while (_streamAudioSavePending) {
        _streamAudioSavePending = false;
        await _streamAudioSettingsStore.save(_streamAudioSettingsSnapshot());
      }
    } on Object catch (e) {
      log('voice').warning('配信音声設定の保存に失敗しました', e);
    } finally {
      _streamAudioSave = null;
    }
    // 保存中に新しい変更が来ていたら、改めて保存を予約する。
    if (_streamAudioSavePending) _scheduleStreamAudioSave();
  }

  /// 予約済みの保存をキャンセルして即座に書き込む（退出・終了時用）。
  Future<void> flushStreamAudioSave() async {
    final restore = _streamAudioRestore;
    if (restore != null) await restore;
    for (;;) {
      _streamAudioSaveTimer?.cancel();
      _streamAudioSaveTimer = null;
      final save = _streamAudioSave;
      if (save != null) {
        await save;
        continue;
      }
      if (!_streamAudioSavePending) break;
      _startStreamAudioSave();
    }
  }
}
