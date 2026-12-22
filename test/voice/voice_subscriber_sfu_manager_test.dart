// VoiceSubscriberSfuManager の settlingRooms / reconnecting 状態遷移と
// 接続ウィンドウ中の新規配信の扱いを直接検証するユニットテスト。

import 'dart:async';
import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/voice/controller/voice_audio_output_controller.dart';
import 'package:sardry/features/voice/controller/voice_subscriber_sfu_manager.dart';
import 'package:sardry/features/voice/controller/voice_track_subscriptions.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/livekit_token.dart';

class _MockMatrixRoom extends Mock implements Room {}

class _MockLkRoom extends Mock implements lk.Room {}

class _MockTokenProvider extends Mock implements LivekitTokenProvider {}

class _MockRemoteParticipant extends Mock implements lk.RemoteParticipant {}

class _MockRemoteVideoPublication extends Mock
    implements lk.RemoteTrackPublication<lk.RemoteVideoTrack> {}

class _FakeEventsListener extends Fake
    implements lk.EventsListener<lk.RoomEvent> {
  void Function(lk.RoomEvent)? _handler;
  bool disposed = false;

  @override
  lk.CancelListenFunc listen(void Function(lk.RoomEvent) onEvent) {
    _handler = onEvent;
    return () async {
      _handler = null;
    };
  }

  void emit(lk.RoomEvent event) {
    if (disposed) return;
    _handler?.call(event);
  }

  @override
  Future<bool> dispose() async {
    disposed = true;
    _handler = null;
    return true;
  }
}

