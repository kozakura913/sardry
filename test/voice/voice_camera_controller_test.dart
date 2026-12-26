// VoiceController のローカルカメラ制御（開始・停止・中断・再接続・設定連動）のテスト。

import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_error_format.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/platform/platform_init.dart';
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

class _MockCameraTrack extends Mock implements lk.LocalVideoTrack {}

class _MockCameraPublication extends Mock
    implements lk.LocalTrackPublication<lk.LocalVideoTrack> {}

class _MockMatrixRoom extends Mock implements Room {}

class _MockUser extends Mock implements User {}

class _FakeMediaStreamTrack extends Fake implements rtc.MediaStreamTrack {}

class _MockRtpSender extends Mock implements rtc.RTCRtpSender {}

class _FakeCameraNetworkMonitor implements CameraNetworkMonitor {
  _FakeCameraNetworkMonitor({
    CameraNetworkType initial = CameraNetworkType.wifi,
    this.throwOnCurrent = false,
  }) : _current = initial;

  CameraNetworkType _current;
  bool throwOnCurrent;
  Future<CameraNetworkType> Function()? onCurrentNetwork;
  final _controller = StreamController<CameraNetworkType>.broadcast();

  bool get hasListener => _controller.hasListener;

  @override
  Future<CameraNetworkType> currentNetwork() async {
    if (onCurrentNetwork != null) return onCurrentNetwork!();
    if (throwOnCurrent) throw StateError('network check failed');
    return _current;
  }

  @override
  Stream<CameraNetworkType> get onNetworkChanged => _controller.stream;

  void emit(CameraNetworkType next) {
    _current = next;
    _controller.add(next);
  }

  void emitError(Object error) {
    _controller.addError(error);
  }

  Future<void> close() => _controller.close();
}

