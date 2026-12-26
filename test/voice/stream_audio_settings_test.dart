// 画面共有（配信）音声の音量・ローカルミュートの永続化のテスト。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sardry/features/voice/stream_audio_settings.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDb extends Fake implements DatabaseApi {}

class _TestClient extends Client {
  _TestClient(super.name) : super(database: _FakeDb()) {
    userID = const UserId('@me:example.org');
  }

  @override
  DeviceId? get deviceID => const DeviceId('DEV0');
}

class _FakeStreamAudioSettingsStore extends StreamAudioSettingsStore {
  _FakeStreamAudioSettingsStore([
    Map<String, StreamAudioSettings> initial = const {},
  ]) : saved = {...initial};

  final Map<String, StreamAudioSettings> saved;
  Completer<void>? loadGate;
  Completer<void>? saveGate;
  Completer<void>? saveStarted;
  bool failNextSave = false;
  int saveCount = 0;
  int completedSaveCount = 0;
  final List<({int target, Completer<void> completer})> _saveWaiters = [];

  Future<void> waitForSaveCount(
    int targetCount, {
    Duration timeout = const Duration(seconds: 2),
  }) {
    if (completedSaveCount >= targetCount) return Future<void>.value();
    final completer = Completer<void>();
    _saveWaiters.add((target: targetCount, completer: completer));
    return completer.future.timeout(timeout);
  }

  void _notifySaveCompleted() {
    completedSaveCount++;
    _saveWaiters.removeWhere((w) {
      if (completedSaveCount >= w.target) {
        if (!w.completer.isCompleted) w.completer.complete();
        return true;
      }
      return false;
    });
  }

  @override
  Future<Map<String, StreamAudioSettings>> load() async {
    if (loadGate != null) await loadGate!.future;
    return {...saved};
  }

  @override
  Future<void> save(Map<String, StreamAudioSettings> settings) async {
    saveCount++;
    try {
      final started = saveStarted;
      if (started != null && !started.isCompleted) started.complete();
      if (saveGate != null) await saveGate!.future;
      if (failNextSave) {
        failNextSave = false;
        throw StateError('simulated save failure');
      }
      saved
        ..clear()
        ..addAll(settings);
    } finally {
      _notifySaveCompleted();
    }
  }
}

const _streamId = '@alice:example.org|AAA|screenShare';
const _otherStreamId = '@bob:example.org|BBB|screenShare';

const _streamAudioSaveDebounce = Duration(milliseconds: 5);

VoiceController _createController(
  Client client,
  _FakeStreamAudioSettingsStore store, {
  Duration streamAudioSaveDebounce = _streamAudioSaveDebounce,
}) => VoiceController(
  client,
  streamAudioSettingsStore: store,
  streamAudioSaveDebounce: streamAudioSaveDebounce,
);

