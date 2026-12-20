// VoiceController と効果音の統合（ローカル/リモート配信・再接続・退出・ID 移行）のテスト。

import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_sound_effect.dart';
import 'package:sardry/features/voice/voice_sound_effect_player.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockLkRoom extends Mock implements lk.Room {}

class _MockLocalParticipant extends Mock implements lk.LocalParticipant {}

class _MockRemoteParticipant extends Mock implements lk.RemoteParticipant {}

class _MockRemoteVideoPublication extends Mock
    implements lk.RemoteTrackPublication<lk.RemoteVideoTrack> {}

class _MockCameraTrack extends Mock implements lk.LocalVideoTrack {}

class _MockCameraPublication extends Mock
    implements lk.LocalTrackPublication<lk.LocalVideoTrack> {}

class _MockScreenShareVideoTrack extends Mock implements lk.LocalVideoTrack {}

class _MockVideoPublication extends Mock
    implements lk.LocalTrackPublication<lk.LocalVideoTrack> {}

class _MockMatrixRoom extends Mock implements Room {}

class _MockUser extends Mock implements User {}

class _MockMatrixRtcSession extends Mock implements MatrixRtcSession {}

class _FakeMediaStreamTrack extends Fake implements rtc.MediaStreamTrack {
  @override
  void Function()? onEnded;

  @override
  Future<void> stop() async {}
}

class _FakeMediaStream extends Fake implements rtc.MediaStream {
  _FakeMediaStream(this._id);

  final String _id;

  @override
  String get id => _id;
}

class _PlayedSound {
  const _PlayedSound(this.effect, this.volume);

  final VoiceSoundEffect effect;
  final double volume;
}

class _FakeVoiceSoundEffectPlayer implements VoiceSoundEffectPlayer {
  final List<_PlayedSound> plays = [];

  List<VoiceSoundEffect> get effects => [for (final p in plays) p.effect];

