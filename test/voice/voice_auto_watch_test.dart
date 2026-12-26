// VoiceController における映像配信の自動再生（autoWatchVideoStreams）の配線テスト。

import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';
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

class _MockLkRoom extends Mock implements lk.Room {}

class _MockLocalParticipant extends Mock implements lk.LocalParticipant {}

class _MockRemoteParticipant extends Mock implements lk.RemoteParticipant {}

class _MockRemoteVideoPublication extends Mock
    implements lk.RemoteTrackPublication<lk.RemoteVideoTrack> {}

class _MockRemoteAudioPublication extends Mock
    implements lk.RemoteTrackPublication<lk.RemoteAudioTrack> {}

class _MockMatrixRoom extends Mock implements Room {}

class _MockUser extends Mock implements User {}

class _MockMatrixRtcSession extends Mock implements MatrixRtcSession {}

void main() {
  late Client client;
  late _MockLkRoom lkRoom;
  late _MockLocalParticipant localParticipant;
  late _MockMatrixRoom matrixRoom;
  late Map<String, lk.RemoteParticipant> remoteParticipants;

  setUpAll(() {
    registerFallbackValue(const UserId('@me:example.org'));
    registerFallbackValue(<String, String>{});
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _TestClient('auto-watch-test');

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
    when(() => lkRoom.connectionState).thenReturn(lk.ConnectionState.connected);

    when(() => localParticipant.isSpeaking).thenReturn(false);
    when(() => localParticipant.connectionQuality)
        .thenReturn(lk.ConnectionQuality.unknown);
    when(() => localParticipant.videoTrackPublications).thenReturn(const []);
    when(() => localParticipant.audioTrackPublications).thenReturn(const []);
    when(() => localParticipant.setAttributes(any())).thenAnswer((_) async {});

    when(() => matrixRoom.id).thenReturn(const RoomId('!voice:example.org'));
    when(() => matrixRoom.encrypted).thenReturn(false);
    when(() => matrixRoom.unsafeGetUserFromMemoryOrFallback(any()))
        .thenReturn(user);
    when(() => user.calcDisplayname()).thenReturn('参加者');
    when(() => user.avatarUrl).thenReturn(null);
  });

  _MockRemoteVideoPublication makeVideoPub(
    lk.TrackSource source, {
    required String sid,
    bool subscribed = false,
  }) {
    final pub = _MockRemoteVideoPublication();
    when(() => pub.kind).thenReturn(lk.TrackType.VIDEO);
    when(() => pub.source).thenReturn(source);
    when(() => pub.muted).thenReturn(false);
    when(() => pub.track).thenReturn(null);
    when(() => pub.sid).thenReturn(sid);
    when(() => pub.subscribed).thenReturn(subscribed);
    when(() => pub.subscriptionAllowed).thenReturn(true);
    when(() => pub.subscribe()).thenAnswer((_) async {});
    when(() => pub.unsubscribe()).thenAnswer((_) async {});
    return pub;
  }

  _MockRemoteAudioPublication makeAudioPub(
    lk.TrackSource source, {
    required String sid,
    bool subscribed = false,
  }) {
    final pub = _MockRemoteAudioPublication();
    when(() => pub.kind).thenReturn(lk.TrackType.AUDIO);
    when(() => pub.source).thenReturn(source);
    when(() => pub.muted).thenReturn(false);
    when(() => pub.track).thenReturn(null);
    when(() => pub.sid).thenReturn(sid);
    when(() => pub.subscribed).thenReturn(subscribed);
    when(() => pub.subscriptionAllowed).thenReturn(true);
    when(() => pub.subscribe()).thenAnswer((_) async {});
    when(() => pub.unsubscribe()).thenAnswer((_) async {});
    return pub;
  }

  _MockRemoteParticipant makeRemoteParticipant(
    String identity, {
    required List<lk.RemoteTrackPublication<lk.RemoteVideoTrack>> videoPubs,
    List<lk.RemoteTrackPublication<lk.RemoteAudioTrack>> audioPubs = const [],
  }) {
    final p = _MockRemoteParticipant();
    when(() => p.identity).thenReturn(identity);
    when(() => p.isSpeaking).thenReturn(false);
    when(() => p.isMuted).thenReturn(false);
    when(() => p.attributes)
        .thenReturn(UnmodifiableMapView(const <String, String>{}));
    when(() => p.connectionQuality).thenReturn(lk.ConnectionQuality.unknown);
    when(() => p.audioTrackPublications).thenReturn(audioPubs);
    when(() => p.videoTrackPublications).thenReturn(videoPubs);
    when(() => p.trackPublications).thenReturn({
      for (final pub in videoPubs) pub.sid: pub,
      for (final pub in audioPubs) pub.sid: pub,
    });
    return p;
  }

  VoiceController createController({required bool autoWatchVideoStreams}) {
    final vc = VoiceController(
      client,
      autoWatchVideoStreams: autoWatchVideoStreams,
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    vc.debugAttachLkRoomForCameraTest(
      lkRoom,
      status: VoiceConnectionStatus.connected,
      matrixRoom: matrixRoom,
    );
    return vc;
  }

  test('設定 ON でも参加前から存在する配信は自動再生せず、参加後に開始された配信のみ自動視聴・購読する', () async {
    final existingPub = makeVideoPub(
      lk.TrackSource.screenShareVideo,
      sid: 'TR_existing',
    );
    remoteParticipants['@alice:example.org:DEV1'] = makeRemoteParticipant(
      '@alice:example.org:DEV1',
      videoPubs: [existingPub],
    );

    final vc = createController(autoWatchVideoStreams: true);
    addTearDown(vc.dispose);

    // 参加完了直後のベースライン登録（既存配信を自動視聴しない）。
    vc.debugRebuildParticipantsForTest();
    vc.debugSeedStreamBaselineForTest();
    vc.debugRebuildParticipantsForTest();

    expect(vc.state.videoStreams.map((s) => s.streamId), [
      '@alice:example.org|DEV1|screenShare',
    ]);
    expect(vc.state.watchedStreamIds, isEmpty);
    verifyNever(() => existingPub.subscribe());

    // 通話中に別参加者がカメラ配信を開始 → 自動視聴・購読される。
    final newPub = makeVideoPub(lk.TrackSource.camera, sid: 'TR_new');
    remoteParticipants['@bob:example.org:DEV2'] = makeRemoteParticipant(
      '@bob:example.org:DEV2',
      videoPubs: [newPub],
    );
    vc.debugRebuildParticipantsForTest();

    expect(vc.state.watchedStreamIds, {'@bob:example.org|DEV2|camera'});
    verify(() => newPub.subscribe()).called(1);
    verifyNever(() => existingPub.subscribe());
  });

  test('手動で視聴を停止した配信は再構築しても再視聴されず、配信停止→再開始で再び自動視聴される', () async {
    final vc = createController(autoWatchVideoStreams: true);
    addTearDown(vc.dispose);

    vc.debugRebuildParticipantsForTest();
    vc.debugSeedStreamBaselineForTest();

    final pub1 = makeVideoPub(lk.TrackSource.screenShareVideo, sid: 'TR_1');
    remoteParticipants['@bob:example.org:DEV2'] = makeRemoteParticipant(
      '@bob:example.org:DEV2',
      videoPubs: [pub1],
    );
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, {'@bob:example.org|DEV2|screenShare'});
    verify(() => pub1.subscribe()).called(1);

    // 手動で視聴停止しても再構築で勝手に再視聴されない。
    vc.unwatchStream('@bob:example.org|DEV2|screenShare');
    expect(vc.state.watchedStreamIds, isEmpty);
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, isEmpty);

    // 配信終了 → 再開始すると再び自動視聴される。
    remoteParticipants.remove('@bob:example.org:DEV2');
    vc.debugRebuildParticipantsForTest();

    final pub2 = makeVideoPub(lk.TrackSource.screenShareVideo, sid: 'TR_2');
    remoteParticipants['@bob:example.org:DEV2'] = makeRemoteParticipant(
      '@bob:example.org:DEV2',
      videoPubs: [pub2],
    );
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, {'@bob:example.org|DEV2|screenShare'});
    verify(() => pub2.subscribe()).called(1);
  });

  test('設定 OFF では新規配信を自動視聴せず、通話中に ON へ切り替えても既存配信は開かない', () async {
    final vc = createController(autoWatchVideoStreams: false);
    addTearDown(vc.dispose);

    vc.debugRebuildParticipantsForTest();
    vc.debugSeedStreamBaselineForTest();

    final pub1 = makeVideoPub(lk.TrackSource.screenShareVideo, sid: 'TR_1');
    remoteParticipants['@alice:example.org:DEV1'] = makeRemoteParticipant(
      '@alice:example.org:DEV1',
      videoPubs: [pub1],
    );
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, isEmpty);
    verifyNever(() => pub1.subscribe());

    // 通話中に設定を ON にしても既に出ている配信は開かない。
    vc.setAutoWatchVideoStreams(true);
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, isEmpty);

    // 切替後に開始された配信は自動視聴される。
    final pub2 = makeVideoPub(lk.TrackSource.camera, sid: 'TR_2');
    remoteParticipants['@bob:example.org:DEV2'] = makeRemoteParticipant(
      '@bob:example.org:DEV2',
      videoPubs: [pub2],
    );
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, {'@bob:example.org|DEV2|camera'});
    verify(() => pub2.subscribe()).called(1);
  });

  test('再接続完了時は手動停止済み・再接続中出現の配信をベースラインへ静かに登録し、再接続後の新規配信は自動視聴される', () async {
    final vc = createController(autoWatchVideoStreams: true);
    addTearDown(vc.dispose);

    vc.debugRebuildParticipantsForTest();
    vc.debugSeedStreamBaselineForTest();

    // 再接続前に開始された配信を手動停止しておく。
    final pub0 = makeVideoPub(lk.TrackSource.screenShareVideo, sid: 'TR_0');
    remoteParticipants['@alice:example.org:DEV1'] = makeRemoteParticipant(
      '@alice:example.org:DEV1',
      videoPubs: [pub0],
    );
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, {'@alice:example.org|DEV1|screenShare'});
    vc.unwatchStream('@alice:example.org|DEV1|screenShare');
    expect(vc.state.watchedStreamIds, isEmpty);
    clearInteractions(pub0);

    // 再接続中に新規配信が出現して再接続が完了した場合も、手動停止済み・既存配信ともベースラインとして静かに登録する。
    vc.debugHandleLivekitEventForTest(const lk.RoomReconnectingEvent());
    expect(vc.state.status, VoiceConnectionStatus.reconnecting);

    final pub1 = makeVideoPub(lk.TrackSource.screenShareVideo, sid: 'TR_rec');
    remoteParticipants['@carol:example.org:DEV3'] = makeRemoteParticipant(
      '@carol:example.org:DEV3',
      videoPubs: [pub1],
    );
    vc.debugHandleLivekitEventForTest(const lk.RoomReconnectedEvent());

    expect(vc.state.status, VoiceConnectionStatus.connected);
    expect(vc.state.watchedStreamIds, isEmpty);
    verifyNever(() => pub0.subscribe());
    verifyNever(() => pub1.subscribe());

    // 再接続後に新しく開始された配信は再び自動視聴される。
    final pub2 = makeVideoPub(lk.TrackSource.camera, sid: 'TR_2');
    remoteParticipants['@bob:example.org:DEV2'] = makeRemoteParticipant(
      '@bob:example.org:DEV2',
      videoPubs: [pub2],
    );
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, {'@bob:example.org|DEV2|camera'});
    verify(() => pub2.subscribe()).called(1);
    verifyNever(() => pub0.subscribe());
    verifyNever(() => pub1.subscribe());
  });

  test('メンバーシップ遅延解決でハッシュ化 ID が移行されても参加前配信を誤って自動視聴しない', () async {
    const membership = RtcCallMembership(
      kind: RtcMembershipKind.rtc,
      userId: '@alice:example.org',
      deviceId: 'DEV1',
      application: kCallApplication,
      callId: kRoomCallId,
      eventTs: 1,
      content: {},
    );
    final hashedIdentity = membership.hashedBackendIdentity;
    final session = _MockMatrixRtcSession();
    var currentMemberships = <RtcCallMembership>[];
    when(() => session.memberships).thenAnswer((_) => currentMemberships);

    final existingPub = makeVideoPub(
      lk.TrackSource.screenShareVideo,
      sid: 'TR_hash',
    );
    remoteParticipants[hashedIdentity] = makeRemoteParticipant(
      hashedIdentity,
      videoPubs: [existingPub],
    );

    final vc = createController(autoWatchVideoStreams: true);
    addTearDown(vc.dispose);
    vc.debugSetSessionForTest(session);

    vc.debugRebuildParticipantsForTest();
    vc.debugSeedStreamBaselineForTest();

    // メンバーシップが遅延到着してハッシュ化 ID が正規 ID へ解決される。
    currentMemberships = [membership];
    vc.debugRebuildParticipantsForTest();

    expect(vc.state.videoStreams.map((s) => s.streamId), [
      '@alice:example.org|DEV1|screenShare',
    ]);
    expect(vc.state.watchedStreamIds, isEmpty);
    verifyNever(() => existingPub.subscribe());
  });

  test('通話中に設定を ON → OFF に切り替えても視聴中の配信は閉じず、切替後の新規配信のみ自動視聴しない', () async {
    final vc = createController(autoWatchVideoStreams: true);
    addTearDown(vc.dispose);

    vc.debugRebuildParticipantsForTest();
    vc.debugSeedStreamBaselineForTest();

    final pub1 = makeVideoPub(lk.TrackSource.screenShareVideo, sid: 'TR_1');
    remoteParticipants['@alice:example.org:DEV1'] = makeRemoteParticipant(
      '@alice:example.org:DEV1',
      videoPubs: [pub1],
    );
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, {'@alice:example.org|DEV1|screenShare'});

    // OFF に切り替えても視聴中の配信は維持される。
    vc.setAutoWatchVideoStreams(false);
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, {'@alice:example.org|DEV1|screenShare'});

    // 切替後に開始された新規配信は自動視聴されない。
    final pub2 = makeVideoPub(lk.TrackSource.camera, sid: 'TR_2');
    remoteParticipants['@bob:example.org:DEV2'] = makeRemoteParticipant(
      '@bob:example.org:DEV2',
      videoPubs: [pub2],
    );
    vc.debugRebuildParticipantsForTest();
    expect(vc.state.watchedStreamIds, {'@alice:example.org|DEV1|screenShare'});
    verifyNever(() => pub2.subscribe());
  });

  test('画面共有の自動視聴時に screenShareAudio トラックも同時に購読される', () async {
    final vc = createController(autoWatchVideoStreams: true);
    addTearDown(vc.dispose);

    vc.debugRebuildParticipantsForTest();
    vc.debugSeedStreamBaselineForTest();

    final videoPub = makeVideoPub(
      lk.TrackSource.screenShareVideo,
      sid: 'TR_ss_v',
    );
    final audioPub = makeAudioPub(
      lk.TrackSource.screenShareAudio,
      sid: 'TR_ss_a',
    );
    remoteParticipants['@alice:example.org:DEV1'] = makeRemoteParticipant(
      '@alice:example.org:DEV1',
      videoPubs: [videoPub],
      audioPubs: [audioPub],
    );
    vc.debugRebuildParticipantsForTest();

    expect(vc.state.watchedStreamIds, {'@alice:example.org|DEV1|screenShare'});
    verify(() => videoPub.subscribe()).called(1);
    verify(() => audioPub.subscribe()).called(1);
  });

  test(
    'minimizeStream は購読を維持したまま最小化し、watchStream で復元・unwatchStream で両方解除する',
    () async {
      final vc = createController(autoWatchVideoStreams: true);
      addTearDown(vc.dispose);

      vc.debugRebuildParticipantsForTest();
      vc.debugSeedStreamBaselineForTest();

      const streamId = '@alice:example.org|DEV1|screenShare';
      final videoPub = makeVideoPub(
        lk.TrackSource.screenShareVideo,
        sid: 'TR_ss_v',
      );
      final audioPub = makeAudioPub(
        lk.TrackSource.screenShareAudio,
        sid: 'TR_ss_a',
      );
      remoteParticipants['@alice:example.org:DEV1'] = makeRemoteParticipant(
        '@alice:example.org:DEV1',
        videoPubs: [videoPub],
        audioPubs: [audioPub],
      );
      vc.debugRebuildParticipantsForTest();
      expect(vc.state.watchedStreamIds, {streamId});
      expect(vc.state.minimizedStreamIds, isEmpty);

      // 最小化しても購読は解除されない。
      vc.minimizeStream(streamId);
      expect(vc.state.watchedStreamIds, {streamId});
      expect(vc.state.minimizedStreamIds, {streamId});
      verifyNever(() => videoPub.unsubscribe());
      verifyNever(() => audioPub.unsubscribe());

      // 再構築しても最小化状態が維持される。
      vc.debugRebuildParticipantsForTest();
      expect(vc.state.watchedStreamIds, {streamId});
      expect(vc.state.minimizedStreamIds, {streamId});
      verifyNever(() => videoPub.unsubscribe());

      // watchStream で最小化だけ解除され、再購読は走らない。
      vc.watchStream(streamId);
      expect(vc.state.watchedStreamIds, {streamId});
      expect(vc.state.minimizedStreamIds, isEmpty);
      verifyNever(() => videoPub.unsubscribe());
      verify(() => videoPub.subscribe()).called(1);
      verify(() => audioPub.subscribe()).called(1);

      // 実際の購読完了後の状態を模擬し、視聴終了で購読解除されることを確認する。
      when(() => videoPub.subscribed).thenReturn(true);
      when(() => audioPub.subscribed).thenReturn(true);

      // 最小化してから unwatchStream すると両方解除され、購読も解除される。
      vc.minimizeStream(streamId);
      expect(vc.state.minimizedStreamIds, {streamId});
      vc.unwatchStream(streamId);
      expect(vc.state.watchedStreamIds, isEmpty);
      expect(vc.state.minimizedStreamIds, isEmpty);
      verify(() => videoPub.unsubscribe()).called(1);
      verify(() => audioPub.unsubscribe()).called(1);
    },
  );

  test(
    '最小化中の配信が終了すると watchedStreamIds と minimizedStreamIds の両方から消える',
    () async {
      final vc = createController(autoWatchVideoStreams: true);
      addTearDown(vc.dispose);

      vc.debugRebuildParticipantsForTest();
      vc.debugSeedStreamBaselineForTest();

      const streamId = '@alice:example.org|DEV1|screenShare';
      final pub = makeVideoPub(lk.TrackSource.screenShareVideo, sid: 'TR_ss_v');
      remoteParticipants['@alice:example.org:DEV1'] = makeRemoteParticipant(
        '@alice:example.org:DEV1',
        videoPubs: [pub],
      );
      vc.debugRebuildParticipantsForTest();
      vc.minimizeStream(streamId);
      expect(vc.state.minimizedStreamIds, {streamId});

      remoteParticipants.remove('@alice:example.org:DEV1');
      vc.debugRebuildParticipantsForTest();
      expect(vc.state.watchedStreamIds, isEmpty);
      expect(vc.state.minimizedStreamIds, isEmpty);
    },
  );
}
