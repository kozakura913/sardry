// 効果音の再生バックエンド。

import 'dart:async';

import 'package:flutter_soloud/flutter_soloud.dart';

import '../../core/logging.dart';
import 'audio_settings.dart';
import 'voice_sound_effect.dart';

/// 効果音を再生するバックエンド。
///
/// 再生失敗は通話・配信処理を壊さないよう実装側で握りつぶしてログに残す。
abstract class VoiceSoundEffectPlayer {
  /// [effect] を知覚音量 [volume]（0.0〜1.0）で再生する。
  Future<void> play(VoiceSoundEffect effect, {required double volume});

  /// 保持している音源を解放する。
  Future<void> dispose();
}

/// 何も再生しない実装。テストや音声バックエンドが無い環境で使う。
class NoopVoiceSoundEffectPlayer implements VoiceSoundEffectPlayer {
  const NoopVoiceSoundEffectPlayer();

  @override
  Future<void> play(VoiceSoundEffect effect, {required double volume}) async {}

  @override
  Future<void> dispose() async {}
}

/// 効果音再生に使うオーディオエンジンの抽象（テスト差し替え用）。
abstract class VoiceSoundEffectAudioBackend {
  bool get isInitialized;
  Future<void> init();
  Future<Object> loadAsset(String assetPath);

  /// ロード済み音源をリニア振幅倍率 [volume]（変換済み、0.0〜1.0）で再生する。
  void play(Object source, {required double volume});
  Future<void> disposeSource(Object source);
}

class _FlutterSoLoudBackend implements VoiceSoundEffectAudioBackend {
  SoLoud get _soloud => SoLoud.instance;

  @override
  bool get isInitialized => _soloud.isInitialized;

  @override
  Future<void> init() => _soloud.init();

  @override
  Future<Object> loadAsset(String assetPath) => _soloud.loadAsset(assetPath);

  @override
  void play(Object source, {required double volume}) {
    _soloud.play(source as AudioSource, volume: volume);
  }

  @override
  Future<void> disposeSource(Object source) =>
      _soloud.disposeSource(source as AudioSource);
}

/// `flutter_soloud` を使う実装。
///
/// 初回再生時に遅延初期化し、全効果音のアセットをロードしてキャッシュする。
/// 初期化・ロード・再生の失敗はログに記録するだけで例外を投げない。
class SoLoudVoiceSoundEffectPlayer implements VoiceSoundEffectPlayer {
  SoLoudVoiceSoundEffectPlayer({VoiceSoundEffectAudioBackend? backend})
    : _backend = backend ?? _FlutterSoLoudBackend();

  final VoiceSoundEffectAudioBackend _backend;
  Future<void>? _initialization;
  final Map<VoiceSoundEffect, Object> _sources = {};
  bool _disposed = false;

  bool get _hasAllSources =>
      VoiceSoundEffect.values.every(_sources.containsKey);

  Future<void> _disposeLoadedSources() async {
    final sources = _sources.values.toList();
    _sources.clear();
    if (!_backend.isInitialized) return;
    for (final source in sources) {
      try {
        await _backend.disposeSource(source);
      } on Object catch (e) {
        log('voice').fine('効果音の解放をスキップ: $e');
      }
    }
  }

  Future<void> _ensureInitialized() async {
    while (true) {
      final existing = _initialization;
      if (existing != null) {
        try {
          await existing;
        } on Object {
          if (identical(_initialization, existing)) _initialization = null;
          rethrow;
        }
        if (!identical(_initialization, existing)) continue;
        if (_backend.isInitialized && _hasAllSources) return;
        // 外部要因でエンジンが停止したり音源が欠けたりした場合は作り直す。
      } else if (_backend.isInitialized && _hasAllSources) {
        return;
      }
      if (_disposed) return;
      // await より前に Future を設定し、並行呼び出しを同じ初期化に相乗りさせる。
      final future = _disposeAndInitialize();
      _initialization = future;
      try {
        await future;
      } on Object {
        if (identical(_initialization, future)) _initialization = null;
        rethrow;
      }
      return;
    }
  }

  Future<void> _disposeAndInitialize() async {
    if (_disposed) return;
    await _disposeLoadedSources();
    if (_disposed) return;
    await _initialize();
  }

  Future<void> _initialize() async {
    if (_disposed) return;
    try {
      if (!_backend.isInitialized) {
        await _backend.init();
        if (_disposed) return;
      }
      for (final effect in VoiceSoundEffect.values) {
        if (_disposed) break;
        _sources[effect] = await _backend.loadAsset(effect.assetPath);
      }
      if (_disposed) await _disposeLoadedSources();
    } on Object {
      await _disposeLoadedSources();
      rethrow;
    }
  }

  @override
  Future<void> play(VoiceSoundEffect effect, {required double volume}) async {
    if (_disposed || !volume.isFinite || volume <= 0) return;
    final gain = soundEffectVolumeToLinearGain(volume);
    if (gain <= 0) return;
    try {
      await _ensureInitialized();
      if (_disposed) return;
      final source = _sources[effect];
      if (source == null) return;
      _backend.play(source, volume: gain);
    } on Object catch (e, st) {
      log('voice').warning('効果音の再生に失敗しました (${effect.name})', e, st);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final init = _initialization;
    if (init != null) {
      try {
        await init;
      } on Object {
        // 初期化に失敗していた場合は解放するものがない。
      }
    }
    await _disposeLoadedSources();
    _initialization = null;
  }
}
