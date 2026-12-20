// 画面共有（配信）の独立音声トラックの音量・ローカルミュートの永続化。

import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging.dart';
import 'voice_models.dart';

part 'stream_audio_settings.freezed.dart';

/// 配信 1 本分の音声設定。
///
/// 音量は参加者マイクと同じ 0.0〜2.0（1.0 = 100%）。
@freezed
class StreamAudioSettings with _$StreamAudioSettings {
  const StreamAudioSettings({
    this.volume = kDefaultParticipantVolume,
    this.muted = false,
  });

  final double volume;

  /// この端末だけで配信音声をミュートしているか。
  final bool muted;

  /// 既定値（100%・ミュート解除）で、保存する必要がないか。
  bool get isDefault => !muted && volume == kDefaultParticipantVolume;

  Map<String, Object?> toJson() => {'volume': volume, 'muted': muted};

  /// 保存済み JSON から復元する。型が合わないフィールドは例外にせず既定値を使う。
  factory StreamAudioSettings.fromJson(Map<String, Object?> json) {
    final rawVolume = json['volume'];
    final double volume;
    if (rawVolume is num) {
      volume = clampParticipantVolume(rawVolume.toDouble());
    } else {
      if (rawVolume != null) {
        log('voice').fine(
          '配信音声設定の volume の型が不正なため既定値を使います: '
          '${rawVolume.runtimeType}',
        );
      }
      volume = kDefaultParticipantVolume;
    }
    final rawMuted = json['muted'];
    final bool muted;
    if (rawMuted is bool) {
      muted = rawMuted;
    } else {
      if (rawMuted != null) {
        log('voice').fine(
          '配信音声設定の muted の型が不正なため既定値を使います: '
          '${rawMuted.runtimeType}',
        );
      }
      muted = false;
    }
    return StreamAudioSettings(volume: volume, muted: muted);
  }
}

/// 配信音声の設定を shared_preferences に保存する。
///
/// キーは配信 ID（`'$userId|$deviceId|screenShare'`）。
/// 読み書きに失敗しても例外は投げない（通話や UI を止めないためログだけ残す）。
class StreamAudioSettingsStore {
  const StreamAudioSettingsStore();

  static const _key = 'voice_stream_audio.v1';

  Future<Map<String, StreamAudioSettings>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        log('voice').warning('保存された配信音声設定が JSON オブジェクトではないため無視します');
        return const {};
      }
      final streams = decoded['streams'];
      if (streams is! Map) {
        log('voice').warning('保存された配信音声設定に streams が無いため無視します');
        return const {};
      }
      final out = <String, StreamAudioSettings>{};
      for (final entry in streams.entries) {
        final streamId = entry.key;
        final value = entry.value;
        if (streamId is! String || value is! Map) {
          log('voice').fine('配信音声設定のエントリが不正なため無視します: $streamId');
          continue;
        }
        out[streamId] = StreamAudioSettings.fromJson(
          value.cast<String, Object?>(),
        );
      }
      return out;
    } on Object catch (e) {
      log('voice').warning('保存された配信音声設定の読み込みに失敗しました', e);
      return const {};
    }
  }

  Future<void> save(Map<String, StreamAudioSettings> settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final streams = <String, Object?>{};
      for (final entry in settings.entries) {
        // 既定値のエントリは保存しない（保存データの肥大化を防ぐ）。
        if (entry.value.isDefault) continue;
        streams[entry.key] = entry.value.toJson();
      }
      await prefs.setString(_key, jsonEncode({'streams': streams}));
    } on Object catch (e) {
      log('voice').warning('配信音声設定の保存に失敗しました', e);
    }
  }
}