void main() {
  late _MockMatrixRoom matrixRoom;
  late _MockTokenProvider tokenProvider;
  late _MockLkRoom lkRoom;
  late _FakeEventsListener listener;
  late Map<String, lk.RemoteParticipant> remoteParticipants;

  final remoteMembership = RtcCallMembership(
    kind: RtcMembershipKind.rtc,
    userId: '@bob:remote.example',
    deviceId: 'DEV2',
    application: kCallApplication,
    callId: kRoomCallId,
    eventTs: 1,
    transports: [
      RtcTransport.livekit(
        livekitServiceUrl: 'https://sfu.remote.example/jwt',
        livekitAlias: '!voice:example.org',
      ),
    ],
    content: const {},
  );

  setUpAll(() {
    registerFallbackValue(const lk.ConnectOptions());
  });

  setUp(() {
    matrixRoom = _MockMatrixRoom();
    tokenProvider = _MockTokenProvider();
    lkRoom = _MockLkRoom();
    listener = _FakeEventsListener();
    remoteParticipants = {};

    when(() => matrixRoom.id).thenReturn(const RoomId('!voice:example.org'));
    when(() => matrixRoom.encrypted).thenReturn(false);

    when(
      () => tokenProvider.getSfuConfig(
        serviceUrl: any(named: 'serviceUrl'),
        roomId: any(named: 'roomId'),
        userId: any(named: 'userId'),
        deviceId: any(named: 'deviceId'),
        memberId: any(named: 'memberId'),
      ),
    ).thenAnswer(
      (_) async => const LivekitSfuConfig(
        url: 'wss://sfu.remote.example',
        jwt: 'jwt-token',
        identity: '@me:example.org:DEV1',
        livekitRoom: '!voice:example.org',
        endpoint: LivekitTokenEndpoint.sfuGet,
      ),
    );

    when(() => lkRoom.createListener()).thenReturn(listener);
    when(() => lkRoom.remoteParticipants)
        .thenAnswer((_) => UnmodifiableMapView(remoteParticipants));
    when(() => lkRoom.connectionState).thenReturn(lk.ConnectionState.connected);
    when(() => lkRoom.disconnect()).thenAnswer((_) async {});
    when(() => lkRoom.dispose()).thenAnswer((_) async => true);
  });

  _MockRemoteVideoPublication makeVideoPub(
    lk.TrackSource source, {
    required String sid,
  }) {
    final pub = _MockRemoteVideoPublication();
    when(() => pub.kind).thenReturn(lk.TrackType.VIDEO);
    when(() => pub.source).thenReturn(source);
    when(() => pub.muted).thenReturn(false);
    when(() => pub.track).thenReturn(null);
    when(() => pub.sid).thenReturn(sid);
    when(() => pub.subscribed).thenReturn(false);
    when(() => pub.subscriptionAllowed).thenReturn(true);
    when(() => pub.subscribe()).thenAnswer((_) async {});
    when(() => pub.unsubscribe()).thenAnswer((_) async {});
    return pub;
  }

  _MockRemoteParticipant makeRemoteParticipant(
    String identity, {
    required List<lk.RemoteTrackPublication<lk.RemoteVideoTrack>> videoPubs,
  }) {
    final p = _MockRemoteParticipant();
    when(() => p.identity).thenReturn(identity);
    when(() => p.audioTrackPublications).thenReturn(const []);
    when(() => p.videoTrackPublications).thenReturn(videoPubs);
    when(() => p.trackPublications)
        .thenReturn({for (final pub in videoPubs) pub.sid: pub});
    return p;
  }

  test('initialJoin: true では connect 完了直後まで settlingRooms に含め、'
      '既存配信のみベースライン化して直後の新規配信は自動視聴できる', () async {
    final connectCompleter = Completer<void>();
    final outputDeviceCompleter = Completer<lk.MediaDevice?>();

    when(
      () => lkRoom.connect(
        any(),
        any(),
        connectOptions: any(named: 'connectOptions'),
      ),
    ).thenAnswer((_) => connectCompleter.future);

    final existingPub = makeVideoPub(
      lk.TrackSource.screenShareVideo,
      sid: 'TR_existing',
    );
    remoteParticipants['@bob:remote.example:DEV2'] = makeRemoteParticipant(
      '@bob:remote.example:DEV2',
      videoPubs: [existingPub],
    );

    final subscriptions = VoiceTrackSubscriptionController(
      allRooms: () => [lkRoom],
      keyForIdentity: (id) => id.replaceFirst(':DEV2', '|DEV2'),
      isDeafened: () => false,
      isStreamAudioMuted: (_) => false,
    );
    subscriptions.seedStreamBaseline(const []);

    late VoiceSubscriberSfuManager manager;
    final settlingDuringRebuild = <bool>[];
    void simulateRebuild() {
      final isSettling = manager.settlingRooms.contains(lkRoom);
      settlingDuringRebuild.add(isSettling);
      final activeIds = <String>{
        for (final p in lkRoom.remoteParticipants.values)
          for (final pub in p.videoTrackPublications)
            if (!pub.muted)
              '${p.identity.replaceFirst(':DEV2', '|DEV2')}|'
                  '${pub.source == lk.TrackSource.screenShareVideo ? 'screenShare' : 'camera'}',
      };
      subscriptions.recordActiveStreams(
        activeIds,
        autoWatch: true,
        silentStreamIds: isSettling ? activeIds : const {},
      );
    }

    manager = VoiceSubscriberSfuManager(
      generation: () => 1,
      matrixRoom: () => matrixRoom,
      tokenProvider: () => tokenProvider,
      publishTransportKeys: () => const {'https://sfu.local.example/jwt'},
      ownUserId: () => '@me:example.org',
      ownDeviceId: () => 'DEV1',
      encryption: () => null,
      outputDeviceId: () => 'out-1',
      audioOutput: VoiceAudioOutputController(
        findDevice: (_, {required input}) => outputDeviceCompleter.future,
        audioOutputs: () async => const [],
      ),
      applyRemoteAudio: (_, _, {required source}) async {},
      forgetPendingSid: (_) {},
      clearPendingForRoom: (_) {},
      syncParticipant: (_, _) {},
      syncPublication: (_, _, _) {},
      syncAllSubscriptions: () {},
      rebuildParticipants: simulateRebuild,
      roomFactory: (_) => lkRoom,
    );

    manager.sync(1, [remoteMembership], initialJoin: true);
    await Future<void>.delayed(Duration.zero);

    // connect() 進行中は settlingRooms に含まれ、別経路 rebuild でも既存配信は自動視聴されない。
    expect(manager.settlingRooms, [lkRoom]);
    simulateRebuild();
    expect(subscriptions.watchedStreamIds, isEmpty);

    // connect() 完了 → 既存配信の静かな rebuild 後に settling が即座に解除される。
    connectCompleter.complete();
    await Future<void>.delayed(Duration.zero);
    expect(manager.settlingRooms, isEmpty);
    expect(subscriptions.watchedStreamIds, isEmpty);

    // まだ setAudioOutputDevice 用の findDevice が完了前（接続ウィンドウ中）に
    // 新しく開始されたカメラ配信は自動視聴される。
    final newPub = makeVideoPub(lk.TrackSource.camera, sid: 'TR_new');
    final updatedParticipant = makeRemoteParticipant(
      '@bob:remote.example:DEV2',
      videoPubs: [existingPub, newPub],
    );
    remoteParticipants['@bob:remote.example:DEV2'] = updatedParticipant;
    listener.emit(
      lk.TrackPublishedEvent(
        participant: updatedParticipant,
        publication: newPub,
      ),
    );

    expect(subscriptions.watchedStreamIds, {'@bob:remote.example|DEV2|camera'});

    outputDeviceCompleter.complete(null);
    await Future<void>.delayed(Duration.zero);
    expect(manager.settlingRooms, isEmpty);

    final handles = manager.beginTeardown();
    await manager.disposeHandles(handles);
  });

  test('initialJoin: false（参加後に新規追加された別 SFU）では settlingRooms に入れず、'
      'その SFU で開始された配信を自動視聴する', () async {
    final connectCompleter = Completer<void>();
    when(
      () => lkRoom.connect(
        any(),
        any(),
        connectOptions: any(named: 'connectOptions'),
      ),
    ).thenAnswer((_) => connectCompleter.future);

    final newPub = makeVideoPub(
      lk.TrackSource.screenShareVideo,
      sid: 'TR_midcall',
    );
    remoteParticipants['@bob:remote.example:DEV2'] = makeRemoteParticipant(
      '@bob:remote.example:DEV2',
      videoPubs: [newPub],
    );

    final subscriptions = VoiceTrackSubscriptionController(
      allRooms: () => [lkRoom],
      keyForIdentity: (id) => id.replaceFirst(':DEV2', '|DEV2'),
      isDeafened: () => false,
      isStreamAudioMuted: (_) => false,
    );
    subscriptions.seedStreamBaseline(const []);

    late VoiceSubscriberSfuManager manager;
    manager = VoiceSubscriberSfuManager(
      generation: () => 1,
      matrixRoom: () => matrixRoom,
      tokenProvider: () => tokenProvider,
      publishTransportKeys: () => const {'https://sfu.local.example/jwt'},
      ownUserId: () => '@me:example.org',
      ownDeviceId: () => 'DEV1',
      encryption: () => null,
      outputDeviceId: () => null,
      audioOutput: VoiceAudioOutputController(
        findDevice: (_, {required input}) async => null,
        audioOutputs: () async => const [],
      ),
      applyRemoteAudio: (_, _, {required source}) async {},
      forgetPendingSid: (_) {},
      clearPendingForRoom: (_) {},
      syncParticipant: (_, _) {},
      syncPublication: (_, _, _) {},
      syncAllSubscriptions: () {},
      rebuildParticipants: () {
        final isSettling = manager.settlingRooms.contains(lkRoom);
        subscriptions.recordActiveStreams(
          const {'@bob:remote.example|DEV2|screenShare'},
          autoWatch: true,
          silentStreamIds: isSettling
              ? const {'@bob:remote.example|DEV2|screenShare'}
              : const {},
        );
      },
      roomFactory: (_) => lkRoom,
    );

    // 参加後のメンバーシップ更新（initialJoin: false）。
    manager.sync(1, [remoteMembership]);
    await Future<void>.delayed(Duration.zero);

    expect(manager.settlingRooms, isEmpty);

    connectCompleter.complete();
    await Future<void>.delayed(Duration.zero);

    expect(manager.settlingRooms, isEmpty);
    expect(subscriptions.watchedStreamIds, {
      '@bob:remote.example|DEV2|screenShare',
    });

    final handles = manager.beginTeardown();
    await manager.disposeHandles(handles);
  });

  test(
    'RoomReconnectingEvent / RoomAttemptReconnectEvent / '
    'RoomReconnectedEvent / RoomDisconnectedEvent / dispose / generation の遷移',
    () async {
      when(
        () => lkRoom.connect(
          any(),
          any(),
          connectOptions: any(named: 'connectOptions'),
        ),
      ).thenAnswer((_) async {});

      var gen = 1;
      final settlingObservedInRebuild = <bool>[];
      late VoiceSubscriberSfuManager manager;

      manager = VoiceSubscriberSfuManager(
        generation: () => gen,
        matrixRoom: () => matrixRoom,
        tokenProvider: () => tokenProvider,
        publishTransportKeys: () => const {'https://sfu.local.example/jwt'},
        ownUserId: () => '@me:example.org',
        ownDeviceId: () => 'DEV1',
        encryption: () => null,
        outputDeviceId: () => null,
        audioOutput: VoiceAudioOutputController(
          findDevice: (_, {required input}) async => null,
          audioOutputs: () async => const [],
        ),
        applyRemoteAudio: (_, _, {required source}) async {},
        forgetPendingSid: (_) {},
        clearPendingForRoom: (_) {},
        syncParticipant: (_, _) {},
        syncPublication: (_, _, _) {},
        syncAllSubscriptions: () {},
        rebuildParticipants: () {
          settlingObservedInRebuild.add(manager.settlingRooms.contains(lkRoom));
        },
        roomFactory: (_) => lkRoom,
      );

      manager.sync(1, [remoteMembership], initialJoin: true);
      await Future<void>.delayed(Duration.zero);
      expect(manager.settlingRooms, isEmpty);
      settlingObservedInRebuild.clear();

      // 1. RoomReconnectingEvent → settlingRooms に入る。
      listener.emit(const lk.RoomReconnectingEvent());
      expect(manager.settlingRooms, [lkRoom]);
      expect(settlingObservedInRebuild.last, isTrue);

      // 2. RoomReconnectedEvent → rebuild 中は settling、rebuild 後に自動解除。
      listener.emit(const lk.RoomReconnectedEvent());
      expect(settlingObservedInRebuild.last, isTrue);
      expect(manager.settlingRooms, isEmpty);

      // 3. RoomAttemptReconnectEvent → settlingRooms に入り、
      //    RoomDisconnectedEvent(clientInitiated) で解除される。
      listener.emit(
        const lk.RoomAttemptReconnectEvent(
          attempt: 1,
          maxAttemptsRetry: 3,
          nextRetryDelaysInMs: 1000,
        ),
      );
      expect(manager.settlingRooms, [lkRoom]);
      listener.emit(
        lk.RoomDisconnectedEvent(reason: lk.DisconnectReason.clientInitiated),
      );
      expect(manager.settlingRooms, isEmpty);

      // 4. generation 不一致のイベントは無視され settlingRooms に入らない。
      gen = 2;
      listener.emit(const lk.RoomReconnectingEvent());
      expect(manager.settlingRooms, isEmpty);

      // 5. beginTeardown() で settlingRooms から除外され、以降のイベントも無視される。
      gen = 1;
      listener.emit(const lk.RoomReconnectingEvent());
      expect(manager.settlingRooms, [lkRoom]);
      final handles = manager.beginTeardown();
      expect(manager.settlingRooms, isEmpty);
      listener.emit(const lk.RoomReconnectingEvent());
      expect(manager.settlingRooms, isEmpty);
      await manager.disposeHandles(handles);
    },
  );
}
