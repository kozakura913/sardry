// SoLoudVoiceSoundEffectPlayer の初期化直列化・破棄競合・再初期化のテスト。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/voice_sound_effect.dart';
import 'package:sardry/features/voice/voice_sound_effect_player.dart';

class _FakeAudioBackend implements VoiceSoundEffectAudioBackend {
  @override
  bool isInitialized = false;

  int initCalls = 0;
  int loadCalls = 0;
  final List<String> loadedPaths = [];
  final List<({Object source, double volume})> plays = [];
  final List<Object> disposedSources = [];

  Completer<void>? initGate;
  Completer<void>? loadGate;

  @override
  Future<void> init() async {
    initCalls++;
    final gate = initGate;
    if (gate != null) await gate.future;
    isInitialized = true;
  }

  @override
  Future<Object> loadAsset(String assetPath) async {
    loadCalls++;
    final gate = loadGate;
    if (gate != null) await gate.future;
    loadedPaths.add(assetPath);
    return Object();
  }

  @override
  void play(Object source, {required double volume}) {
    plays.add((source: source, volume: volume));
  }

  @override
  Future<void> disposeSource(Object source) async {
    disposedSources.add(source);
  }
}

void main() {
  group('soundEffectVolumeToLinearGain', () {
    test('0.0〜1.0 の知覚音量を 3 乗カーブでリニアゲインに変換し範囲外はクランプする', () {
      expect(soundEffectVolumeToLinearGain(-0.5), 0.0);
      expect(soundEffectVolumeToLinearGain(0.0), 0.0);
      expect(soundEffectVolumeToLinearGain(0.1), closeTo(0.001, 1e-9));
      expect(soundEffectVolumeToLinearGain(0.5), closeTo(0.125, 1e-9));
      expect(soundEffectVolumeToLinearGain(1.0), 1.0);
      expect(soundEffectVolumeToLinearGain(1.5), 1.0);
      expect(soundEffectVolumeToLinearGain(double.infinity), 1.0);
      expect(soundEffectVolumeToLinearGain(double.negativeInfinity), 0.0);
      expect(soundEffectVolumeToLinearGain(double.nan), 1.0);
    });
  });

  test('無音・非有限値・極小値（3 乗アンダーフロー）では初期化も再生もしない', () async {
    final backend = _FakeAudioBackend();
    final player = SoLoudVoiceSoundEffectPlayer(backend: backend);

    for (final volume in [
      0.0,
      -0.1,
      double.nan,
      double.infinity,
      double.negativeInfinity,
      1e-120,
    ]) {
      await player.play(VoiceSoundEffect.join, volume: volume);
    }

    expect(backend.initCalls, 0);
    expect(backend.plays, isEmpty);
    await player.dispose();
  });

  test('並行 play でも init とアセットロードは 1 回だけ行う', () async {
    final backend = _FakeAudioBackend();
    final player = SoLoudVoiceSoundEffectPlayer(backend: backend);

    await Future.wait([
      player.play(VoiceSoundEffect.join, volume: 1.0),
      player.play(VoiceSoundEffect.streamStart, volume: 0.5),
    ]);

    expect(backend.initCalls, 1);
    expect(backend.loadCalls, VoiceSoundEffect.values.length);
    expect(backend.loadedPaths.toSet(), {
      for (final effect in VoiceSoundEffect.values) effect.assetPath,
    });
    expect(backend.plays.length, 2);
    expect(backend.plays.map((p) => p.volume), containsAll([1.0, 0.125]));

    await player.dispose();
  });

  test('初回初期化の await 中に dispose されたら init を呼ばない', () async {
    final backend = _FakeAudioBackend();
    final player = SoLoudVoiceSoundEffectPlayer(backend: backend);

    final playFuture = player.play(VoiceSoundEffect.join, volume: 1.0);
    final disposeFuture = player.dispose();
    await Future.wait([playFuture, disposeFuture]);

    expect(backend.initCalls, 0);
    expect(backend.loadCalls, 0);
    expect(backend.plays, isEmpty);
  });

  test('init の await 中に dispose されたら音源をロード・再生しない', () async {
    final backend = _FakeAudioBackend()..initGate = Completer<void>();
    final player = SoLoudVoiceSoundEffectPlayer(backend: backend);

    final playFuture = player.play(VoiceSoundEffect.join, volume: 1.0);
    await Future<void>.delayed(Duration.zero);
    expect(backend.initCalls, 1);

    final disposeFuture = player.dispose();
    backend.initGate!.complete();
    await Future.wait([playFuture, disposeFuture]);

    expect(backend.loadCalls, 0);
    expect(backend.plays, isEmpty);
  });

  test('外部でエンジンが停止したら再初期化してロードし直す', () async {
    final backend = _FakeAudioBackend();
    final player = SoLoudVoiceSoundEffectPlayer(backend: backend);

    await player.play(VoiceSoundEffect.join, volume: 1.0);
    expect(backend.initCalls, 1);
    expect(backend.loadCalls, VoiceSoundEffect.values.length);

    backend.isInitialized = false;
    await player.play(VoiceSoundEffect.leave, volume: 1.0);

    expect(backend.initCalls, 2);
    expect(backend.loadCalls, VoiceSoundEffect.values.length * 2);
    expect(backend.plays.length, 2);

    await player.dispose();
  });

  test('dispose でロード済み音源を解放し、以後は再生しない', () async {
    final backend = _FakeAudioBackend();
    final player = SoLoudVoiceSoundEffectPlayer(backend: backend);

    await player.play(VoiceSoundEffect.join, volume: 1.0);
    expect(backend.disposedSources, isEmpty);

    await player.dispose();
    expect(backend.disposedSources.length, VoiceSoundEffect.values.length);

    await player.play(VoiceSoundEffect.leave, volume: 1.0);
    expect(backend.plays.length, 1);
  });
}