  @override
  Future<void> play(VoiceSoundEffect effect, {required double volume}) async {
    plays.add(_PlayedSound(effect, volume));
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  late Client client;
  late _MockLkRoom lkRoom;
  late _MockLocalParticipant localParticipant;
  late _MockMatrixRoom matrixRoom;
  late Map<String, lk.RemoteParticipant> remoteParticipants;

  setUpAll(() {
    sqfliteFfiInit();
    registerFallbackValue(_MockCameraTrack());
    registerFallbackValue(_MockCameraPublication());
    registerFallbackValue(const lk.CameraCaptureOptions());
    registerFallbackValue(const lk.VideoPublishOptions());
    registerFallbackValue(_FakeMediaStreamTrack());
    registerFallbackValue(const UserId('@me:example.org'));
    registerFallbackValue(<String, String>{});
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    client = Client(
      'sound-effect-test',
      database: await MatrixSdkDatabase.init(
        'sound_effect_test_${DateTime.now().microsecondsSinceEpoch}',
        database: await databaseFactoryFfi.openDatabase(
          ':memory:',
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    await client.init(
      newUserID: const UserId('@me:example.org'),
      newDeviceID: const DeviceId('DEV0'),
      waitForFirstSync: false,
    );

    lkRoom = _MockLkRoom();
    localParticipant = _MockLocalParticipant();
    matrixRoom = _MockMatrixRoom();
    remoteParticipants = {};
    final user = _MockUser();

    when(() => lkRoom.localParticipant).thenReturn(localParticipant);
    when(() => lkRoom.remoteParticipants)
        .thenAnswer((_) => UnmodifiableMapView(remoteParticipants));
    when(() => lkRoom.disconnect()).thenAnswer((_) async {});
    when(() => lkRoom.dispose()).thenAnswer((_) async => true);
    when(() => lkRoom.connectionState)
        .thenReturn(lk.ConnectionState.disconnected);

    when(() => localParticipant.isSpeaking).thenReturn(false);
    when(() => localParticipant.connectionQuality)
        .thenReturn(lk.ConnectionQuality.unknown);
    when(() => localParticipant.videoTrackPublications).thenReturn(const []);
    when(() => localParticipant.audioTrackPublications).thenReturn(const []);
    when(() => localParticipant.removePublishedTrack(any()))
        .thenAnswer((_) async {});
    when(() => localParticipant.setAttributes(any())).thenAnswer((_) async {});

    when(() => matrixRoom.id).thenReturn(const RoomId('!sound:example.org'));
    when(() => matrixRoom.encrypted).thenReturn(false);
    when(() => matrixRoom.unsafeGetUserFromMemoryOrFallback(any()))
        .thenReturn(user);
    when(() => user.calcDisplayname()).thenReturn('自分');
    when(() => user.avatarUrl).thenReturn(null);
  });

  tearDown(() async {
    await client.dispose(closeDatabase: true);
  });

  _MockRemoteVideoPublication remoteVideoPublication(
    lk.TrackSource source, {
    bool muted = false,
  }) {
    final pub = _MockRemoteVideoPublication();
    when(() => pub.source).thenReturn(source);
    when(() => pub.muted).thenReturn(muted);
    when(() => pub.track).thenReturn(null);
    return pub;
  }

  _MockRemoteParticipant remoteParticipant(
    String identity, {
    List<lk.RemoteTrackPublication<lk.RemoteVideoTrack>> videos = const [],
  }) {
    final p = _MockRemoteParticipant();
    when(() => p.identity).thenReturn(identity);
    when(() => p.isSpeaking).thenReturn(false);
    when(() => p.isMuted).thenReturn(false);
    when(() => p.connectionQuality).thenReturn(lk.ConnectionQuality.unknown);
    when(() => p.attributes)
        .thenReturn(UnmodifiableMapView(const <String, String>{}));
    when(
      () => p.trackPublications,
    ).thenReturn(const <String, lk.RemoteTrackPublication<lk.RemoteTrack>>{});
    when(() => p.audioTrackPublications)
        .thenReturn(const <lk.RemoteTrackPublication<lk.RemoteAudioTrack>>[]);
    when(() => p.videoTrackPublications).thenReturn(videos);
    return p;
  }

  void attachWithBaseline(
    VoiceController vc,
    _FakeVoiceSoundEffectPlayer player, {
    MatrixRtcSession? session,
    VoiceConnectionStatus status = VoiceConnectionStatus.connected,
  }) {
    vc.debugAttachLkRoomForCameraTest(
      lkRoom,
      status: status,
      matrixRoom: matrixRoom,
    );
    if (session != null) vc.debugSetSessionForTest(session);
    vc.debugRebuildParticipantsForTest();
    // 接続成功相当。参加音はクリアし、以降は配信差分だけを検証する。
    vc.debugActivateSoundEffectsForTest();
    player.plays.clear();
  }

  group('ローカル配信', () {
    test('ローカルカメラの開始・停止で start / end が鳴る', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final track = _MockCameraTrack();
      when(() => track.stop()).thenAnswer((_) async => true);
      when(() => track.dispose()).thenAnswer((_) async => true);
      final publication = _MockCameraPublication();
      when(() => publication.sid).thenReturn('TR_CAM');
      when(
        () => localParticipant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      final vc = VoiceController(
        client,
        soundEffects: player,
        cameraTrackFactory: (options) async => track,
      );
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);

      await vc.setCameraEnabled(true);
      expect(player.effects, [VoiceSoundEffect.streamStart]);

      await vc.setCameraEnabled(false);
      expect(player.effects, [
        VoiceSoundEffect.streamStart,
        VoiceSoundEffect.streamEnd,
      ]);
    });

    test('ローカル画面共有の開始・停止で start / end が鳴る', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final track = _MockScreenShareVideoTrack();
      when(() => track.stop()).thenAnswer((_) async => true);
      when(() => track.dispose()).thenAnswer((_) async => true);
      when(() => track.mediaStreamTrack).thenReturn(_FakeMediaStreamTrack());
      when(() => track.mediaStream).thenReturn(_FakeMediaStream('share'));
      when(() => track.sender).thenReturn(null);
      final publication = _MockVideoPublication();
      when(() => publication.sid).thenReturn('TR_SHARE');
      when(() => publication.track).thenReturn(track);
      when(
        () => localParticipant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);
      when(() => localParticipant.videoTrackPublications)
          .thenReturn([publication]);

      final vc = VoiceController(
        client,
        soundEffects: player,
        screenShareTracksFactory: (_) async => [track],
      );
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);

      await vc.startScreenShare(sourceId: 'screen:1', sourceName: 'モニター 1');
      expect(player.effects, [VoiceSoundEffect.streamStart]);

      await vc.stopScreenShare();
      expect(player.effects, [
        VoiceSoundEffect.streamStart,
        VoiceSoundEffect.streamEnd,
      ]);
    });
  });

  group('リモート配信', () {
    test('参加時に既にあるリモート配信では鳴らず、開始・終了で start / end が鳴る', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final bob = remoteParticipant(
        '@bob:example.org:DEV1',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      remoteParticipants['bob'] = bob;

      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);
      expect(player.plays, isEmpty);

      // 既存配信はそのまま。開始音は鳴らない。
      vc.debugRebuildParticipantsForTest();
      expect(player.plays, isEmpty);

      final carol = remoteParticipant(
        '@carol:example.org:DEV2',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      remoteParticipants['carol'] = carol;
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.streamStart,
      ]);

      remoteParticipants.remove('carol');
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.streamStart,
        VoiceSoundEffect.leave,
        VoiceSoundEffect.streamEnd,
      ]);
    });

    test('同じ更新で複数増減しても start / end はそれぞれ 1 回だけ鳴る', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);

      remoteParticipants['bob'] = remoteParticipant(
        '@bob:example.org:DEV1',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      remoteParticipants['carol'] = remoteParticipant(
        '@carol:example.org:DEV2',
        videos: [remoteVideoPublication(lk.TrackSource.screenShareVideo)],
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.streamStart,
      ]);

      player.plays.clear();
      remoteParticipants
        ..clear()
        ..['dave'] = remoteParticipant(
          '@dave:example.org:DEV3',
          videos: [remoteVideoPublication(lk.TrackSource.camera)],
        );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.leave,
        VoiceSoundEffect.streamStart,
        VoiceSoundEffect.streamEnd,
      ]);
    });

    test('再接続中は差分判定せず、再接続完了時に現在の配信を静かに再登録する', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);

      remoteParticipants['bob'] = remoteParticipant(
        '@bob:example.org:DEV1',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.streamStart,
      ]);
      player.plays.clear();

      vc.debugHandleLivekitEventForTest(const lk.RoomReconnectingEvent());
      expect(vc.state.status, VoiceConnectionStatus.reconnecting);

      remoteParticipants
        ..clear()
        ..['carol'] = remoteParticipant(
          '@carol:example.org:DEV2',
          videos: [remoteVideoPublication(lk.TrackSource.camera)],
        );
      vc.debugRebuildParticipantsForTest();
      expect(player.plays, isEmpty);

      vc.debugHandleLivekitEventForTest(const lk.RoomReconnectedEvent());
      expect(vc.state.status, VoiceConnectionStatus.connected);
      expect(player.plays, isEmpty);

      remoteParticipants.clear();
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.leave,
        VoiceSoundEffect.streamEnd,
      ]);
    });

    test('ハッシュ化 ID から正規 ID への移行で誤って鳴らない', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      const membership = RtcCallMembership(
        kind: RtcMembershipKind.rtc,
        userId: '@bob:example.org',
        deviceId: 'DEV1',
        application: kCallApplication,
        callId: kRoomCallId,
        eventTs: 1,
        content: {},
      );
      final hashed = membership.hashedBackendIdentity;
      var memberships = <RtcCallMembership>[];
      final session = _MockMatrixRtcSession();
      when(() => session.memberships).thenAnswer((_) => memberships);

      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player, session: session);

      remoteParticipants['bob'] = remoteParticipant(
        hashed,
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [VoiceSoundEffect.streamStart]);
      player.plays.clear();

      // メンバーシップが届き、配信 ID がハッシュ化 ID から正規 ID に変わる。
      memberships = [membership];
      vc.debugRebuildParticipantsForTest();
      expect(player.plays, isEmpty);

      remoteParticipants.clear();
      vc.debugRebuildParticipantsForTest();
      // メンバーシップは残っているため参加者一覧からは消えず、配信終了音だけ鳴る。
      expect(player.effects, [VoiceSoundEffect.streamEnd]);
    });
  });

  group('リモート参加者の参加・退出', () {
    test('自分と同じアカウントの別デバイス参加でも参加音・退出音が鳴る', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);

      remoteParticipants['other-device'] = remoteParticipant(
        '@me:example.org:DEV1',
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [VoiceSoundEffect.join]);

      remoteParticipants.clear();
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [VoiceSoundEffect.join, VoiceSoundEffect.leave]);
    });

    test('参加時に既にいるリモート参加者では鳴らず、後から参加した参加者だけで鳴る', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      remoteParticipants['bob'] = remoteParticipant('@bob:example.org:DEV1');
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);
      expect(player.plays, isEmpty);

      vc.debugRebuildParticipantsForTest();
      expect(player.plays, isEmpty);

      remoteParticipants['carol'] = remoteParticipant(
        '@carol:example.org:DEV2',
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [VoiceSoundEffect.join]);

      remoteParticipants.remove('carol');
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [VoiceSoundEffect.join, VoiceSoundEffect.leave]);
    });
  });

  group('退出・破棄・参加失敗', () {
    test('接続中の明示退出で退出音を鳴らし、配信終了音は鳴らさない', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      remoteParticipants['bob'] = remoteParticipant(
        '@bob:example.org:DEV1',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);
      expect(player.plays, isEmpty);

      await vc.leave();
      expect(player.effects, [VoiceSoundEffect.leave]);
    });

    test('再接続中の明示退出でも退出音を鳴らす', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(
        vc,
        player,
        status: VoiceConnectionStatus.reconnecting,
      );

      await vc.leave();
      expect(player.effects, [VoiceSoundEffect.leave]);
    });

    test('接続前の退出では退出音を鳴らさない', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(
        lkRoom,
        status: VoiceConnectionStatus.connecting,
        matrixRoom: matrixRoom,
      );
      vc.debugRebuildParticipantsForTest();

      await vc.leave();
      expect(player.plays, isEmpty);
    });

    test('dispose では退出音を鳴らさない', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      attachWithBaseline(vc, player);
      remoteParticipants['bob'] = remoteParticipant(
        '@bob:example.org:DEV1',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.streamStart,
      ]);
      player.plays.clear();

      await vc.dispose();
      expect(player.plays, isEmpty);
    });

    test('退出後の teardown 中に再構築されても start/end は鳴らない', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);

      await vc.leave();
      player.plays.clear();

      remoteParticipants['bob'] = remoteParticipant(
        '@bob:example.org:DEV1',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      vc.debugRebuildParticipantsForTest();
      remoteParticipants.clear();
      vc.debugRebuildParticipantsForTest();
      remoteParticipants['carol'] = remoteParticipant(
        '@carol:example.org:DEV2',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.plays, isEmpty);
    });

    test('スピーカーミュート中でも効果音が鳴る', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);

      await vc.setDeafened(true);
      expect(vc.state.selfDeafened, isTrue);

      remoteParticipants['bob'] = remoteParticipant(
        '@bob:example.org:DEV1',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.streamStart,
      ]);

      await vc.leave();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.streamStart,
        VoiceSoundEffect.leave,
      ]);
    });

    test('接続中の RoomDisconnectedEvent による失敗では退出音・end 音は鳴らない', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(client, soundEffects: player);
      addTearDown(vc.dispose);
      attachWithBaseline(vc, player);

      remoteParticipants['bob'] = remoteParticipant(
        '@bob:example.org:DEV1',
        videos: [remoteVideoPublication(lk.TrackSource.camera)],
      );
      vc.debugRebuildParticipantsForTest();
      expect(player.effects, [
        VoiceSoundEffect.join,
        VoiceSoundEffect.streamStart,
      ]);
      player.plays.clear();

      vc.debugHandleLivekitEventForTest(
        lk.RoomDisconnectedEvent(reason: lk.DisconnectReason.unknown),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(vc.state.status, VoiceConnectionStatus.failed);
      expect(player.plays, isEmpty);
    });

    test('参加失敗では参加音・退出音・配信終了音を鳴らさない', () async {
      final player = _FakeVoiceSoundEffectPlayer();
      final vc = VoiceController(
        client,
        soundEffects: player,
        httpClient: MockClient((_) async => http.Response('', 500)),
      );
      addTearDown(vc.dispose);

      await vc.join(matrixRoom);
      expect(vc.state.status, VoiceConnectionStatus.failed);
      expect(player.plays, isEmpty);
    });
  });
}