void main() {
  late Client client;
  late _MockLkRoom room;
  late _MockLocalParticipant participant;
  late _MockCameraPublication publication;

  setUpAll(() {
    registerFallbackValue(_MockCameraTrack());
    registerFallbackValue(_MockCameraPublication());
    registerFallbackValue(const lk.CameraCaptureOptions());
    registerFallbackValue(const lk.VideoPublishOptions());
    registerFallbackValue(_FakeMediaStreamTrack());
    registerFallbackValue(rtc.RTCRtpParameters());
    registerFallbackValue(const UserId('@me:example.org'));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _TestClient('camera-test');

    room = _MockLkRoom();
    participant = _MockLocalParticipant();
    publication = _MockCameraPublication();
    when(() => room.localParticipant).thenReturn(participant);
    when(() => room.remoteParticipants)
        .thenReturn(UnmodifiableMapView<String, lk.RemoteParticipant>({}));
    when(() => publication.sid).thenReturn('TR_CAM');
    when(() => participant.isSpeaking).thenReturn(false);
    when(() => participant.connectionQuality)
        .thenReturn(lk.ConnectionQuality.unknown);
    when(() => participant.videoTrackPublications).thenReturn([publication]);
    when(() => participant.removePublishedTrack(any()))
        .thenAnswer((_) async {});
    when(() => room.disconnect()).thenAnswer((_) async {});
    when(() => room.dispose()).thenAnswer((_) async => true);
  });

  _MockCameraTrack cameraTrack() {
    final track = _MockCameraTrack();
    when(() => track.stop()).thenAnswer((_) async => true);
    when(() => track.dispose()).thenAnswer((_) async => true);
    return track;
  }

  _MockCameraPublication cameraPublication(
    String sid, [
    lk.LocalVideoTrack? track,
  ]) {
    final pub = _MockCameraPublication();
    when(() => pub.sid).thenReturn(sid);
    if (track != null) when(() => pub.track).thenReturn(track);
    return pub;
  }

  /// `LocalVideoTrack.setCameraPosition` 拡張が内部で呼ぶ API をスタブする。
  void stubSwitchableTrack(_MockCameraTrack track) {
    when(() => track.currentOptions)
        .thenReturn(const lk.CameraCaptureOptions());
    when(() => track.mediaStreamTrack).thenReturn(_FakeMediaStreamTrack());
    // replaceTrackForMultiCodecSimulcast は拡張メソッドなので直接スタブできない。
    // 内部で参照する simulcastCodecs を空にして何もしない状態にする。
    when(() => track.simulcastCodecs).thenReturn({});
  }

  VoiceController createController({
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    Future<lk.LocalVideoTrack> Function(lk.CameraCaptureOptions?)? factory,
    CameraNetworkMonitor? networkMonitor,
  }) {
    return VoiceController(
      client,
      broadcastSettings: broadcastSettings,
      cameraTrackFactory: factory,
      cameraNetworkMonitor: networkMonitor,
    );
  }

  Future<lk.LocalVideoTrack> defaultFactory(
    lk.CameraCaptureOptions? options, {
    required _MockCameraTrack track,
  }) async => track;

  group('VoiceController カメラ開始・停止', () {
    test(
      '初期向きと設定画質の CameraCaptureOptions で生成し、simulcast なしで publish する',
      () async {
        final track = cameraTrack();
        lk.CameraCaptureOptions? capturedOptions;
        final vc = VoiceController(
          client,
          broadcastSettings: const BroadcastSettings(
            defaultCameraFacing: VoiceCameraFacing.front,
          ),
          cameraTrackFactory: (options) async {
            capturedOptions = options;
            return track;
          },
        );
        addTearDown(vc.dispose);
        vc.debugAttachLkRoomForCameraTest(room);
        when(
          () => participant.publishVideoTrack(
            any(),
            publishOptions: any(named: 'publishOptions'),
          ),
        ).thenAnswer((_) async => publication);

        await vc.setCameraEnabled(true);

        expect(capturedOptions, isNotNull);
        expect(capturedOptions!.cameraPosition, lk.CameraPosition.front);
        expect(
          capturedOptions!.params.dimensions,
          const lk.VideoDimensions(1280, 720),
        );
        expect(capturedOptions!.params.encoding?.maxFramerate, 30);
        expect(
          capturedOptions!.params.encoding?.maxBitrate,
          kDefaultCameraWifiBitrateKbps * 1000,
        );

        final capturedTrack = verify(
          () => participant.publishVideoTrack(
            captureAny(),
            publishOptions: captureAny(named: 'publishOptions'),
          ),
        ).captured;
        expect(capturedTrack[0], same(track));
        final pubOpts = capturedTrack[1] as lk.VideoPublishOptions;
        expect(pubOpts.simulcast, isFalse);
        expect(
          pubOpts.degradationPreference,
          lk.DegradationPreference.balanced,
        );
        expect(
          pubOpts.videoEncoding?.maxBitrate,
          kDefaultCameraWifiBitrateKbps * 1000,
        );
        expect(pubOpts.videoEncoding?.maxFramerate, kCameraFps);
        expect(vc.state.cameraEnabled, isTrue);
        expect(vc.state.cameraBusy, isFalse);
      },
    );

    test(
      '停止で removePublishedTrack と stop/dispose を行い、cameraEnabled が false になる',
      () async {
        final track = cameraTrack();
        final vc = createController(
          factory: (options) => defaultFactory(options, track: track),
        );
        addTearDown(vc.dispose);
        vc.debugAttachLkRoomForCameraTest(room);
        when(
          () => participant.publishVideoTrack(
            any(),
            publishOptions: any(named: 'publishOptions'),
          ),
        ).thenAnswer((_) async => publication);

        await vc.setCameraEnabled(true);
        expect(vc.state.cameraEnabled, isTrue);

        await vc.setCameraEnabled(false);

        verify(() => participant.removePublishedTrack('TR_CAM')).called(1);
        verify(() => track.stop()).called(1);
        verify(() => track.dispose()).called(1);
        expect(vc.state.cameraEnabled, isFalse);
        expect(vc.state.cameraBusy, isFalse);
      },
    );

    test(
      'full reconnect で publication の sid が変わっても現在の sid で unpublish する',
      () async {
        final track = cameraTrack();
        // publish 時の古い publication（sid は TR_OLD）。
        when(() => publication.sid).thenReturn('TR_OLD');
        when(() => publication.track).thenReturn(track);
        final vc = createController(
          factory: (options) => defaultFactory(options, track: track),
        );
        addTearDown(vc.dispose);
        vc.debugAttachLkRoomForCameraTest(room);
        when(
          () => participant.publishVideoTrack(
            any(),
            publishOptions: any(named: 'publishOptions'),
          ),
        ).thenAnswer((_) async => publication);

        await vc.setCameraEnabled(true);

        // full reconnect 後の状態: 同じトラックが新しい sid で publish し直される。
        final newPublication = cameraPublication('TR_NEW', track);
        when(() => participant.videoTrackPublications)
            .thenReturn([newPublication]);

        await vc.setCameraEnabled(false);

        verify(() => participant.removePublishedTrack('TR_NEW')).called(1);
        verifyNever(() => participant.removePublishedTrack('TR_OLD'));
        verify(() => track.stop()).called(1);
        verify(() => track.dispose()).called(1);
        expect(vc.state.cameraEnabled, isFalse);
      },
    );

    test('配信中のローカル映像が videoStreams の先頭に入り、視聴・トラック参照できる', () async {
      final track = cameraTrack();
      final matrixRoom = _MockMatrixRoom();
      final user = _MockUser();
      when(() => matrixRoom.id)
          .thenReturn(const RoomId('!camera-test:example.org'));
      when(() => matrixRoom.unsafeGetUserFromMemoryOrFallback(any()))
          .thenReturn(user);
      when(() => user.calcDisplayname()).thenReturn('自分');
      when(() => user.avatarUrl).thenReturn(null);
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);

      const localStreamId = '@me:example.org|DEV0|camera';
      expect(vc.state.videoStreams, isNotEmpty);
      final local = vc.state.videoStreams.first;
      expect(local.streamId, localStreamId);
      expect(local.isLocal, isTrue);
      expect(local.cameraFacing, VoiceCameraFacing.back);
      expect(local.trackId, 'TR_CAM');
      expect(local.displayName, '自分');
      expect(vc.state.watchedStreamIds, contains(localStreamId));
      expect(vc.videoTrackFor(localStreamId), same(track));
    });

    test('最小化中のローカルカメラを停止すると watched と minimized の両方から消える', () async {
      final track = cameraTrack();
      final matrixRoom = _MockMatrixRoom();
      final user = _MockUser();
      when(() => matrixRoom.id)
          .thenReturn(const RoomId('!camera-test:example.org'));
      when(() => matrixRoom.unsafeGetUserFromMemoryOrFallback(any()))
          .thenReturn(user);
      when(() => user.calcDisplayname()).thenReturn('自分');
      when(() => user.avatarUrl).thenReturn(null);
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);
      const localStreamId = '@me:example.org|DEV0|camera';
      vc.minimizeStream(localStreamId);
      expect(vc.state.watchedStreamIds, contains(localStreamId));
      expect(vc.state.minimizedStreamIds, {localStreamId});

      await vc.setCameraEnabled(false);

      expect(vc.state.watchedStreamIds, isNot(contains(localStreamId)));
      expect(vc.state.minimizedStreamIds, isEmpty);
    });

    test('publish 失敗は publishFailed になり、トラックを解放して配信状態を戻さない', () async {
      final track = cameraTrack();
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenThrow(StateError('publish failed'));

      await expectLater(
        vc.setCameraEnabled(true),
        throwsA(
          isA<VoiceCameraException>().having(
            (e) => e.code,
            'code',
            VoiceCameraErrorCode.publishFailed,
          ),
        ),
      );

      verify(() => track.stop()).called(1);
      verify(() => track.dispose()).called(1);
      expect(vc.state.cameraEnabled, isFalse);
      expect(vc.state.cameraBusy, isFalse);
    });

    test('生成待ちの間に停止されたら publish せず、生成したトラックを破棄する', () async {
      final track = cameraTrack();
      final gate = Completer<void>();
      final factoryCalled = Completer<void>();
      final vc = createController(
        factory: (options) async {
          if (!factoryCalled.isCompleted) factoryCalled.complete();
          await gate.future;
          return track;
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      final start = vc.setCameraEnabled(true);
      await factoryCalled.future;
      final stop = vc.setCameraEnabled(false);
      gate.complete();
      await start;
      await stop;

      verifyNever(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      );
      verify(() => track.stop()).called(1);
      verify(() => track.dispose()).called(1);
      expect(vc.state.cameraEnabled, isFalse);
    });

    test('両方のカメラが無効なら開始せず disabled を返す', () async {
      var factoryCalls = 0;
      final vc = VoiceController(
        client,
        broadcastSettings: const BroadcastSettings(
          backCameraEnabled: false,
          frontCameraEnabled: false,
        ),
        cameraTrackFactory: (options) async {
          factoryCalls++;
          return cameraTrack();
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);

      await expectLater(
        vc.setCameraEnabled(true),
        throwsA(
          isA<VoiceCameraException>().having(
            (e) => e.code,
            'code',
            VoiceCameraErrorCode.disabled,
          ),
        ),
      );
      expect(factoryCalls, 0);
      expect(vc.state.cameraEnabled, isFalse);
    });

    test('再接続中は開始しない', () async {
      var factoryCalls = 0;
      final vc = VoiceController(
        client,
        cameraTrackFactory: (options) async {
          factoryCalls++;
          return cameraTrack();
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(
        room,
        status: VoiceConnectionStatus.reconnecting,
      );

      await vc.setCameraEnabled(true);

      expect(factoryCalls, 0);
      verifyNever(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      );
    });
  });

  group('再接続・設定変更・切替', () {
    test('reconnecting でも停止要求は実行され、端末のカメラを解放する', () async {
      final track = cameraTrack();
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);
      vc.debugSetConnectionStatusForCameraTest(
        VoiceConnectionStatus.reconnecting,
      );

      await vc.setCameraEnabled(false);

      verify(() => participant.removePublishedTrack('TR_CAM')).called(1);
      verify(() => track.stop()).called(1);
      verify(() => track.dispose()).called(1);
      expect(vc.state.cameraEnabled, isFalse);
    });

    test(
      'updateBroadcastSettings で使用中の向きを無効化すると停止する（Matrix ルーム未接続でも安全）',
      () async {
        final track = cameraTrack();
        final vc = createController(
          factory: (options) => defaultFactory(options, track: track),
        );
        addTearDown(vc.dispose);
        vc.debugAttachLkRoomForCameraTest(room);
        when(
          () => participant.publishVideoTrack(
            any(),
            publishOptions: any(named: 'publishOptions'),
          ),
        ).thenAnswer((_) async => publication);

        await vc.setCameraEnabled(true);

        await vc.updateBroadcastSettings(
          const BroadcastSettings(
            backCameraEnabled: false,
            frontCameraEnabled: true,
            defaultCameraFacing: VoiceCameraFacing.front,
          ),
        );
        // カメラ停止は音声を待たせないため、テストでは完了を待つ。
        await vc.waitForCameraOperations();

        verify(() => participant.removePublishedTrack('TR_CAM')).called(1);
        verify(() => track.stop()).called(1);
        verify(() => track.dispose()).called(1);
        expect(vc.state.cameraEnabled, isFalse);
        expect(vc.broadcastSettings.backCameraEnabled, isFalse);
      },
    );

    test('updateBroadcastSettings はカメラ停止の完了を待たずに戻る', () async {
      final track = cameraTrack();
      final gate = Completer<void>();
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);
      when(() => participant.removePublishedTrack(any()))
          .thenAnswer((invocation) async {
            // 停止処理を止めて、updateBroadcastSettings が完了を待たないことを確認する。
            if (invocation.positionalArguments.first == 'TR_CAM') {
              await gate.future;
            }
          });

      await vc.setCameraEnabled(true);

      await vc.updateBroadcastSettings(
        const BroadcastSettings(
          backCameraEnabled: false,
          frontCameraEnabled: true,
          defaultCameraFacing: VoiceCameraFacing.front,
        ),
      );

      // カメラ停止はまだ完了していないが、配信設定は反映済み。
      expect(vc.broadcastSettings.backCameraEnabled, isFalse);
      verifyNever(() => track.stop());

      gate.complete();
      await vc.waitForCameraOperations();

      verify(() => participant.removePublishedTrack('TR_CAM')).called(1);
      verify(() => track.stop()).called(1);
      verify(() => track.dispose()).called(1);
      expect(vc.state.cameraEnabled, isFalse);
    });

    test('片方のカメラが無効なら switchCamera は切替を行わない', () async {
      final track = cameraTrack();
      stubSwitchableTrack(track);
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);
      await vc.updateBroadcastSettings(
        const BroadcastSettings(
          backCameraEnabled: true,
          frontCameraEnabled: false,
        ),
      );

      await vc.switchCamera();

      // 切替先（front）が無効なので、カメラの再起動そのものを行わない。
      verifyNever(() => track.restartTrack(any()));
      expect(vc.state.cameraFacing, VoiceCameraFacing.back);
    });

    test('switchCamera 成功で front へ再起動し、cameraFacing と busy を更新する', () async {
      final track = cameraTrack();
      stubSwitchableTrack(track);
      when(() => track.restartTrack(any())).thenAnswer((_) async {});
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);
      await vc.switchCamera();

      final options =
          verify(() => track.restartTrack(captureAny())).captured.single
              as lk.CameraCaptureOptions;
      expect(options.cameraPosition, lk.CameraPosition.front);
      expect(vc.state.cameraFacing, VoiceCameraFacing.front);
      expect(vc.state.cameraBusy, isFalse);
      expect(vc.state.cameraEnabled, isTrue);
    });

    test('切替失敗でロールバックできたら back のまま配信を継続する', () async {
      final track = cameraTrack();
      stubSwitchableTrack(track);
      when(() => track.restartTrack(any())).thenAnswer((invocation) async {
        final options =
            invocation.positionalArguments.first as lk.CameraCaptureOptions;
        if (options.cameraPosition == lk.CameraPosition.front) {
          throw StateError('front failed');
        }
      });
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);

      await expectLater(
        vc.switchCamera(),
        throwsA(
          isA<VoiceCameraException>().having(
            (e) => e.code,
            'code',
            VoiceCameraErrorCode.switchFailed,
          ),
        ),
      );

      expect(vc.state.cameraFacing, VoiceCameraFacing.back);
      expect(vc.state.cameraEnabled, isTrue);
      expect(vc.state.cameraBusy, isFalse);
      verifyNever(() => participant.removePublishedTrack(any()));
      verifyNever(() => track.stop());
      verifyNever(() => track.dispose());
    });

    test('切替失敗でロールバックも失敗したら配信を止める', () async {
      final track = cameraTrack();
      stubSwitchableTrack(track);
      when(() => track.restartTrack(any()))
          .thenThrow(StateError('always failed'));
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);

      await expectLater(
        vc.switchCamera(),
        throwsA(
          isA<VoiceCameraException>().having(
            (e) => e.code,
            'code',
            VoiceCameraErrorCode.switchFailed,
          ),
        ),
      );

      verify(() => participant.removePublishedTrack('TR_CAM')).called(1);
      verify(() => track.stop()).called(1);
      verify(() => track.dispose()).called(1);
      expect(vc.state.cameraEnabled, isFalse);
      expect(vc.state.cameraBusy, isFalse);
    });

    test('切替中に切替先のカメラを無効化すると、そのカメラで配信を続けない', () async {
      final track = cameraTrack();
      stubSwitchableTrack(track);
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      var settingsChanged = false;
      when(() => track.restartTrack(any())).thenAnswer((invocation) async {
        final options =
            invocation.positionalArguments.first as lk.CameraCaptureOptions;
        if (options.cameraPosition == lk.CameraPosition.front) {
          // setCameraPosition の await 中にフロントカメラが無効化されるケース。
          await vc.updateBroadcastSettings(
            const BroadcastSettings(frontCameraEnabled: false),
          );
          settingsChanged = true;
        }
      });

      await vc.setCameraEnabled(true);
      await vc.switchCamera();

      expect(settingsChanged, isTrue);
      // 無効化されたフロントへ切り替えず、配信を停止する。
      expect(vc.state.cameraEnabled, isFalse);
      verify(() => participant.removePublishedTrack('TR_CAM')).called(1);
      verify(() => track.stop()).called(1);
      verify(() => track.dispose()).called(1);
    });

    test('切替中に退出したら、切替後のカメラストリームも解放する', () async {
      final track = cameraTrack();
      stubSwitchableTrack(track);
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      final started = Completer<void>();
      final gate = Completer<void>();
      when(() => track.restartTrack(any())).thenAnswer((invocation) async {
        final options =
            invocation.positionalArguments.first as lk.CameraCaptureOptions;
        if (options.cameraPosition == lk.CameraPosition.front) {
          if (!started.isCompleted) started.complete();
          // getUserMedia の完了待ちの間に退出する。
          await gate.future;
        }
      });

      await vc.setCameraEnabled(true);
      final switching = vc.switchCamera();
      await started.future;

      await vc.leave();
      gate.complete();
      await switching;

      expect(vc.state.cameraEnabled, isFalse);
      // teardown と、await 後の古い操作の後片付けでそれぞれ解放する。
      verify(() => track.stop()).called(2);
      verify(() => track.dispose()).called(2);
    });

    test('dispose で配信中のカメラトラックを stop/dispose する', () async {
      final track = cameraTrack();
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
      );
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);
      await vc.dispose();

      verify(() => track.stop()).called(1);
      verify(() => track.dispose()).called(1);
    });
  });

  group('VoiceController カメラ回線別画質と配信中エンコーディング反映', () {
    test('モバイル回線で開始するとモバイル回線用の画質でキャプチャ・publish する', () async {
      final track = cameraTrack();
      final monitor = _FakeCameraNetworkMonitor(
        initial: CameraNetworkType.mobile,
      );
      addTearDown(monitor.close);
      lk.CameraCaptureOptions? capturedOptions;
      final vc = createController(
        broadcastSettings: const BroadcastSettings().withCameraQuality(
          CameraNetworkType.mobile,
          const CameraQualityProfile(
            resolution: CameraResolution.p480,
            bitrateKbps: 900,
          ),
        ),
        factory: (options) async {
          capturedOptions = options;
          return track;
        },
        networkMonitor: monitor,
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);

      expect(
        capturedOptions!.params.dimensions,
        const lk.VideoDimensions(854, 480),
      );
      expect(capturedOptions!.params.encoding?.maxFramerate, kCameraFps);
      final captured = verify(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: captureAny(named: 'publishOptions'),
        ),
      ).captured;
      final pubOpts = captured.single as lk.VideoPublishOptions;
      expect(pubOpts.simulcast, isFalse);
      expect(pubOpts.videoEncoding?.maxBitrate, 900000);
      expect(pubOpts.videoEncoding?.maxFramerate, kCameraFps);
      expect(monitor.hasListener, isTrue);

      await vc.setCameraEnabled(false);
      expect(monitor.hasListener, isFalse);
    });

    test('配信中に Wi-Fi ↔ モバイル回線へ切り替わるとビットレートを即時反映する', () async {
      final track = cameraTrack();
      final sender = _MockRtpSender();
      final encoding = rtc.RTCRtpEncoding(
        maxBitrate: 3000000,
        maxFramerate: 30,
      );
      final params = rtc.RTCRtpParameters(encodings: [encoding]);
      when(() => track.sender).thenReturn(sender);
      when(() => sender.parameters).thenReturn(params);
      when(() => sender.setParameters(any())).thenAnswer((_) async => true);

      final monitor = _FakeCameraNetworkMonitor(
        initial: CameraNetworkType.wifi,
      );
      addTearDown(monitor.close);
      final vc = createController(
        broadcastSettings: const BroadcastSettings().withCameraQuality(
          CameraNetworkType.mobile,
          const CameraQualityProfile(
            resolution: CameraResolution.p720,
            bitrateKbps: 1100,
          ),
        ),
        factory: (options) => defaultFactory(options, track: track),
        networkMonitor: monitor,
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);
      monitor.emit(CameraNetworkType.mobile);
      await Future<void>.delayed(Duration.zero);

      expect(encoding.maxBitrate, 1100000);
      verify(() => sender.setParameters(params)).called(1);

      // Wi-Fi に戻すと Wi-Fi 設定へ復帰する。
      monitor.emit(CameraNetworkType.wifi);
      await Future<void>.delayed(Duration.zero);

      expect(encoding.maxBitrate, kDefaultCameraWifiBitrateKbps * 1000);
      verify(() => sender.setParameters(params)).called(1);
    });

    test('配信中の設定変更は使用中回線の変更のみ setParameters を呼び、失敗時はロールバックする', () async {
      final track = cameraTrack();
      final sender = _MockRtpSender();
      final encoding = rtc.RTCRtpEncoding(
        maxBitrate: 3000000,
        maxFramerate: 30,
      );
      final params = rtc.RTCRtpParameters(encodings: [encoding]);
      when(() => track.sender).thenReturn(sender);
      when(() => sender.parameters).thenReturn(params);
      when(() => sender.setParameters(any())).thenAnswer((_) async => true);

      final monitor = _FakeCameraNetworkMonitor(
        initial: CameraNetworkType.wifi,
      );
      addTearDown(monitor.close);
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
        networkMonitor: monitor,
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);

      // 未使用のモバイル回線設定を変えても Wi-Fi 配信中の sender は変わらない。
      await vc.updateBroadcastSettings(
        const BroadcastSettings().withCameraQuality(
          CameraNetworkType.mobile,
          const CameraQualityProfile(bitrateKbps: 800),
        ),
      );
      verifyNever(() => sender.setParameters(any()));

      // 使用中の Wi-Fi 設定を変えると即時反映される。
      await vc.updateBroadcastSettings(
        const BroadcastSettings().withCameraQuality(
          CameraNetworkType.wifi,
          const CameraQualityProfile(bitrateKbps: 4500),
        ),
      );
      expect(encoding.maxBitrate, 4500000);
      verify(() => sender.setParameters(params)).called(1);

      // setParameters が false を返したら直前の値へロールバックする。
      when(() => sender.setParameters(any())).thenAnswer((_) async => false);
      await vc.updateBroadcastSettings(
        const BroadcastSettings().withCameraQuality(
          CameraNetworkType.wifi,
          const CameraQualityProfile(bitrateKbps: 8000),
        ),
      );
      expect(encoding.maxBitrate, 4500000);

      // setParameters が例外を投げた場合も直前の値へロールバックする。
      when(() => sender.setParameters(any()))
          .thenThrow(StateError('setParameters failed'));
      await vc.updateBroadcastSettings(
        const BroadcastSettings().withCameraQuality(
          CameraNetworkType.wifi,
          const CameraQualityProfile(bitrateKbps: 7000),
        ),
      );
      expect(encoding.maxBitrate, 4500000);
    });

    test('currentNetwork 例外時は Wi-Fi にフォールバックし、leave で回線監視を解除する', () async {
      final track = cameraTrack();
      final monitor = _FakeCameraNetworkMonitor(throwOnCurrent: true);
      addTearDown(monitor.close);
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
        networkMonitor: monitor,
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);
      final captured = verify(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: captureAny(named: 'publishOptions'),
        ),
      ).captured;
      final pubOpts = captured.single as lk.VideoPublishOptions;
      expect(
        pubOpts.videoEncoding?.maxBitrate,
        kDefaultCameraWifiBitrateKbps * 1000,
      );
      expect(monitor.hasListener, isTrue);

      // エラーイベントが来てもクラッシュせず監視を継続し、leave で確実に解除する。
      monitor.emitError(StateError('stream error'));
      await Future<void>.delayed(Duration.zero);
      expect(monitor.hasListener, isTrue);

      await vc.leave();
      expect(monitor.hasListener, isFalse);
    });

    test('回線切替と設定変更が重なっても setParameters が直列化され最新値が残る', () async {
      final track = cameraTrack();
      final sender = _MockRtpSender();
      final encoding = rtc.RTCRtpEncoding(
        maxBitrate: 3000000,
        maxFramerate: 30,
      );
      final params = rtc.RTCRtpParameters(encodings: [encoding]);
      when(() => track.sender).thenReturn(sender);
      when(() => sender.parameters).thenReturn(params);

      final firstGate = Completer<bool>();
      var callCount = 0;
      when(() => sender.setParameters(any())).thenAnswer((_) {
        callCount++;
        if (callCount == 1) return firstGate.future;
        return Future.value(true);
      });

      final monitor = _FakeCameraNetworkMonitor(
        initial: CameraNetworkType.wifi,
      );
      addTearDown(monitor.close);
      final vc = createController(
        factory: (options) => defaultFactory(options, track: track),
        networkMonitor: monitor,
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);

      // 1 回目（モバイル切替）の setParameters 完了前に、さらに設定を変更する。
      monitor.emit(CameraNetworkType.mobile);
      await Future<void>.delayed(Duration.zero);
      expect(callCount, 1);

      final updating = vc.updateBroadcastSettings(
        const BroadcastSettings().withCameraQuality(
          CameraNetworkType.mobile,
          const CameraQualityProfile(bitrateKbps: 900),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      // 1 回目が完了するまでは 2 回目が並列実行されない。
      expect(callCount, 1);

      firstGate.complete(true);
      await updating;
      await Future<void>.delayed(Duration.zero);

      expect(callCount, 2);
      expect(encoding.maxBitrate, 900000);
    });

    test('開始直後の回線再確認は、待機中に届いた新しい回線イベントを上書きしない', () async {
      final track = cameraTrack();
      final sender = _MockRtpSender();
      final encoding = rtc.RTCRtpEncoding(
        maxBitrate: 3000000,
        maxFramerate: 30,
      );
      final params = rtc.RTCRtpParameters(encodings: [encoding]);
      when(() => track.sender).thenReturn(sender);
      when(() => sender.parameters).thenReturn(params);
      when(() => sender.setParameters(any())).thenAnswer((_) async => true);

      final reconcileGate = Completer<CameraNetworkType>();
      var currentCalls = 0;
      final monitor = _FakeCameraNetworkMonitor(
        initial: CameraNetworkType.wifi,
      );
      monitor.onCurrentNetwork = () {
        currentCalls++;
        // 1 回目（キャプチャ前）・2 回目（publish 前）は Wi-Fi、
        // 3 回目（開始直後の再確認）だけ待機させて競合を作る。
        if (currentCalls <= 2) return Future.value(CameraNetworkType.wifi);
        return reconcileGate.future;
      };
      addTearDown(monitor.close);

      final vc = createController(
        broadcastSettings: const BroadcastSettings().withCameraQuality(
          CameraNetworkType.mobile,
          const CameraQualityProfile(bitrateKbps: 1100),
        ),
        factory: (options) => defaultFactory(options, track: track),
        networkMonitor: monitor,
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);
      expect(currentCalls, 3);

      // 再確認の待機中にモバイル回線へ切り替わる。
      monitor.emit(CameraNetworkType.mobile);
      await Future<void>.delayed(Duration.zero);
      expect(encoding.maxBitrate, 1100000);

      // 古い Wi-Fi 結果が遅れて返っても、新しいモバイル設定を上書きしない。
      reconcileGate.complete(CameraNetworkType.wifi);
      await Future<void>.delayed(Duration.zero);
      expect(encoding.maxBitrate, 1100000);
      verify(() => sender.setParameters(params)).called(1);
    });

    test('encodings が空のときに起きた回線切替・設定変更も、確立後のリトライで反映される', () async {
      final track = cameraTrack();
      final sender = _MockRtpSender();
      final emptyParams = rtc.RTCRtpParameters(encodings: []);
      final encoding = rtc.RTCRtpEncoding(
        maxBitrate: 3000000,
        maxFramerate: 30,
      );
      final readyParams = rtc.RTCRtpParameters(encodings: [encoding]);
      var ready = false;
      when(() => track.sender).thenReturn(sender);
      when(() => sender.parameters)
          .thenAnswer((_) => ready ? readyParams : emptyParams);
      when(() => sender.setParameters(any())).thenAnswer((_) async => true);

      final monitor = _FakeCameraNetworkMonitor(
        initial: CameraNetworkType.wifi,
      );
      addTearDown(monitor.close);
      final vc = createController(
        broadcastSettings: const BroadcastSettings().withCameraQuality(
          CameraNetworkType.mobile,
          const CameraQualityProfile(bitrateKbps: 900),
        ),
        factory: (options) => defaultFactory(options, track: track),
        networkMonitor: monitor,
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async => publication);

      await vc.setCameraEnabled(true);

      // encodings 未確立の状態でモバイル回線へ切り替わる。
      monitor.emit(CameraNetworkType.mobile);
      await Future<void>.delayed(Duration.zero);
      verifyNever(() => sender.setParameters(any()));

      // その後ネゴシエーションが完了して encodings が確立すると自動再適用される。
      ready = true;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(encoding.maxBitrate, 900000);
      verify(() => sender.setParameters(readyParams)).called(1);
    });
  });

  group('isCameraPermissionDenied', () {
    test('PlatformException の message に NotAllowedError があれば拒否', () {
      expect(
        VoiceController.isCameraPermissionDenied(
          PlatformException(
            code: 'CameraAccessDenied',
            message: 'Unable to getUserMedia: DOMException, NotAllowedError',
          ),
        ),
        isTrue,
      );
    });

    test('flutter_webrtc が throw する String 例外も拒否として扱う', () {
      expect(
        VoiceController.isCameraPermissionDenied(
          'Unable to getUserMedia: DOMException, NotAllowedError',
        ),
        isTrue,
      );
    });

    test('権限拒否以外の例外は false', () {
      expect(
        VoiceController.isCameraPermissionDenied(
          PlatformException(code: 'CameraAccess', message: 'NotFoundError'),
        ),
        isFalse,
      );
      expect(
        VoiceController.isCameraPermissionDenied(StateError('camera busy')),
        isFalse,
      );
    });
  });

  group('shouldStopCameraOnLifecycle', () {
    test('Android / iOS の paused でカメラ配信中なら停止する', () {
      expect(
        shouldStopCameraOnLifecycle(
          AppLifecycleState.paused,
          isMobile: true,
          cameraActive: true,
        ),
        isTrue,
      );
    });

    test('inactive / resumed / detached では停止しない', () {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
        AppLifecycleState.detached,
        AppLifecycleState.hidden,
      ]) {
        expect(
          shouldStopCameraOnLifecycle(
            state,
            isMobile: true,
            cameraActive: true,
          ),
          isFalse,
          reason: state.name,
        );
      }
    });

    test('カメラ停止中は何もしない', () {
      expect(
        shouldStopCameraOnLifecycle(
          AppLifecycleState.paused,
          isMobile: true,
          cameraActive: false,
        ),
        isFalse,
      );
    });

    test('モバイル以外では停止しない', () {
      expect(
        shouldStopCameraOnLifecycle(
          AppLifecycleState.paused,
          isMobile: false,
          cameraActive: true,
        ),
        isFalse,
      );
    });
  });
}