void main() {
  group('StreamAudioSettings.fromJson', () {
    test('保存した JSON をそのまま復元できる', () {
      const setting = StreamAudioSettings(volume: 0.35, muted: true);
      expect(StreamAudioSettings.fromJson(setting.toJson()), setting);
    });

    test('型が不正なフィールドは既定値にフォールバックする', () {
      final setting = StreamAudioSettings.fromJson(const {
        'volume': 'loud',
        'muted': 'yes',
      });
      expect(setting.volume, kDefaultParticipantVolume);
      expect(setting.muted, isFalse);
    });

    test('範囲外の volume は 0.0〜2.0 にクランプする', () {
      expect(
        StreamAudioSettings.fromJson(const {'volume': 3.5}).volume,
        kMaxParticipantVolume,
      );
      expect(
        StreamAudioSettings.fromJson(const {'volume': -1}).volume,
        kMinParticipantVolume,
      );
    });
  });

  group('StreamAudioSettingsStore', () {
    test('保存・復元のラウンドトリップと既定値エントリの省略ができる', () async {
      SharedPreferences.setMockInitialValues({});
      final store = const StreamAudioSettingsStore();

      await store.save({
        _streamId: const StreamAudioSettings(volume: 0.35, muted: true),
        '@bob:example.org|BBB|screenShare': const StreamAudioSettings(
          volume: 1.5,
        ),
        // 既定値のエントリは保存されない。
        '@carol:example.org|CCC|screenShare': const StreamAudioSettings(),
      });

      final loaded = await store.load();
      expect(loaded, {
        _streamId: const StreamAudioSettings(volume: 0.35, muted: true),
        '@bob:example.org|BBB|screenShare': const StreamAudioSettings(
          volume: 1.5,
        ),
      });

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('voice_stream_audio.v1')!;
      expect(raw.contains('@carol:example.org'), isFalse);
    });

    test('壊れた JSON・オブジェクト以外・streams 欠落は空になる', () async {
      final store = const StreamAudioSettingsStore();
      for (final raw in ['{broken', '[]', '"text"', 'null', '{"streams":1}']) {
        SharedPreferences.setMockInitialValues({'voice_stream_audio.v1': raw});
        expect(await store.load(), isEmpty, reason: raw);
      }
    });

    test('型が不正なエントリ・フィールドだけ既定値にし、他は保持する', () async {
      SharedPreferences.setMockInitialValues({
        'voice_stream_audio.v1': '''
          {
            "streams": {
              "a|A|screenShare": {"volume": 3.0, "muted": false},
              "b|B|screenShare": {"volume": -1},
              "c|C|screenShare": {"volume": "x", "muted": "y"},
              "d|D|screenShare": "broken",
              "e|E|screenShare": {"volume": 0.5, "muted": true}
            }
          }
        ''',
      });

      final loaded = await const StreamAudioSettingsStore().load();
      expect(
        loaded.keys,
        containsAll([
          'a|A|screenShare',
          'b|B|screenShare',
          'c|C|screenShare',
          'e|E|screenShare',
        ]),
      );
      expect(loaded.containsKey('d|D|screenShare'), isFalse);
      expect(
        loaded['a|A|screenShare'],
        const StreamAudioSettings(volume: kMaxParticipantVolume),
      );
      expect(
        loaded['b|B|screenShare'],
        const StreamAudioSettings(volume: kMinParticipantVolume),
      );
      expect(
        loaded['c|C|screenShare'],
        const StreamAudioSettings(volume: kDefaultParticipantVolume),
      );
      expect(
        loaded['e|E|screenShare'],
        const StreamAudioSettings(volume: 0.5, muted: true),
      );
    });
  });

  group('VoiceController 配信音声設定', () {
    late Client client;

    setUp(() {
      client = _TestClient('stream-audio-test');
    });

    test('setStreamAudioVolume / setStreamAudioMuted の値が保存される', () async {
      final store = _FakeStreamAudioSettingsStore();
      final vc = _createController(client, store);
      addTearDown(vc.dispose);

      await vc.setStreamAudioVolume(_streamId, 0.5);
      await vc.setStreamAudioMuted(_streamId, true);
      await store.waitForSaveCount(1);

      expect(
        store.saved[_streamId],
        const StreamAudioSettings(volume: 0.5, muted: true),
      );

      // 100%・ミュート解除に戻したら保存データからも消える。
      await vc.setStreamAudioVolume(_streamId, 1.0);
      await vc.setStreamAudioMuted(_streamId, false);
      await store.waitForSaveCount(2);

      expect(store.saved, isEmpty);
    });

    test('保存が遅れても最後の値で保存される', () async {
      final store = _FakeStreamAudioSettingsStore();
      store
        ..saveStarted = Completer<void>()
        ..saveGate = Completer<void>();
      final vc = _createController(client, store);
      addTearDown(vc.dispose);

      await vc.setStreamAudioVolume(_streamId, 0.5);
      await store.saveStarted!.future.timeout(const Duration(seconds: 2));

      // 1 回目の保存が完了する前に続けて変更する。
      await vc.setStreamAudioVolume(_streamId, 0.7);
      await vc.setStreamAudioVolume(_streamId, 0.9);
      store.saveGate!.complete();
      await store.waitForSaveCount(2);

      expect(store.saved[_streamId]?.volume, 0.9);
    });

    test('復元前に操作した設定を優先し、他の配信者の設定を消さない', () async {
      final store = _FakeStreamAudioSettingsStore({
        _streamId: const StreamAudioSettings(volume: 0.35, muted: true),
        _otherStreamId: const StreamAudioSettings(volume: 0.4),
      });
      store.loadGate = Completer<void>();
      final vc = _createController(client, store);
      addTearDown(vc.dispose);

      final restore = vc.restoreStreamAudioPreferences();

      // 復元完了前に音量を変更してミュートを解除する。
      await vc.setStreamAudioVolume(_streamId, 0.5);
      await vc.setStreamAudioMuted(_streamId, false);
      // デバウンス（5ms）より長く待っても復元完了前は保存されない。
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(store.saveCount, 0);

      store.loadGate!.complete();
      await restore;
      await store.waitForSaveCount(1);

      // ユーザー操作が優先され、他の配信者の設定も残る。
      expect(store.saved[_streamId], const StreamAudioSettings(volume: 0.5));
      expect(
        store.saved[_otherStreamId],
        const StreamAudioSettings(volume: 0.4),
      );
    });

    test('復元した音量・ミュートは leave 後も保持される', () async {
      final store = _FakeStreamAudioSettingsStore({
        _streamId: const StreamAudioSettings(volume: 0.35, muted: true),
      });
      final vc = _createController(client, store);
      addTearDown(vc.dispose);

      await vc.restoreStreamAudioPreferences();
      await vc.leave();

      // ミュートは触らず音量だけ変えても、復元したミュートが残る。
      await vc.setStreamAudioVolume(_streamId, 0.8);
      await store.waitForSaveCount(1);
      expect(
        store.saved[_streamId],
        const StreamAudioSettings(volume: 0.8, muted: true),
      );

      // 音量は触らずミュートだけ変えても、復元した音量が残る。
      await vc.setStreamAudioMuted(_streamId, false);
      await store.waitForSaveCount(2);
      expect(
        store.saved[_streamId],
        const StreamAudioSettings(volume: 0.8, muted: false),
      );
    });

    test('dispose 時に予約された保存を書き切る', () async {
      final store = _FakeStreamAudioSettingsStore({
        _otherStreamId: const StreamAudioSettings(volume: 0.4),
      });
      // タイマー発火ではなく dispose によるフラッシュを確実に検証するため長めのデバウンスを使う。
      final vc = _createController(
        client,
        store,
        streamAudioSaveDebounce: const Duration(seconds: 10),
      );
      await vc.restoreStreamAudioPreferences();

      await vc.setStreamAudioVolume(_streamId, 0.6);
      expect(store.saveCount, 0);
      await vc.dispose();

      expect(store.saveCount, 1);
      expect(store.saved[_streamId], const StreamAudioSettings(volume: 0.6));
      expect(
        store.saved[_otherStreamId],
        const StreamAudioSettings(volume: 0.4),
      );
    });

    test('ハッシュ化 ID で操作した音量は復元済み正規キーより優先して移行・再保存される', () async {
      const hashedStreamId = 'hashedAlice|screenShare';
      final store = _FakeStreamAudioSettingsStore({
        _streamId: const StreamAudioSettings(volume: 0.35),
      });
      store.loadGate = Completer<void>();
      final vc = _createController(client, store);
      addTearDown(vc.dispose);

      final restore = vc.restoreStreamAudioPreferences();

      // 復元完了前にハッシュ化 ID で音量を変更し、その後復元で正規キーが追加される。
      await vc.setStreamAudioVolume(hashedStreamId, 0.8);
      store.loadGate!.complete();
      await restore;

      vc.migrateStreamAudioKeys(const {
        'hashedAlice': '@alice:example.org|AAA',
      });
      await store.waitForSaveCount(1);

      expect(store.saved[_streamId], const StreamAudioSettings(volume: 0.8));
      expect(store.saved.containsKey(hashedStreamId), isFalse);
    });

    test('復元前にハッシュ化 ID でミュート解除してから ID 解決されても再ミュートされない', () async {
      const hashedStreamId = 'hashedAlice|screenShare';
      final store = _FakeStreamAudioSettingsStore({
        _streamId: const StreamAudioSettings(volume: 0.35, muted: true),
      });
      store.loadGate = Completer<void>();
      final vc = _createController(client, store);
      addTearDown(vc.dispose);

      final restore = vc.restoreStreamAudioPreferences();

      // 復元完了前にハッシュ化 ID でミュート解除し、復元完了前に ID 解決が起きる。
      await vc.setStreamAudioMuted(hashedStreamId, false);
      vc.migrateStreamAudioKeys(const {
        'hashedAlice': '@alice:example.org|AAA',
      });

      store.loadGate!.complete();
      await restore;
      await store.waitForSaveCount(1);

      expect(store.saved[_streamId], const StreamAudioSettings(volume: 0.35));
      expect(store.saved.containsKey(hashedStreamId), isFalse);
    });

    test('保存失敗中に追加変更があっても dispose 時に書き切る', () async {
      final store = _FakeStreamAudioSettingsStore()
        ..saveStarted = Completer<void>()
        ..saveGate = Completer<void>()
        ..failNextSave = true;
      final vc = _createController(client, store);

      await vc.setStreamAudioVolume(_streamId, 0.5);
      await store.saveStarted!.future.timeout(const Duration(seconds: 2));

      // 1 回目の保存が失敗する前に次の変更を入れ、直後に dispose する。
      await vc.setStreamAudioVolume(_streamId, 0.9);
      final disposing = vc.dispose();
      store.saveGate!.complete();
      await disposing;

      expect(store.saved[_streamId], const StreamAudioSettings(volume: 0.9));
    });
  });

  group('VoiceController 配信購読判定', () {
    test('shouldSubscribeStreamVideo は視聴中の配信（複数可）のみ true を返す', () {
      expect(
        VoiceController.shouldSubscribeStreamVideo(
          streamId: _streamId,
          watchedStreamIds: const {},
        ),
        isFalse,
      );
      expect(
        VoiceController.shouldSubscribeStreamVideo(
          streamId: _streamId,
          watchedStreamIds: const {_otherStreamId},
        ),
        isFalse,
      );
      expect(
        VoiceController.shouldSubscribeStreamVideo(
          streamId: _streamId,
          watchedStreamIds: const {_streamId, _otherStreamId},
        ),
        isTrue,
      );
    });

    test('shouldSubscribeStreamAudio は視聴中かつ未ミュート・未 deafen のみ true を返す', () {
      expect(
        VoiceController.shouldSubscribeStreamAudio(
          streamId: _streamId,
          watchedStreamIds: const {},
          deafened: false,
          muted: false,
        ),
        isFalse,
      );
      expect(
        VoiceController.shouldSubscribeStreamAudio(
          streamId: _streamId,
          watchedStreamIds: const {_otherStreamId},
          deafened: false,
          muted: false,
        ),
        isFalse,
      );
      expect(
        VoiceController.shouldSubscribeStreamAudio(
          streamId: _streamId,
          watchedStreamIds: const {_streamId},
          deafened: true,
          muted: false,
        ),
        isFalse,
      );
      expect(
        VoiceController.shouldSubscribeStreamAudio(
          streamId: _streamId,
          watchedStreamIds: const {_streamId},
          deafened: false,
          muted: true,
        ),
        isFalse,
      );
      expect(
        VoiceController.shouldSubscribeStreamAudio(
          streamId: _streamId,
          watchedStreamIds: const {_streamId, _otherStreamId},
          deafened: false,
          muted: false,
        ),
        isTrue,
      );
    });
  });
}
