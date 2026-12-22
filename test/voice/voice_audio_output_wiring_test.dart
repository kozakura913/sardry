// 出力デバイス適用の配線（VoiceController.join と Subscriber SFU 接続・再接続）のテスト。

import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/controller/voice_audio_output_controller.dart';
import 'package:sardry/features/voice/controller/voice_subscriber_sfu_manager.dart';
import 'package:sardry/features/voice/rtc/call_membership_models.dart';
import 'package:sardry/features/voice/rtc/livekit_token.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockMatrixRoom extends Mock implements Room {}

class _MockLkRoom extends Mock implements lk.Room {}

class _MockEventsListener extends Mock
    implements lk.EventsListener<lk.RoomEvent> {}

class _MockAudioOutput extends Mock implements VoiceAudioOutputController {}

FutureOr<void> _noopRoomEvent(lk.RoomEvent _) {}

bool _alwaysFalse() => false;

lk.MediaDevice _output(String id, String label) =>
    lk.MediaDevice(id, label, 'audiooutput', null);

void main() {
  final hdmi = _output('hdmi-1', 'HDMI');
  final pulseDefault = _output('default: Speakers', 'default: Speakers');

  setUpAll(() {
    sqfliteFfiInit();
    registerFallbackValue(_MockMatrixRoom());
    registerFallbackValue(_MockLkRoom());
    registerFallbackValue(_MockEventsListener());
    registerFallbackValue(const lk.ConnectOptions());
    registerFallbackValue(_noopRoomEvent);
    registerFallbackValue(_alwaysFalse);
    registerFallbackValue('');
  });

  _MockLkRoom stubLkRoom({
    List<FutureOr<void> Function(lk.RoomEvent)>? listeners,
  }) {
    final room = _MockLkRoom();
    final listener = _MockEventsListener();
    when(() => room.createListener()).thenReturn(listener);
    when(() => listener.listen(any())).thenAnswer((inv) {
      final callback =
          inv.positionalArguments[0] as FutureOr<void> Function(lk.RoomEvent);
      listeners?.add(callback);
      return () async {};
    });
    when(() => listener.dispose()).thenAnswer((_) async => true);
    when(
      () => room.connect(
        any(),
        any(),
        connectOptions: any(named: 'connectOptions'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => room.remoteParticipants,
    ).thenReturn(UnmodifiableMapView(const <String, lk.RemoteParticipant>{}));
    when(() => room.connectionState)
        .thenReturn(lk.ConnectionState.disconnected);
    when(() => room.disconnect()).thenAnswer((_) async {});
    when(() => room.dispose()).thenAnswer((_) async => true);
    return room;
  }

  _MockMatrixRoom stubMatrixRoom(String id) {
    final room = _MockMatrixRoom();
    when(() => room.id).thenReturn(RoomId(id));
    when(() => room.encrypted).thenReturn(false);
    return room;
  }

  MockClient joinHttpClient() => MockClient((req) async {
    if (req.method == 'GET' && req.url.path.endsWith('/rtc/transports')) {
      return http.Response(
        jsonEncode({
          'transports': [
            {'type': 'm.livekit', 'url': 'https://sfu.example.org'},
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (req.method == 'POST' &&
        req.url.path.endsWith('/rtc/livekit/get_token')) {
      return http.Response(
        jsonEncode({'jwt': 'a.b.c'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    return http.Response('not found', 404);
  });

  group('VoiceController.join の出力デバイス適用', () {
    late Client client;

    setUp(() async {
      client = Client(
        'audio-output-wiring-test',
        database: await MatrixSdkDatabase.init(
          'audio_output_wiring_${DateTime.now().microsecondsSinceEpoch}',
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
      client.homeserver = Uri.parse('https://hs.example.org');
      client.accessToken = 'token';
    });

    tearDown(() async {
      await client.dispose(closeDatabase: true);
    });

    test('join 時に applyToRoom を出力デバイス ID 付きで呼ぶ', () async {
      final matrixRoom = stubMatrixRoom('!voice:example.org');
      final lkRoom = stubLkRoom();
      final appliedRooms = <lk.Room>[];
      final appliedIds = <String?>[];
      final audioOutput = _MockAudioOutput();
      when(
        () => audioOutput.applyToRoom(
          any(),
          any(),
          isCancelled: any(named: 'isCancelled'),
        ),
      ).thenAnswer((inv) async {
        appliedRooms.add(inv.positionalArguments[0] as lk.Room);
        appliedIds.add(inv.positionalArguments[1] as String?);
        throw StateError('stop after apply');
      });

      final vc = VoiceController(
        client,
        settings: const AudioSettings(outputDeviceId: 'hdmi-1'),
        httpClient: joinHttpClient(),
        audioOutput: audioOutput,
        isAudioBackendAvailable: () => true,
        lkRoomFactory: (_) => lkRoom,
      );
      addTearDown(vc.dispose);

      await vc.join(matrixRoom);

      expect(appliedRooms, [lkRoom]);
      expect(appliedIds, ['hdmi-1']);
      expect(vc.state.status, VoiceConnectionStatus.failed);
    });

    test('join 中に退出して世代が変わったら出力デバイスを適用しない', () async {
      final matrixRoom = stubMatrixRoom('!voice:example.org');
      final lkRoom = stubLkRoom();
      final findStarted = Completer<void>();
      final findResult = Completer<lk.MediaDevice?>();
      final selected = <lk.MediaDevice>[];
      final audioOutput = VoiceAudioOutputController(
        findDevice: (id, {required input}) {
          if (!findStarted.isCompleted) findStarted.complete();
          return findResult.future;
        },
        audioOutputs: () async => [pulseDefault],
        selectRoom: (room, device) async => selected.add(device),
      );

      final vc = VoiceController(
        client,
        settings: const AudioSettings(outputDeviceId: 'hdmi-1'),
        httpClient: joinHttpClient(),
        audioOutput: audioOutput,
        isAudioBackendAvailable: () => true,
        lkRoomFactory: (_) => lkRoom,
      );
      addTearDown(vc.dispose);

      final joinFuture = vc.join(matrixRoom);
      await findStarted.future.timeout(const Duration(seconds: 2));

      final leaveFuture = vc.leave();
      findResult.complete(hdmi);
      await Future.wait([joinFuture, leaveFuture]);

      expect(selected, isEmpty);
    });
  });

  group('VoiceSubscriberSfuManager の出力デバイス適用', () {
    late _MockMatrixRoom matrixRoom;

    setUp(() {
      matrixRoom = stubMatrixRoom('!voice:example.org');
    });

    RtcCallMembership remoteMembership() => RtcCallMembership(
      kind: RtcMembershipKind.session,
      userId: '@bob:example.org',
      deviceId: 'DEV1',
      application: kCallApplication,
      callId: kRoomCallId,
      eventTs: 1,
      content: const {},
      transports: [
        RtcTransport.livekit(livekitServiceUrl: 'https://lk.example.org'),
      ],
    );

    VoiceSubscriberSfuManager createManager({
      required LivekitTokenProvider tokens,
      required VoiceAudioOutputController audioOutput,
      required lk.Room Function(lk.RoomOptions options) lkRoomFactory,
    }) => VoiceSubscriberSfuManager(
      generation: () => 1,
      matrixRoom: () => matrixRoom,
      tokenProvider: () => tokens,
      publishTransportKeys: () => const {},
      ownUserId: () => '@me:example.org',
      ownDeviceId: () => 'DEV0',
      encryption: () => null,
      outputDeviceId: () => hdmi.deviceId,
      audioOutput: audioOutput,
      applyRemoteAudio: (identity, track, {required source}) async {},
      forgetPendingSid: (_) {},
      clearPendingForRoom: (_) {},
      syncParticipant: (_, _) {},
      syncPublication: (_, _, _) {},
      syncAllSubscriptions: () {},
      rebuildParticipants: () {},
      roomFactory: lkRoomFactory,
      connectRoom: (room, url, jwt) async {},
      retryDelay: (_) => Duration.zero,
    );

    LivekitTokenProvider createTokens(MockClient httpClient) =>
        LivekitTokenProvider(
          openIdToken: () async => const RtcOpenIdToken(
            accessToken: 'openid',
            tokenType: 'Bearer',
            matrixServerName: 'example.org',
            expiresIn: 3600,
          ),
          endpointOrder: const [LivekitTokenEndpoint.sfuGet],
          httpClient: httpClient,
          homeserver: Uri.parse('https://hs.example.org'),
          accessToken: () => 'token',
        );

    MockClient tokenHttpClient() => MockClient((req) async {
      if (req.method == 'POST' && req.url.path.endsWith('/sfu/get')) {
        return http.Response(
          jsonEncode({'url': 'wss://sub.example.org', 'jwt': 'a.b.c'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('not found', 404);
    });

    test('接続完了時に applyToRoom を設定中の出力デバイスで呼ぶ', () async {
      final rooms = <lk.Room>[];
      final listeners = <FutureOr<void> Function(lk.RoomEvent)>[];
      final appliedRooms = <lk.Room>[];
      final appliedDevices = <lk.MediaDevice>[];
      final applied = Completer<void>();
      final audioOutput = VoiceAudioOutputController(
        findDevice: (id, {required input}) async =>
            id == hdmi.deviceId ? hdmi : null,
        audioOutputs: () async => [pulseDefault],
        selectRoom: (room, device) async {
          appliedRooms.add(room);
          appliedDevices.add(device);
          if (!applied.isCompleted) applied.complete();
        },
      );
      final manager = createManager(
        tokens: createTokens(tokenHttpClient()),
        audioOutput: audioOutput,
        lkRoomFactory: (_) {
          final room = stubLkRoom(listeners: listeners);
          rooms.add(room);
          return room;
        },
      );

      manager.sync(1, [remoteMembership()]);
      await applied.future.timeout(const Duration(seconds: 2));

      expect(appliedRooms, [rooms.single]);
      expect(appliedDevices, [hdmi]);

      final handles = manager.beginTeardown();
      await manager.disposeHandles(handles);
    });

    test('切断後の再接続時にも同じ出力デバイスを適用する', () async {
      final rooms = <lk.Room>[];
      final listeners = <FutureOr<void> Function(lk.RoomEvent)>[];
      final appliedRooms = <lk.Room>[];
      final appliedDevices = <lk.MediaDevice>[];
      final firstApplied = Completer<void>();
      final secondApplied = Completer<void>();
      final audioOutput = VoiceAudioOutputController(
        findDevice: (id, {required input}) async =>
            id == hdmi.deviceId ? hdmi : null,
        audioOutputs: () async => [pulseDefault],
        selectRoom: (room, device) async {
          appliedRooms.add(room);
          appliedDevices.add(device);
          if (appliedRooms.length == 1 && !firstApplied.isCompleted) {
            firstApplied.complete();
          } else if (appliedRooms.length == 2 && !secondApplied.isCompleted) {
            secondApplied.complete();
          }
        },
      );
      final manager = createManager(
        tokens: createTokens(tokenHttpClient()),
        audioOutput: audioOutput,
        lkRoomFactory: (_) {
          final room = stubLkRoom(listeners: listeners);
          rooms.add(room);
          return room;
        },
      );

      manager.sync(1, [remoteMembership()]);
      await firstApplied.future.timeout(const Duration(seconds: 2));
      // 接続処理の finally（connecting = false）まで完了させる。
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(appliedRooms, hasLength(1));
      expect(listeners, hasLength(1));

      await Future<void>.sync(
        () => listeners.single(
          lk.RoomDisconnectedEvent(
            reason: lk.DisconnectReason.duplicateIdentity,
          ),
        ),
      );
      await secondApplied.future.timeout(const Duration(seconds: 2));

      expect(rooms, hasLength(2));
      expect(appliedRooms, [rooms[0], rooms[1]]);
      expect(appliedDevices, [hdmi, hdmi]);

      final handles = manager.beginTeardown();
      await manager.disposeHandles(handles);
    });
  });
}
