// 通話の効果音を鳴らす条件と、映像配信の差分（ベースライン）を管理する。

// 公開引数名を読みやすく保つため、private フィールドへの代入には
// initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import '../../../core/logging.dart';
import '../audio_settings.dart';
import '../voice_models.dart';
import '../voice_sound_effect.dart';
import '../voice_sound_effect_player.dart';
import 'voice_identity.dart';

/// 通話イベントに応じて効果音の再生を判断する協調クラス。
///
/// 音量とプレイヤーはコールバック・注入で受け取り、`VoiceController` を
/// 肥大化させない。再生は非同期で行い、失敗しても呼び出し側へ例外を投げない。
class VoiceSoundEffectController {
  VoiceSoundEffectController({
    required VoiceSoundEffectPlayer player,
    required double Function() volume,
  }) : _player = player,
       _volume = volume;

  final VoiceSoundEffectPlayer _player;
  final double Function() _volume;

  /// 直近で認識した映像配信 ID の集合。null は未確立。
  Set<String>? _streamBaseline;

  /// 直近で認識した通話参加者キー（`userId|deviceId`）の集合。null は未確立。
  Set<String>? _participantBaseline;

  /// 自分自身の参加者キー。参加・退出差分から除外する。
  String? _localParticipantKey;

  /// 通話中（配信・参加者差分を追跡中）か。teardown 後は false のまま保つ。
  bool _inCall = false;
  bool _disposed = false;

  /// 通話への接続に成功した（初回接続）。参加音を鳴らし、現在の配信と
  /// 参加者をベースラインとして静かに登録する。
  void onConnected({
    required Iterable<String> streamIds,
    Iterable<String> participantKeys = const [],
    String? localParticipantKey,
  }) {
    _inCall = true;
    _streamBaseline = streamIds.toSet();
    _participantBaseline = participantKeys.toSet();
    _localParticipantKey = localParticipantKey;
    _play(VoiceSoundEffect.join);
  }

  /// 再接続が完了した。参加音は鳴らさず、現在の配信と参加者をベースラインとして
  /// 静かに再登録する。
  void onReconnected({
    required Iterable<String> streamIds,
    Iterable<String> participantKeys = const [],
    String? localParticipantKey,
  }) {
    _inCall = true;
    _streamBaseline = streamIds.toSet();
    _participantBaseline = participantKeys.toSet();
    _localParticipantKey = localParticipantKey;
  }

  /// 通話から退出する。[explicit] が true で、接続中または再接続中だった場合だけ
  /// 退出音を鳴らす。参加失敗・切断・dispose では false を渡す。
  void onLeave({
    required bool explicit,
    required VoiceConnectionStatus status,
  }) {
    final wasInCall = _inCall;
    final wasConnected =
        status == VoiceConnectionStatus.connected ||
        status == VoiceConnectionStatus.reconnecting;
    _inCall = false;
    _streamBaseline = null;
    _participantBaseline = null;
    _localParticipantKey = null;
    if (explicit && wasInCall && wasConnected) {
      _play(VoiceSoundEffect.leave);
    }
  }

  /// teardown 時に通話中フラグとベースラインを静かに破棄する（end 音は鳴らさない）。
  void reset() {
    _inCall = false;
    _streamBaseline = null;
    _participantBaseline = null;
    _localParticipantKey = null;
  }

  /// 現在の通話参加者一覧とベースラインの差分から参加音・退出音を鳴らす。
  ///
  /// 自分自身の参加者キーは差分から除外する。通話中でないときや接続済みでない
  /// とき（再接続中など）は差分判定をしない。
  void updateParticipants(
    Iterable<String> participantKeys, {
    required VoiceConnectionStatus status,
    String? localParticipantKey,
  }) {
    if (!_inCall || status != VoiceConnectionStatus.connected) return;
    if (localParticipantKey != null) {
      _localParticipantKey = localParticipantKey;
    }
    final next = participantKeys.toSet();
    final baseline = _participantBaseline;
    if (baseline == null) {
      _participantBaseline = next;
      return;
    }
    final joined = next.difference(baseline);
    final left = baseline.difference(next);
    final localKey = _localParticipantKey;
    if (localKey != null) {
      joined.remove(localKey);
      left.remove(localKey);
    }
    // ID 解決の遅延で参加者一覧に現れただけの参加者（既に配信ベースラインに
    // 存在する）では参加音を鳴らさない。
    final streamBaseline = _streamBaseline;
    if (streamBaseline != null) {
      joined.removeWhere(
        (key) => streamBaseline.any((id) => id.startsWith('$key|')),
      );
    }
    _participantBaseline = next;
    if (joined.isNotEmpty) _play(VoiceSoundEffect.join);
    if (left.isNotEmpty) _play(VoiceSoundEffect.leave);
  }

  /// 現在の映像配信一覧とベースラインの差分から開始音・終了音を鳴らす。
  ///
  /// 通話中でないとき（teardown 後）や接続済みでないとき（再接続中など）は
  /// 差分判定をしない。
  void updateStreams(
    Iterable<String> streamIds, {
    required VoiceConnectionStatus status,
  }) {
    if (!_inCall || status != VoiceConnectionStatus.connected) return;
    final next = streamIds.toSet();
    final baseline = _streamBaseline;
    if (baseline == null) {
      _streamBaseline = next;
      return;
    }
    final started = next.difference(baseline).isNotEmpty;
    final ended = baseline.difference(next).isNotEmpty;
    _streamBaseline = next;
    if (started) _play(VoiceSoundEffect.streamStart);
    if (ended) _play(VoiceSoundEffect.streamEnd);
  }

  /// メンバーシップ解決でハッシュ化 ID が正規 ID に変わったときに、
  /// ベースラインの配信 ID も移行して誤った開始・終了音を防ぐ。
  void migrateStreamIds(Map<String, String> identityMap) {
    final baseline = _streamBaseline;
    if (baseline == null || identityMap.isEmpty) return;
    _streamBaseline = {
      for (final id in baseline) migrateStreamId(id, identityMap),
    };
  }

  void _play(VoiceSoundEffect effect) {
    if (_disposed) return;
    final volume = clampSoundEffectVolume(_volume());
    if (volume <= 0) return;
    unawaited(_playSafely(effect, volume));
  }

  Future<void> _playSafely(VoiceSoundEffect effect, double volume) async {
    try {
      await _player.play(effect, volume: volume);
    } on Object catch (e, st) {
      log('voice').warning('効果音の再生に失敗しました (${effect.name})', e, st);
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _inCall = false;
    _streamBaseline = null;
    _participantBaseline = null;
    _localParticipantKey = null;
    try {
      await _player.dispose();
    } on Object catch (e, st) {
      log('voice').warning('効果音プレイヤーの破棄に失敗しました', e, st);
    }
  }
}
