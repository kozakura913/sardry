// 効果音コントローラ（再生条件・音量・映像配信差分・ID 移行）の単体テスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/controller/voice_sound_effect_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_sound_effect.dart';
import 'package:sardry/features/voice/voice_sound_effect_player.dart';

class _PlayedSound {
  const _PlayedSound(this.effect, this.volume);

  final VoiceSoundEffect effect;
  final double volume;
}

class _FakeVoiceSoundEffectPlayer implements VoiceSoundEffectPlayer {
  final List<_PlayedSound> plays = [];
  int disposeCount = 0;
  bool throwOnPlay = false;

  List<VoiceSoundEffect> get effects => [for (final p in plays) p.effect];

  @override
  Future<void> play(VoiceSoundEffect effect, {required double volume}) async {
    if (throwOnPlay) throw StateError('simulated play failure');
    plays.add(_PlayedSound(effect, volume));
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }
}

void main() {
  late _FakeVoiceSoundEffectPlayer player;
  late double volume;
  late VoiceSoundEffectController controller;

  setUp(() {
    player = _FakeVoiceSoundEffectPlayer();
    volume = 1.0;
    controller = VoiceSoundEffectController(
      player: player,
      volume: () => volume,
    );
  });

  tearDown(() async {
    await controller.dispose();
  });

  group('参加・退出', () {
    test('接続成功で参加音を鳴らし、既存配信はベースラインとして静かに登録する', () {
      controller.onConnected(streamIds: const ['@bob:example.org|DEV|camera']);
      expect(player.effects, [VoiceSoundEffect.join]);
      expect(player.plays.single.volume, 1.0);

      // 参加直後に既存配信がそのまま見えても開始音は鳴らさない。
      controller.updateStreams(const [
        '@bob:example.org|DEV|camera',
      ], status: VoiceConnectionStatus.connected);
      expect(player.effects, [VoiceSoundEffect.join]);
    });

    test('再接続完了では参加音を鳴らさず、現在の配信を静かにベースライン登録する', () {
      controller.onConnected(streamIds: const []);
      player.plays.clear();

      controller.updateStreams(const [
        'a|camera',
      ], status: VoiceConnectionStatus.reconnecting);
      expect(player.plays, isEmpty);

      controller.onReconnected(streamIds: const ['a|camera']);
      expect(player.plays, isEmpty);

      controller.updateStreams(const [
        'a|camera',
      ], status: VoiceConnectionStatus.connected);
      expect(player.plays, isEmpty);

      controller.updateStreams(const [
        'a|camera',
        'b|camera',
      ], status: VoiceConnectionStatus.connected);
      expect(player.effects, [VoiceSoundEffect.streamStart]);
    });

    test('接続中・再接続中の明示退出だけで退出音を鳴らす', () {
      controller.onConnected(streamIds: const []);
      player.plays.clear();

      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.connecting,
      );
      expect(player.plays, isEmpty);

      controller.onConnected(streamIds: const []);
      player.plays.clear();
      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.disconnected,
      );
      expect(player.plays, isEmpty);

      controller.onReconnected(streamIds: const []);
      controller.onLeave(
        explicit: false,
        status: VoiceConnectionStatus.connected,
      );
      expect(player.plays, isEmpty);

      controller.onReconnected(streamIds: const []);
      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.connected,
      );
      expect(player.effects, [VoiceSoundEffect.leave]);
      player.plays.clear();

      controller.onReconnected(streamIds: const []);
      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.reconnecting,
      );
      expect(player.effects, [VoiceSoundEffect.leave]);
    });

    test('onLeave 後に updateStreams を非空・空で複数回呼んでも start/end は鳴らない', () {
      controller.onConnected(streamIds: const ['a|camera']);
      player.plays.clear();

      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.connected,
      );
      expect(player.effects, [VoiceSoundEffect.leave]);
      player.plays.clear();

      controller.updateStreams(const [
        'b|camera',
      ], status: VoiceConnectionStatus.connected);
      controller.updateStreams(
        const [],
        status: VoiceConnectionStatus.connected,
      );
      controller.updateStreams(const [
        'c|camera',
      ], status: VoiceConnectionStatus.connected);
      controller.updateStreams(
        const [],
        status: VoiceConnectionStatus.connected,
      );
      expect(player.plays, isEmpty);
    });

    test('onLeave を連続で呼んでも退出音は 1 回だけ', () {
      controller.onConnected(streamIds: const []);
      player.plays.clear();

      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.connected,
      );
      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.connected,
      );
      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.reconnecting,
      );
      expect(player.effects, [VoiceSoundEffect.leave]);
    });

    test('reset 後は updateStreams を完全に無視し、onReconnected で再開する', () {
      controller.onConnected(streamIds: const ['a|camera']);
      player.plays.clear();

      controller.reset();
      controller.updateStreams(const [
        'b|camera',
      ], status: VoiceConnectionStatus.connected);
      controller.updateStreams(
        const [],
        status: VoiceConnectionStatus.connected,
      );
      controller.updateStreams(const [
        'c|camera',
      ], status: VoiceConnectionStatus.connected);
      expect(player.plays, isEmpty);

      controller.onReconnected(streamIds: const []);
      controller.updateStreams(const [
        'd|camera',
      ], status: VoiceConnectionStatus.connected);
      expect(player.effects, [VoiceSoundEffect.streamStart]);
    });
  });

  group('リモート参加者の参加・退出', () {
    const localKey = '@me:example.org|DEV0';
    const bobKey = '@bob:example.org|DEV1';
    const carolKey = '@carol:example.org|DEV2';

    test('新しい参加者で参加音、消えた参加者で退出音を 1 回だけ鳴らす', () {
      controller.onConnected(
        streamIds: const [],
        participantKeys: const [localKey, bobKey],
        localParticipantKey: localKey,
      );
      player.plays.clear();

      controller.updateParticipants(
        const [localKey, bobKey, carolKey],
        status: VoiceConnectionStatus.connected,
        localParticipantKey: localKey,
      );
      expect(player.effects, [VoiceSoundEffect.join]);

      player.plays.clear();
      controller.updateParticipants(
        const [localKey, carolKey],
        status: VoiceConnectionStatus.connected,
        localParticipantKey: localKey,
      );
      expect(player.effects, [VoiceSoundEffect.leave]);
    });

    test('自分自身のキーの増減では鳴らさない', () {
      controller.onConnected(
        streamIds: const [],
        participantKeys: const [bobKey],
        localParticipantKey: localKey,
      );
      player.plays.clear();

      controller.updateParticipants(
        const [localKey, bobKey],
        status: VoiceConnectionStatus.connected,
        localParticipantKey: localKey,
      );
      expect(player.plays, isEmpty);

      controller.updateParticipants(
        const [bobKey],
        status: VoiceConnectionStatus.connected,
        localParticipantKey: localKey,
      );
      expect(player.plays, isEmpty);
    });

    test('再接続中は差分判定せず、完了後に現在の参加者を静かに再登録する', () {
      controller.onConnected(
        streamIds: const [],
        participantKeys: const [localKey],
        localParticipantKey: localKey,
      );
      player.plays.clear();

      controller.updateParticipants(
        const [localKey, bobKey],
        status: VoiceConnectionStatus.reconnecting,
        localParticipantKey: localKey,
      );
      expect(player.plays, isEmpty);

      controller.onReconnected(
        streamIds: const [],
        participantKeys: const [localKey, bobKey],
        localParticipantKey: localKey,
      );
      controller.updateParticipants(
        const [localKey, bobKey],
        status: VoiceConnectionStatus.connected,
        localParticipantKey: localKey,
      );
      expect(player.plays, isEmpty);

      controller.updateParticipants(
        const [localKey, bobKey, carolKey],
        status: VoiceConnectionStatus.connected,
        localParticipantKey: localKey,
      );
      expect(player.effects, [VoiceSoundEffect.join]);
    });

    test('ID 解決の遅延で参加者一覧に現れただけなら鳴らさない', () {
      controller.onConnected(
        streamIds: const ['HASHED|camera'],
        participantKeys: const [localKey],
        localParticipantKey: localKey,
      );
      player.plays.clear();

      controller.migrateStreamIds(const {'HASHED': bobKey});
      controller.updateParticipants(
        const [localKey, bobKey],
        status: VoiceConnectionStatus.connected,
        localParticipantKey: localKey,
      );
      expect(player.plays, isEmpty);
    });
  });

  group('映像配信の開始・終了', () {
    test('新しい配信が現れたら開始音、消えたら終了音を 1 回だけ鳴らす', () {
      controller.onConnected(streamIds: const []);
      player.plays.clear();

      controller.updateStreams(const [
        'a|camera',
        'b|screenShare',
      ], status: VoiceConnectionStatus.connected);
      expect(player.effects, [VoiceSoundEffect.streamStart]);

      player.plays.clear();
      controller.updateStreams(
        const [],
        status: VoiceConnectionStatus.connected,
      );
      expect(player.effects, [VoiceSoundEffect.streamEnd]);
    });

    test('同じ更新で複数増減しても start / end はそれぞれ 1 回だけ鳴らす', () {
      controller.onConnected(streamIds: const ['a|camera', 'b|camera']);
      player.plays.clear();

      controller.updateStreams(const [
        'c|camera',
        'd|camera',
      ], status: VoiceConnectionStatus.connected);
      expect(player.effects, [
        VoiceSoundEffect.streamStart,
        VoiceSoundEffect.streamEnd,
      ]);
    });

    test('再接続中は差分判定せず、完了後に新しい変化だけ鳴らす', () {
      controller.onConnected(streamIds: const []);
      player.plays.clear();

      controller.updateStreams(const [
        'a|camera',
      ], status: VoiceConnectionStatus.reconnecting);
      controller.updateStreams(
        const [],
        status: VoiceConnectionStatus.connecting,
      );
      expect(player.plays, isEmpty);

      controller.onReconnected(streamIds: const ['a|camera']);
      player.plays.clear();

      controller.updateStreams(
        const [],
        status: VoiceConnectionStatus.connected,
      );
      expect(player.effects, [VoiceSoundEffect.streamEnd]);
    });

    test('ハッシュ化 ID から正規 ID への移行では誤って鳴らさない', () {
      controller.onConnected(streamIds: const ['HASHED|camera']);
      player.plays.clear();

      controller.migrateStreamIds(const {'HASHED': '@bob:example.org|DEV'});
      controller.updateStreams(const [
        '@bob:example.org|DEV|camera',
      ], status: VoiceConnectionStatus.connected);
      expect(player.plays, isEmpty);

      controller.updateStreams(
        const [],
        status: VoiceConnectionStatus.connected,
      );
      expect(player.effects, [VoiceSoundEffect.streamEnd]);
    });
  });

  group('音量・失敗・破棄', () {
    test('0% では再生をスキップし、音量変更が次の再生に反映される', () {
      volume = 0.0;
      controller.onConnected(streamIds: const []);
      expect(player.plays, isEmpty);

      volume = 0.4;
      controller.updateStreams(const [
        'a|camera',
      ], status: VoiceConnectionStatus.connected);
      expect(player.effects, [VoiceSoundEffect.streamStart]);
      expect(player.plays.single.volume, 0.4);

      volume = 0.7;
      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.connected,
      );
      expect(player.effects, [
        VoiceSoundEffect.streamStart,
        VoiceSoundEffect.leave,
      ]);
      expect(player.plays.last.volume, 0.7);
    });

    test('プレイヤーの再生失敗は握りつぶして呼び出し側を壊さない', () async {
      player.throwOnPlay = true;
      controller.onConnected(streamIds: const []);
      await Future<void>.delayed(Duration.zero);
      expect(player.plays, isEmpty);
    });

    test('dispose でプレイヤーを破棄し、以後は再生しない', () async {
      await controller.dispose();
      expect(player.disposeCount, 1);

      controller.onLeave(
        explicit: true,
        status: VoiceConnectionStatus.connected,
      );
      expect(player.plays, isEmpty);

      // tearDown からの二重 dispose は無視される。
      await controller.dispose();
      expect(player.disposeCount, 1);
    });
  });
}
