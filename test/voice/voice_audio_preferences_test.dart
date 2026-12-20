// VoiceAudioPreferences の保存直列化・移行・待機の単体テスト。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/controller/voice_audio_preferences.dart';
import 'package:sardry/features/voice/participant_audio_settings.dart';
import 'package:sardry/features/voice/stream_audio_settings.dart';

class _FakeStreamAudioSettingsStore extends StreamAudioSettingsStore {
  _FakeStreamAudioSettingsStore([
    Map<String, StreamAudioSettings> initial = const {},
  ]) : saved = {...initial};

  final Map<String, StreamAudioSettings> saved;
  final List<Completer<void>> saveStarted = [];
  final List<Completer<void>> saveGates = [];
  int saveCount = 0;

  @override
  Future<Map<String, StreamAudioSettings>> load() async => {...saved};

  @override
  Future<void> save(Map<String, StreamAudioSettings> settings) async {
    final index = saveCount++;
    if (index < saveStarted.length) saveStarted[index].complete();
    if (index < saveGates.length) await saveGates[index].future;
    saved
      ..clear()
      ..addAll(settings);
  }
}

class _FakeParticipantNoiseSuppressionStore
    extends ParticipantNoiseSuppressionStore {
  _FakeParticipantNoiseSuppressionStore([Map<String, bool> initial = const {}])
    : saved = {...initial};

  final Map<String, bool> saved;
  final List<Completer<void>> saveStarted = [];
  final List<Completer<void>> saveGates = [];
  int saveCount = 0;

  @override
  Future<Map<String, bool>> load() async => {...saved};

  @override
  Future<void> save(Map<String, bool> overrides) async {
    final index = saveCount++;
    if (index < saveStarted.length) saveStarted[index].complete();
    if (index < saveGates.length) await saveGates[index].future;
    saved
      ..clear()
      ..addAll(overrides);
  }
}

VoiceAudioPreferences _createPreferences({
  StreamAudioSettingsStore? streamStore,
  ParticipantNoiseSuppressionStore? noiseSuppressionStore,
}) => VoiceAudioPreferences(
  streamAudioSettingsStore: streamStore ?? _FakeStreamAudioSettingsStore(),
  participantNoiseSuppressionStore:
      noiseSuppressionStore ?? _FakeParticipantNoiseSuppressionStore(),
  applyStreamAudioToRooms: (_) async {},
  syncTrackSubscriptions: () {},
  rebuildParticipants: () {},
  isDeafened: () => false,
  applyNoiseSuppressionToUserRooms: (_) async {},
);

const _streamId = '@alice:example.org|AAA|screenShare';
const _hashedStreamId = 'hashedAlice|screenShare';
const _userId = '@alice:example.org';

void main() {
  group('VoiceAudioPreferences 保存の直列化', () {
    test('保存中に変更した場合、flushStreamAudioSave は最新スナップショットの保存完了まで待つ', () async {
      final store = _FakeStreamAudioSettingsStore();
      final started1 = Completer<void>();
      final gate1 = Completer<void>();
      final started2 = Completer<void>();
      final gate2 = Completer<void>();
      store
        ..saveStarted.addAll([started1, started2])
        ..saveGates.addAll([gate1, gate2]);
      final prefs = _createPreferences(streamStore: store);

      prefs.setStreamAudioVolume(_streamId, 0.5);
      // デバウンスを待たずに 1 回目の保存を開始させる。
      final firstFlush = prefs.flushStreamAudioSave();
      await started1.future.timeout(const Duration(seconds: 2));

      // 1 回目の保存が完了する前に変更し、flush を呼ぶ。
      prefs.setStreamAudioVolume(_streamId, 0.9);
      final flush = prefs.flushStreamAudioSave();
      var flushed = false;
      unawaited(flush.then((_) => flushed = true));

      gate1.complete();
      await started2.future.timeout(const Duration(seconds: 2));
      expect(store.saved[_streamId]?.volume, 0.5);
      expect(store.saveCount, 2);
      expect(flushed, isFalse);

      gate2.complete();
      await flush;
      await firstFlush;
      expect(flushed, isTrue);
      expect(store.saved[_streamId]?.volume, 0.9);
      expect(store.saveCount, 2);
    });

    test('保存中にノイズ除去を再変更した場合、flushParticipantNoiseSuppressionSave は最新スナップショットの保存完了まで待つ', () async {
      final store = _FakeParticipantNoiseSuppressionStore();
      final started1 = Completer<void>();
      final gate1 = Completer<void>();
      final started2 = Completer<void>();
      final gate2 = Completer<void>();
      store
        ..saveStarted.addAll([started1, started2])
        ..saveGates.addAll([gate1, gate2]);
      final prefs = _createPreferences(noiseSuppressionStore: store);

      prefs.updateParticipantNsOverride(_userId, true, defaultValue: false);
      // デバウンスを待たずに 1 回目の保存を開始させる。
      final firstFlush = prefs.flushParticipantNoiseSuppressionSave();
      await started1.future.timeout(const Duration(seconds: 2));

      // 保存 S1 中に既定値へ戻してオーバーライドを解除する。
      prefs.updateParticipantNsOverride(_userId, false, defaultValue: false);
      final flush = prefs.flushParticipantNoiseSuppressionSave();
      var flushed = false;
      unawaited(flush.then((_) => flushed = true));

      gate1.complete();
      await started2.future.timeout(const Duration(seconds: 2));
      expect(store.saved, {_userId: true});
      expect(store.saveCount, 2);
      expect(flushed, isFalse);

      gate2.complete();
      await flush;
      await firstFlush;
      expect(flushed, isTrue);
      expect(store.saved, isEmpty);
      expect(store.saveCount, 2);
    });
  });

  group('VoiceAudioPreferences.migrateStreamAudioKeys', () {
    for (final canonicalFirst in [true, false]) {
      test('ハッシュ化 ID 側の音量が挿入順に関係なく正規キーを上書きする '
          '(canonicalFirst=$canonicalFirst)', () async {
        final store = _FakeStreamAudioSettingsStore();
        final prefs = _createPreferences(streamStore: store);
        if (canonicalFirst) {
          prefs.setStreamAudioVolume(_streamId, 0.35);
          prefs.setStreamAudioVolume(_hashedStreamId, 0.8);
        } else {
          prefs.setStreamAudioVolume(_hashedStreamId, 0.8);
          prefs.setStreamAudioVolume(_streamId, 0.35);
        }

        final migrated = prefs.migrateStreamAudioKeys(const {
          'hashedAlice': '@alice:example.org|AAA',
        });
        expect(migrated, {_streamId});
        expect(prefs.streamAudioVolume(_streamId), 0.8);
        expect(prefs.streamAudioVolume(_hashedStreamId), isNull);

        await prefs.flushStreamAudioSave();
        expect(store.saved[_streamId]?.volume, 0.8);
        expect(store.saved.containsKey(_hashedStreamId), isFalse);
      });
    }
  });
}
