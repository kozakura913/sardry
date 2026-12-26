// VoiceController のローカル画面共有制御（開始・停止・直列化・連打防止・
// システム音声の同時配信・解放・OS 側終了の検知・設定反映）のテスト。

import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/logging.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/controller/voice_screen_share_controller.dart';
import 'package:sardry/features/voice/screen_share_options.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_error_format.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockLkRoom extends Mock implements lk.Room {}

class _MockLocalParticipant extends Mock implements lk.LocalParticipant {}

class _MockScreenShareVideoTrack extends Mock implements lk.LocalVideoTrack {}

class _MockScreenShareAudioTrack extends Mock implements lk.LocalAudioTrack {}

class _MockVideoPublication extends Mock
    implements lk.LocalTrackPublication<lk.LocalVideoTrack> {}

class _MockAudioPublication extends Mock
    implements lk.LocalTrackPublication<lk.LocalAudioTrack> {}

class _MockMatrixRoom extends Mock implements Room {}

class _MockUser extends Mock implements User {}

class _MockRtpSender extends Mock implements rtc.RTCRtpSender {}

/// `MediaStreamTrack.onEnded` と `stop()` 呼び出し回数を持つフェイク。
class _FakeMediaStreamTrack extends Fake implements rtc.MediaStreamTrack {
  @override
  void Function()? onEnded;

  int stopCount = 0;

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

/// 共有ストリーム判定（id 比較）に使うフェイク。
class _FakeMediaStream extends Fake implements rtc.MediaStream {
  _FakeMediaStream(this._id);

  final String _id;

  @override
  String get id => _id;
}

/// WHIP（OBS 入力）の共有ソースのフェイク。
class _FakeWhipSource implements WhipScreenShareSource {
  _FakeWhipSource({
    this.codec = WhipVideoCodec.h264,
    this.hasAudio = true,
    this.relayStats,
  });

  @override
  String get sourceId => 'whip-relay:42';

  @override
  final WhipVideoCodec codec;

  @override
  final bool hasAudio;

  WhipRelayStats? relayStats;

  @override
  Future<WhipRelayStats?> stats() async => relayStats;
}

void main() {
  late Client client;
  late _MockLkRoom room;
  late _MockLocalParticipant participant;
  late _MockMatrixRoom matrixRoom;

  setUpAll(() {
    sqfliteFfiInit();
    registerFallbackValue(_MockScreenShareVideoTrack());
    registerFallbackValue(_MockScreenShareAudioTrack());
    registerFallbackValue(_MockVideoPublication());
    registerFallbackValue(_MockAudioPublication());
    registerFallbackValue(const lk.VideoPublishOptions());
    registerFallbackValue(const lk.AudioPublishOptions());
    registerFallbackValue(rtc.RTCRtpParameters());
    registerFallbackValue(_FakeMediaStreamTrack());
    registerFallbackValue(const UserId('@me:example.org'));
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    client = Client(
      'screen-share-test',
      database: await MatrixSdkDatabase.init(
        'screen_share_test_${DateTime.now().microsecondsSinceEpoch}',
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

    room = _MockLkRoom();
    participant = _MockLocalParticipant();
    matrixRoom = _MockMatrixRoom();
    final user = _MockUser();

    when(() => room.localParticipant).thenReturn(participant);
    when(() => room.remoteParticipants)
        .thenReturn(UnmodifiableMapView<String, lk.RemoteParticipant>({}));
    when(() => room.disconnect()).thenAnswer((_) async {});
    when(() => room.dispose()).thenAnswer((_) async => true);

    when(() => participant.isSpeaking).thenReturn(false);
    when(() => participant.connectionQuality)
        .thenReturn(lk.ConnectionQuality.unknown);
    when(() => participant.videoTrackPublications).thenReturn(const []);
    when(() => participant.audioTrackPublications).thenReturn(const []);
    when(() => participant.removePublishedTrack(any()))
        .thenAnswer((_) async {});

    when(() => matrixRoom.id)
        .thenReturn(const RoomId('!screen-share-test:example.org'));
    when(() => matrixRoom.unsafeGetUserFromMemoryOrFallback(any()))
        .thenReturn(user);
    when(() => user.calcDisplayname()).thenReturn('自分');
    when(() => user.avatarUrl).thenReturn(null);
  });

  tearDown(() async {
    await client.dispose(closeDatabase: true);
  });

  _MockScreenShareVideoTrack screenShareVideoTrack({
    _FakeMediaStreamTrack? mediaTrack,
    rtc.MediaStream? mediaStream,
    rtc.RTCRtpSender? sender,
  }) {
    final track = _MockScreenShareVideoTrack();
    when(() => track.stop()).thenAnswer((_) async => true);
    when(() => track.dispose()).thenAnswer((_) async => true);
    when(() => track.mediaStreamTrack)
        .thenReturn(mediaTrack ?? _FakeMediaStreamTrack());
    when(() => track.mediaStream)
        .thenReturn(mediaStream ?? _FakeMediaStream('stream-video'));
    when(() => track.sender).thenReturn(sender);
    return track;
  }

  _MockScreenShareAudioTrack screenShareAudioTrack({
    _FakeMediaStreamTrack? mediaTrack,
    rtc.MediaStream? mediaStream,
  }) {
    final track = _MockScreenShareAudioTrack();
    when(() => track.start()).thenAnswer((_) async => true);
    when(() => track.stop()).thenAnswer((_) async => true);
    when(() => track.dispose()).thenAnswer((_) async => true);
    when(() => track.mediaStreamTrack)
        .thenReturn(mediaTrack ?? _FakeMediaStreamTrack());
    when(() => track.mediaStream)
        .thenReturn(mediaStream ?? _FakeMediaStream('stream-video'));
    return track;
  }

  _MockVideoPublication videoPublication(
    String sid, {
    lk.LocalVideoTrack? track,
  }) {
    final publication = _MockVideoPublication();
    when(() => publication.sid).thenReturn(sid);
    if (track != null) when(() => publication.track).thenReturn(track);
    return publication;
  }

  _MockAudioPublication audioPublication(
    String sid, {
    lk.LocalAudioTrack? track,
  }) {
    final publication = _MockAudioPublication();
    when(() => publication.sid).thenReturn(sid);
    if (track != null) when(() => publication.track).thenReturn(track);
    return publication;
  }

  void stubPublishVideo(_MockVideoPublication publication) {
    when(
      () => participant.publishVideoTrack(
        any(),
        publishOptions: any(named: 'publishOptions'),
      ),
    ).thenAnswer((_) async => publication);
  }

  void stubPublishAudio(_MockAudioPublication publication) {
    when(
      () => participant.publishAudioTrack(
        any(),
        publishOptions: any(named: 'publishOptions'),
      ),
    ).thenAnswer((_) async => publication);
  }

  VoiceController createController({
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    required ScreenShareTracksFactory tracksFactory,
    DesktopSourcesFetcher? sourcesFetcher,
  }) => VoiceController(
    client,
    broadcastSettings: broadcastSettings,
    screenShareTracksFactory: tracksFactory,
    desktopSourcesFetcher: sourcesFetcher,
  );

  final localStreamId = '@me:example.org|DEV0|screenShare';

  group('画面共有の開始・停止', () {
    test('開始で映像を simulcast なしで公開し、状態とローカル配信一覧を更新する', () async {
      final mediaTrack = _FakeMediaStreamTrack();
      final video = screenShareVideoTrack(mediaTrack: mediaTrack);
      final publication = videoPublication('TR_SHARE', track: video);
      MvScreenShareCaptureOptions? capturedOptions;

      final vc = createController(
        tracksFactory: (options) async {
          capturedOptions = options;
          return [video];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1', sourceName: 'モニター 1');

      // 既定の 1080p / 30fps / カーソルありでキャプチャする。
      expect(capturedOptions, isNotNull);
      expect(capturedOptions!.sourceId, 'screen:1');
      expect(capturedOptions!.maxFrameRate, kDefaultScreenShareFps.toDouble());
      expect(capturedOptions!.maxWidth, 1920);
      expect(capturedOptions!.maxHeight, 1080);
      expect(capturedOptions!.showCursor, isTrue);
      expect(capturedOptions!.captureScreenAudio, isFalse);

      final published = verify(
        () => participant.publishVideoTrack(
          captureAny(),
          publishOptions: captureAny(named: 'publishOptions'),
        ),
      ).captured;
      expect(published[0], same(video));
      final publishOptions = published[1] as lk.VideoPublishOptions;
      expect(publishOptions.simulcast, isFalse);
      expect(
        publishOptions.screenShareEncoding?.maxBitrate,
        kDefaultScreenShareBitrateKbps * 1000,
      );
      expect(
        publishOptions.screenShareEncoding?.maxFramerate,
        kDefaultScreenShareFps,
      );

      expect(vc.state.screenShareEnabled, isTrue);
      expect(vc.state.screenShareBusy, isFalse);
      expect(vc.state.screenShareSourceName, 'モニター 1');

      expect(vc.state.videoStreams, isNotEmpty);
      final local = vc.state.videoStreams.first;
      expect(local.streamId, localStreamId);
      expect(local.isLocal, isTrue);
      expect(local.source, VoiceVideoSource.screenShare);
      expect(local.hasAudio, isFalse);
      expect(local.trackId, 'TR_SHARE');
      expect(vc.state.watchedStreamIds, contains(localStreamId));
      expect(vc.videoTrackFor(localStreamId), same(video));
    });

    test('停止で unpublish と stop/dispose を行い、状態と視聴 ID をクリアする', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1', sourceName: 'モニター 1');
      expect(vc.state.screenShareEnabled, isTrue);

      await vc.stopScreenShare();

      verify(() => participant.removePublishedTrack('TR_SHARE')).called(1);
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
      expect(vc.state.screenShareBusy, isFalse);
      expect(vc.state.screenShareSourceName, isNull);
      expect(vc.state.videoStreams, isEmpty);
      expect(vc.state.watchedStreamIds, isNot(contains(localStreamId)));
    });

    test(
      'full reconnect で publication の sid が変わっても現在の sid で unpublish する',
      () async {
        final video = screenShareVideoTrack();
        final oldPublication = videoPublication('TR_OLD', track: video);
        final vc = createController(tracksFactory: (_) async => [video]);
        addTearDown(vc.dispose);
        vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
        stubPublishVideo(oldPublication);
        when(() => participant.videoTrackPublications)
            .thenReturn([oldPublication]);

        await vc.startScreenShare(sourceId: 'screen:1');

        // full reconnect 後は同じトラックが新しい sid で publish し直される。
        final newPublication = videoPublication('TR_NEW', track: video);
        when(() => participant.videoTrackPublications)
            .thenReturn([newPublication]);

        await vc.stopScreenShare();

        verify(() => participant.removePublishedTrack('TR_NEW')).called(1);
        verifyNever(() => participant.removePublishedTrack('TR_OLD'));
        verify(() => video.stop()).called(1);
        verify(() => video.dispose()).called(1);
        expect(vc.state.screenShareEnabled, isFalse);
      },
    );
  });

  group('画面共有の接続状態ガード', () {
    test('LiveKit ルームへ接続していなければ開始しない', () async {
      var factoryCalls = 0;
      final vc = createController(
        tracksFactory: (_) async {
          factoryCalls++;
          return [screenShareVideoTrack()];
        },
      );
      addTearDown(vc.dispose);

      await vc.startScreenShare(sourceId: 'screen:1');

      expect(factoryCalls, 0);
      expect(vc.state.screenShareEnabled, isFalse);
      expect(vc.state.screenShareBusy, isFalse);
    });

    test('再接続中は開始しない（factory を呼ばない）', () async {
      var factoryCalls = 0;
      final vc = createController(
        tracksFactory: (_) async {
          factoryCalls++;
          return [screenShareVideoTrack()];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(
        room,
        status: VoiceConnectionStatus.reconnecting,
      );

      await vc.startScreenShare(sourceId: 'screen:1');

      expect(factoryCalls, 0);
      verifyNever(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      );
      expect(vc.state.screenShareEnabled, isFalse);
    });

    test('再接続中でも停止は実行され、キャプチャを解放する', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1');
      vc.debugSetConnectionStatusForCameraTest(
        VoiceConnectionStatus.reconnecting,
      );

      await vc.stopScreenShare();

      verify(() => participant.removePublishedTrack('TR_SHARE')).called(1);
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
    });
  });

  group('画面共有の連打防止と直列化', () {
    test('共有中の再開始は無視する', () async {
      var factoryCalls = 0;
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final vc = createController(
        tracksFactory: (_) async {
          factoryCalls++;
          return [video];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1', sourceName: 'モニター 1');
      await vc.startScreenShare(sourceId: 'screen:2', sourceName: 'モニター 2');

      expect(factoryCalls, 1);
      verify(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).called(1);
      expect(vc.state.screenShareSourceName, 'モニター 1');
    });

    test('開始処理中（busy）の開始は無視する', () async {
      var factoryCalls = 0;
      final video = screenShareVideoTrack();
      final gate = Completer<void>();
      final factoryCalled = Completer<void>();
      final vc = createController(
        tracksFactory: (_) async {
          factoryCalls++;
          if (!factoryCalled.isCompleted) factoryCalled.complete();
          await gate.future;
          return [video];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPublication('TR_SHARE', track: video));

      final start = vc.startScreenShare(sourceId: 'screen:1');
      await factoryCalled.future;
      expect(vc.state.screenShareBusy, isTrue);

      // 2 回目は busy なので factory を呼ばずに戻る。
      await vc.startScreenShare(sourceId: 'screen:2');
      expect(factoryCalls, 1);

      gate.complete();
      await start;
      expect(factoryCalls, 1);
      expect(vc.state.screenShareEnabled, isTrue);
    });

    test('トラック生成待ちに停止されたら publish せず、生成したトラックを破棄する', () async {
      final video = screenShareVideoTrack();
      final gate = Completer<void>();
      final factoryCalled = Completer<void>();
      final vc = createController(
        tracksFactory: (_) async {
          if (!factoryCalled.isCompleted) factoryCalled.complete();
          await gate.future;
          return [video];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPublication('TR_SHARE', track: video));

      final start = vc.startScreenShare(sourceId: 'screen:1');
      await factoryCalled.future;
      final stop = vc.stopScreenShare();
      gate.complete();
      await start;
      await stop;

      verifyNever(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      );
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
      expect(vc.state.screenShareBusy, isFalse);
    });

    test('publish 待ちに停止されたら unpublish して破棄し、共有状態を残さない', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final publishGate = Completer<void>();
      final publishCalled = Completer<void>();
      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async {
        if (!publishCalled.isCompleted) publishCalled.complete();
        await publishGate.future;
        return publication;
      });
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      final start = vc.startScreenShare(sourceId: 'screen:1');
      await publishCalled.future;
      final stop = vc.stopScreenShare();
      publishGate.complete();
      await start;
      await stop;

      verify(() => participant.removePublishedTrack('TR_SHARE')).called(1);
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
      expect(vc.state.screenShareBusy, isFalse);
      expect(vc.state.videoStreams, isEmpty);
    });

    test('開始直後に停止されたらポータルを開かず factory も呼ばない', () async {
      var factoryCalls = 0;
      final vc = createController(
        tracksFactory: (_) async {
          factoryCalls++;
          return [screenShareVideoTrack()];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);

      final start = vc.startScreenShare(sourceId: 'screen:1');
      final stop = vc.stopScreenShare();
      await start;
      await stop;

      expect(factoryCalls, 0);
      verifyNever(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      );
      expect(vc.state.screenShareEnabled, isFalse);
    });

    test('生成待ちの停止ではキャンセル例外を投げない（ピッカー由来でない中断）', () async {
      final video = screenShareVideoTrack();
      final gate = Completer<void>();
      final factoryCalled = Completer<void>();
      final vc = createController(
        tracksFactory: (_) async {
          if (!factoryCalled.isCompleted) factoryCalled.complete();
          await gate.future;
          return [video];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPublication('TR_SHARE', track: video));

      final start = vc.startScreenShare(sourceId: 'screen:1');
      await factoryCalled.future;
      final stop = vc.stopScreenShare();
      gate.complete();

      await expectLater(start, completes);
      await expectLater(stop, completes);
      expect(vc.state.screenShareEnabled, isFalse);
    });
  });

  group('画面共有のシステム音声', () {
    test('音声共有 ON では映像と音声を publish し、停止で両方 unpublish する', () async {
      final video = screenShareVideoTrack();
      final audio = screenShareAudioTrack();
      final videoPub = videoPublication('TR_SHARE', track: video);
      final audioPub = audioPublication('TR_AUDIO', track: audio);
      MvScreenShareCaptureOptions? capturedOptions;
      final vc = createController(
        broadcastSettings: const BroadcastSettings(
          screenShareAudioEnabled: true,
        ),
        tracksFactory: (options) async {
          capturedOptions = options;
          return [video, audio];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);
      stubPublishAudio(audioPub);
      when(() => participant.videoTrackPublications).thenReturn([videoPub]);
      when(() => participant.audioTrackPublications).thenReturn([audioPub]);

      await vc.startScreenShare(sourceId: 'screen:1');

      expect(capturedOptions!.captureScreenAudio, isTrue);
      final publishedAudio = verify(
        () => participant.publishAudioTrack(
          captureAny(),
          publishOptions: captureAny(named: 'publishOptions'),
        ),
      ).captured;
      expect(publishedAudio[0], same(audio));
      expect((publishedAudio[1] as lk.AudioPublishOptions).red, isFalse);
      expect(vc.state.screenShareEnabled, isTrue);
      // ローカル配信音声は再生しないため、UI 向けの hasAudio は false のまま。
      expect(vc.state.videoStreams.first.hasAudio, isFalse);

      await vc.stopScreenShare();

      verify(() => participant.removePublishedTrack('TR_SHARE')).called(1);
      verify(() => participant.removePublishedTrack('TR_AUDIO')).called(1);
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      verify(() => audio.stop()).called(1);
      verify(() => audio.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
    });

    test('音声の publish に失敗しても映像の共有は続き、共有 MediaStream を壊さず音声だけ止める', () async {
      final sharedStream = _FakeMediaStream('shared-display-stream');
      final videoMediaTrack = _FakeMediaStreamTrack();
      final audioMediaTrack = _FakeMediaStreamTrack();
      final video = screenShareVideoTrack(
        mediaTrack: videoMediaTrack,
        mediaStream: sharedStream,
      );
      final audio = screenShareAudioTrack(
        mediaTrack: audioMediaTrack,
        mediaStream: sharedStream,
      );
      final videoPub = videoPublication('TR_SHARE', track: video);
      final vc = createController(
        broadcastSettings: const BroadcastSettings(
          screenShareAudioEnabled: true,
        ),
        tracksFactory: (_) async => [video, audio],
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);
      when(
        () => participant.publishAudioTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenThrow(StateError('audio failed'));
      when(() => participant.videoTrackPublications).thenReturn([videoPub]);

      await vc.startScreenShare(sourceId: 'screen:1');

      expect(vc.state.screenShareEnabled, isTrue);
      expect(vc.state.screenShareSourceName, isNull);
      // publishAudioTrack 内部の shouldStopOnFailure で共有ストリームが破棄されないよう
      // 先に start() が呼ばれ、失敗時は mediaStreamTrack.stop() のみを呼ぶ。
      verify(() => audio.start()).called(1);
      expect(audioMediaTrack.stopCount, 1);
      verifyNever(() => audio.stop());
      verifyNever(() => audio.dispose());
      verifyNever(() => video.stop());
      verifyNever(() => video.dispose());
      expect(videoMediaTrack.stopCount, 0);
      verifyNever(() => participant.removePublishedTrack('TR_AUDIO'));

      await vc.stopScreenShare();
      verify(() => participant.removePublishedTrack('TR_SHARE')).called(1);
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
    });

    test('映像と音声以外の余ったトラックは共有ストリームを壊さず止める', () async {
      final sharedStream = _FakeMediaStream('shared-display-stream');
      final video = screenShareVideoTrack(mediaStream: sharedStream);
      final videoPub = videoPublication('TR_SHARE', track: video);
      final extraSharedMediaTrack = _FakeMediaStreamTrack();
      final extraSharedVideo = screenShareVideoTrack(
        mediaTrack: extraSharedMediaTrack,
        mediaStream: sharedStream,
      );
      final extraOtherVideo = screenShareVideoTrack(
        mediaStream: _FakeMediaStream('other-stream'),
      );
      final vc = createController(
        tracksFactory: (_) async => [video, extraSharedVideo, extraOtherVideo],
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);
      when(() => participant.videoTrackPublications).thenReturn([videoPub]);

      await vc.startScreenShare(sourceId: 'screen:1');

      // 先頭の映像だけが publish され、余った映像は publish されない。
      verify(
        () => participant.publishVideoTrack(
          video,
          publishOptions: any(named: 'publishOptions'),
        ),
      ).called(1);
      verifyNever(
        () => participant.publishVideoTrack(
          extraSharedVideo,
          publishOptions: any(named: 'publishOptions'),
        ),
      );
      // 共有ストリームに属する余りトラックは mediaStreamTrack.stop() のみ呼ぶ。
      expect(extraSharedMediaTrack.stopCount, 1);
      verifyNever(() => extraSharedVideo.stop());
      verifyNever(() => extraSharedVideo.dispose());
      // 別ストリームの余りトラックはそのまま stop/dispose してよい。
      verify(() => extraOtherVideo.stop()).called(1);
      verify(() => extraOtherVideo.dispose()).called(1);
      verifyNever(() => video.stop());
      expect(vc.state.screenShareEnabled, isTrue);
    });
  });

  group('OS 側での共有終了（onEnded）', () {
    test('映像トラックの onEnded で自動停止し、二重発火しても二重停止しない', () async {
      final mediaTrack = _FakeMediaStreamTrack();
      final video = screenShareVideoTrack(mediaTrack: mediaTrack);
      final publication = videoPublication('TR_SHARE', track: video);
      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      var removeCalls = 0;
      var stopCalls = 0;
      var disposeCalls = 0;
      when(() => participant.removePublishedTrack(any())).thenAnswer((_) async {
        removeCalls++;
      });
      when(() => video.stop()).thenAnswer((_) async {
        stopCalls++;
        return true;
      });
      when(() => video.dispose()).thenAnswer((_) async {
        disposeCalls++;
        return true;
      });

      await vc.startScreenShare(sourceId: 'screen:1');
      expect(mediaTrack.onEnded, isNotNull);

      mediaTrack.onEnded!();
      await vc.waitForScreenShareOperations();

      expect(removeCalls, 1);
      expect(stopCalls, 1);
      expect(disposeCalls, 1);
      expect(vc.state.screenShareEnabled, isFalse);

      // 停止済みのトラックが再度 onEnded を出しても、もう停止処理は走らない。
      mediaTrack.onEnded!();
      await vc.waitForScreenShareOperations();

      expect(removeCalls, 1);
      expect(stopCalls, 1);
      expect(disposeCalls, 1);
      expect(vc.state.screenShareEnabled, isFalse);
    });

    test('publish 待ちに OS 側で終了したら unpublish して破棄し、例外にしない', () async {
      final mediaTrack = _FakeMediaStreamTrack();
      final video = screenShareVideoTrack(mediaTrack: mediaTrack);
      final publication = videoPublication('TR_SHARE', track: video);
      final publishGate = Completer<void>();
      final publishCalled = Completer<void>();
      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenAnswer((_) async {
        if (!publishCalled.isCompleted) publishCalled.complete();
        await publishGate.future;
        return publication;
      });
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      final start = vc.startScreenShare(sourceId: 'screen:1');
      await publishCalled.future;

      // publish 待ちの間に OS 側でキャプチャが終了する（videoEnded による中断）。
      mediaTrack.onEnded!();
      publishGate.complete();

      // 停止操作ではないため例外にはせず、publish 済みの publication は外す。
      await expectLater(start, completes);
      verify(() => participant.removePublishedTrack('TR_SHARE')).called(1);
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
      expect(vc.state.screenShareBusy, isFalse);
      expect(vc.state.videoStreams, isEmpty);
    });
  });

  group('画面共有の解放（退出・破棄）', () {
    test('leave で映像・音声を stop/dispose し、removePublishedTrack は呼ばない', () async {
      final video = screenShareVideoTrack();
      final audio = screenShareAudioTrack();
      final videoPub = videoPublication('TR_SHARE', track: video);
      final audioPub = audioPublication('TR_AUDIO', track: audio);
      final vc = createController(
        broadcastSettings: const BroadcastSettings(
          screenShareAudioEnabled: true,
        ),
        tracksFactory: (_) async => [video, audio],
      );
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);
      stubPublishAudio(audioPub);
      when(() => participant.videoTrackPublications).thenReturn([videoPub]);
      when(() => participant.audioTrackPublications).thenReturn([audioPub]);

      await vc.startScreenShare(sourceId: 'screen:1');
      await vc.leave();

      // 退出時は切断と競合する removePublishedTrack を呼ばず、端末だけ解放する。
      verifyNever(() => participant.removePublishedTrack(any()));
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      verify(() => audio.stop()).called(1);
      verify(() => audio.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
    });

    test('dispose でも共有中のトラックを stop/dispose する', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final vc = createController(tracksFactory: (_) async => [video]);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1');
      await vc.dispose();

      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
    });

    test('トラック生成待ちに退出したら publish せず、生成された映像と音声を破棄する', () async {
      final video = screenShareVideoTrack();
      final audio = screenShareAudioTrack();
      final gate = Completer<void>();
      final factoryCalled = Completer<void>();
      final vc = createController(
        broadcastSettings: const BroadcastSettings(
          screenShareAudioEnabled: true,
        ),
        tracksFactory: (_) async {
          if (!factoryCalled.isCompleted) factoryCalled.complete();
          await gate.future;
          return [video, audio];
        },
      );
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);

      final start = vc.startScreenShare(sourceId: 'screen:1');
      await factoryCalled.future;
      // getUserMedia（キャプチャ）の完了待ちの間に退出する。
      await vc.leave();
      gate.complete();
      await expectLater(start, completes);

      verifyNever(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      );
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      verify(() => audio.stop()).called(1);
      verify(() => audio.dispose()).called(1);
      // 退出後の状態（未接続・共有なし）を残し、遅れて完了した開始処理で上書きしない。
      expect(vc.state.status, VoiceConnectionStatus.disconnected);
      expect(vc.state.isActive, isFalse);
      expect(vc.state.screenShareEnabled, isFalse);
      expect(vc.state.screenShareBusy, isFalse);
    });
  });

  group('画面共有の開始失敗の分類', () {
    final cases = <String, ({Object error, VoiceScreenShareErrorCode code})>{
      'PlatformException(NotAllowedError)': (
        error: PlatformException(
          code: 'NotAllowedError',
          message: 'NotAllowedError',
        ),
        code: VoiceScreenShareErrorCode.permissionDenied,
      ),
      'NotFound': (
        error: StateError('NotFound'),
        code: VoiceScreenShareErrorCode.sourceNotFound,
      ),
      'source not found': (
        error: StateError('source not found'),
        code: VoiceScreenShareErrorCode.sourceNotFound,
      ),
      'Incorrect video->deviceId': (
        error: StateError('Incorrect video->deviceId'),
        code: VoiceScreenShareErrorCode.sourceNotFound,
      ),
      'それ以外': (
        error: StateError('boom'),
        code: VoiceScreenShareErrorCode.unavailable,
      ),
    };

    for (final entry in cases.entries) {
      test('キャプチャ失敗（${entry.key}）を ${entry.value.code.name} に分類する', () async {
        final vc = createController(
          tracksFactory: (_) async => throw entry.value.error,
        );
        addTearDown(vc.dispose);
        vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);

        await expectLater(
          vc.startScreenShare(sourceId: 'screen:1'),
          throwsA(
            isA<VoiceScreenShareException>().having(
              (e) => e.code,
              'code',
              entry.value.code,
            ),
          ),
        );
        expect(vc.state.screenShareEnabled, isFalse);
        expect(vc.state.screenShareBusy, isFalse);
      });
    }

    test('publish 失敗は publishFailed になり、トラックを解放する', () async {
      final video = screenShareVideoTrack();
      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      when(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).thenThrow(StateError('publish failed'));

      await expectLater(
        vc.startScreenShare(sourceId: 'screen:1'),
        throwsA(
          isA<VoiceScreenShareException>().having(
            (e) => e.code,
            'code',
            VoiceScreenShareErrorCode.publishFailed,
          ),
        ),
      );

      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
      expect(vc.state.screenShareBusy, isFalse);
    });

    test('映像トラックが得られなければ unavailable にして破棄する', () async {
      final audio = screenShareAudioTrack();
      final vc = createController(tracksFactory: (_) async => [audio]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);

      await expectLater(
        vc.startScreenShare(sourceId: 'screen:1'),
        throwsA(
          isA<VoiceScreenShareException>().having(
            (e) => e.code,
            'code',
            VoiceScreenShareErrorCode.unavailable,
          ),
        ),
      );

      verify(() => audio.stop()).called(1);
      verify(() => audio.dispose()).called(1);
      expect(vc.state.screenShareEnabled, isFalse);
    });
  });

  group('画面共有のキャプチャ元一覧', () {
    const sources = [
      VoiceScreenShareSource(id: 'screen:1', name: 'モニター 1', isWindow: false),
      VoiceScreenShareSource(id: 'window:1', name: 'ターミナル', isWindow: true),
    ];

    test('Wayland セッションでは Screen のみ、それ以外では Screen と Window を要求する', () {
      expect(
        desktopCaptureSourceTypes(
          isLinux: true,
          environment: const {
            'XDG_SESSION_TYPE': 'wayland',
            'WAYLAND_DISPLAY': 'wayland-0',
          },
        ),
        const [rtc.SourceType.Screen],
      );
      expect(
        desktopCaptureSourceTypes(
          isLinux: true,
          environment: const {'XDG_SESSION_TYPE': 'x11', 'DISPLAY': ':0'},
        ),
        const [rtc.SourceType.Screen, rtc.SourceType.Window],
      );
      expect(
        desktopCaptureSourceTypes(
          isLinux: false,
          environment: const {
            'XDG_SESSION_TYPE': 'wayland',
            'WAYLAND_DISPLAY': 'wayland-0',
          },
        ),
        const [rtc.SourceType.Screen, rtc.SourceType.Window],
      );
    });

    test('fetcher の結果をそのまま返す', () async {
      final vc = createController(
        tracksFactory: (_) async => const [],
        sourcesFetcher: () async => sources,
      );
      addTearDown(vc.dispose);

      expect(await vc.listScreenShareSources(), sources);
    });

    test('取得に失敗したら unavailable の例外にする', () async {
      final vc = createController(
        tracksFactory: (_) async => const [],
        sourcesFetcher: () async => throw StateError('boom'),
      );
      addTearDown(vc.dispose);

      await expectLater(
        vc.listScreenShareSources(),
        throwsA(
          isA<VoiceScreenShareException>().having(
            (e) => e.code,
            'code',
            VoiceScreenShareErrorCode.unavailable,
          ),
        ),
      );
    });
  });

  group('配信中の設定変更', () {
    test('FPS・ビットレートの変更を送信エンコーディングへ即時反映する', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final sender = _MockRtpSender();
      final encoding = rtc.RTCRtpEncoding(
        maxBitrate: kDefaultScreenShareBitrateKbps * 1000,
        maxFramerate: kDefaultScreenShareFps,
      );
      final parameters = rtc.RTCRtpParameters(encodings: [encoding]);
      when(() => sender.parameters).thenReturn(parameters);
      when(() => sender.setParameters(any())).thenAnswer((_) async => true);
      when(() => video.sender).thenReturn(sender);

      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1');
      await vc.updateBroadcastSettings(
        const BroadcastSettings(
          screenShareFps: 60,
          screenShareBitrateKbps: 8000,
        ),
      );

      expect(encoding.maxBitrate, 8000 * 1000);
      expect(encoding.maxFramerate, 60);
      final sent = verify(() => sender.setParameters(captureAny())).captured;
      expect(sent.single, same(parameters));
      expect(vc.state.screenShareEnabled, isTrue);
    });

    test('エンコーディングがまだ無ければ何もせず、共有は継続する', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final sender = _MockRtpSender();
      when(() => sender.parameters).thenReturn(rtc.RTCRtpParameters());
      when(() => video.sender).thenReturn(sender);

      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1');
      await vc.updateBroadcastSettings(
        const BroadcastSettings(screenShareBitrateKbps: 6000),
      );

      verifyNever(() => sender.setParameters(any()));
      expect(vc.state.screenShareEnabled, isTrue);
    });

    test('解像度・システム音声の変更では共有を再起動しない', () async {
      var factoryCalls = 0;
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final vc = createController(
        tracksFactory: (_) async {
          factoryCalls++;
          return [video];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1');

      await vc.updateBroadcastSettings(
        const BroadcastSettings(
          screenShareResolution: ScreenShareResolution.p720,
          screenShareAudioEnabled: true,
          screenShareShowCursor: false,
        ),
      );

      expect(factoryCalls, 1);
      verify(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      ).called(1);
      verifyNever(() => participant.removePublishedTrack(any()));
      expect(vc.state.screenShareEnabled, isTrue);
    });

    test('setParameters が拒否されたら元のエンコーディング値へ戻し、次回再試行できる', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final sender = _MockRtpSender();
      final encoding = rtc.RTCRtpEncoding(
        maxBitrate: kDefaultScreenShareBitrateKbps * 1000,
        maxFramerate: kDefaultScreenShareFps,
      );
      final parameters = rtc.RTCRtpParameters(encodings: [encoding]);
      var callCount = 0;
      when(() => sender.parameters).thenReturn(parameters);
      when(() => sender.setParameters(any())).thenAnswer((_) async {
        callCount++;
        return callCount >= 2;
      });
      when(() => video.sender).thenReturn(sender);

      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1');

      // 1 回目は拒否される → キャッシュ済み encoding は元の値に戻る。
      await vc.updateBroadcastSettings(
        const BroadcastSettings(
          screenShareFps: 60,
          screenShareBitrateKbps: 6000,
        ),
      );
      expect(encoding.maxBitrate, kDefaultScreenShareBitrateKbps * 1000);
      expect(encoding.maxFramerate, kDefaultScreenShareFps);

      // 別の値へ変えてから同じ値へ戻したときも、changed == true で再試行され成功する。
      await vc.updateBroadcastSettings(
        const BroadcastSettings(
          screenShareFps: 60,
          screenShareBitrateKbps: 6000,
        ),
      );
      // 同じ BroadcastSettings だと prev == next でスキップされるため、ビットレートを変えて検証。
      await vc.updateBroadcastSettings(
        const BroadcastSettings(
          screenShareFps: 60,
          screenShareBitrateKbps: 6500,
        ),
      );
      expect(callCount, 2);
      expect(encoding.maxBitrate, 6500 * 1000);
      expect(encoding.maxFramerate, 60);
    });

    test('ビットレートは 20Mbps にクランプして送信エンコーディングへ反映する', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final sender = _MockRtpSender();
      final encoding = rtc.RTCRtpEncoding(
        maxBitrate: kDefaultScreenShareBitrateKbps * 1000,
        maxFramerate: kDefaultScreenShareFps,
      );
      final parameters = rtc.RTCRtpParameters(encodings: [encoding]);
      when(() => sender.parameters).thenReturn(parameters);
      when(() => sender.setParameters(any())).thenAnswer((_) async => true);
      when(() => video.sender).thenReturn(sender);

      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1');
      await vc.updateBroadcastSettings(
        const BroadcastSettings(screenShareBitrateKbps: 50000),
      );

      expect(encoding.maxBitrate, 20000 * 1000);
      expect(kMaxScreenShareBitrateKbps, 20000);
    });

    test('選んだコーデックで、backup codec なしで配信を始める', () async {
      final video = screenShareVideoTrack();
      final publication = videoPublication('TR_SHARE', track: video);
      final vc = createController(
        broadcastSettings: const BroadcastSettings(
          screenShareCodec: ScreenShareCodec.vp9,
        ),
        tracksFactory: (_) async => [video],
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(publication);
      when(() => participant.videoTrackPublications).thenReturn([publication]);

      await vc.startScreenShare(sourceId: 'screen:1');
      final captured = verify(
        () => participant.publishVideoTrack(
          any(),
          publishOptions: captureAny(named: 'publishOptions'),
        ),
      ).captured;
      final options = captured.single as lk.VideoPublishOptions;
      expect(options.videoCodec, 'vp9');
      expect(options.backupVideoCodec.enabled, isFalse);
    });
  });

  group('事前取得済み画面共有（Wayland ネイティブポータル）', () {
    test(
      'prepareScreenShare で取得したトラックを startPreparedScreenShare で公開できる',
      () async {
        final video = screenShareVideoTrack();
        final publication = videoPublication('TR_PREPARED', track: video);
        final vc = createController(tracksFactory: (_) async => [video]);
        addTearDown(vc.dispose);
        vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
        stubPublishVideo(publication);
        when(() => participant.videoTrackPublications)
            .thenReturn([publication]);

        final prepared = await vc.prepareScreenShare();
        expect(vc.state.screenShareEnabled, isFalse);

        // 準備後にビットレートを変えても publish 時の最新設定が使われる。
        await vc.updateBroadcastSettings(
          const BroadcastSettings(screenShareBitrateKbps: 6000),
        );
        await vc.startPreparedScreenShare(prepared);

        expect(vc.state.screenShareEnabled, isTrue);
        final captured =
            verify(
                  () => participant.publishVideoTrack(
                    video,
                    publishOptions: captureAny(named: 'publishOptions'),
                  ),
                ).captured.single
                as lk.VideoPublishOptions;
        expect(captured.screenShareEncoding?.maxBitrate, 6000 * 1000);
      },
    );

    test('未接続で startPreparedScreenShare を呼んだらトラックを破棄する', () async {
      final video = screenShareVideoTrack();
      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);

      final prepared = await vc.prepareScreenShare();
      await vc.startPreparedScreenShare(prepared);

      expect(vc.state.screenShareEnabled, isFalse);
      verify(() => video.stop()).called(1);
      verify(() => video.dispose()).called(1);
    });

    test(
      '音声 ON で事前取得したあとに音声 OFF にして開始すると、共有ストリームを壊さず音声だけ止めて映像のみ公開する',
      () async {
        final sharedStream = _FakeMediaStream('shared-wayland-stream');
        final videoMediaTrack = _FakeMediaStreamTrack();
        final audioMediaTrack = _FakeMediaStreamTrack();
        final video = screenShareVideoTrack(
          mediaTrack: videoMediaTrack,
          mediaStream: sharedStream,
        );
        final audio = screenShareAudioTrack(
          mediaTrack: audioMediaTrack,
          mediaStream: sharedStream,
        );
        final videoPub = videoPublication('TR_PREPARED', track: video);
        final vc = createController(
          broadcastSettings: const BroadcastSettings(
            screenShareAudioEnabled: true,
          ),
          tracksFactory: (_) async => [video, audio],
        );
        addTearDown(vc.dispose);
        vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
        stubPublishVideo(videoPub);
        when(() => participant.videoTrackPublications).thenReturn([videoPub]);

        final prepared = await vc.prepareScreenShare();
        expect(prepared.audioTrack, same(audio));

        // 公開前に「システム音声を共有」を OFF へ切り替える。
        await vc.updateBroadcastSettings(
          const BroadcastSettings(screenShareAudioEnabled: false),
        );
        await vc.startPreparedScreenShare(prepared);

        expect(vc.state.screenShareEnabled, isTrue);
        verify(
          () => participant.publishVideoTrack(
            video,
            publishOptions: any(named: 'publishOptions'),
          ),
        ).called(1);
        verifyNever(
          () => participant.publishAudioTrack(
            any(),
            publishOptions: any(named: 'publishOptions'),
          ),
        );
        expect(audioMediaTrack.stopCount, 1);
        verifyNever(() => audio.stop());
        verifyNever(() => audio.dispose());
        verifyNever(() => video.stop());
        verifyNever(() => video.dispose());
        expect(videoMediaTrack.stopCount, 0);
      },
    );
  });

  group('WHIP（OBS 入力）での共有', () {
    test('パススルーで映像と音声公開し、音声リレー中は screenShareAudio も配信する', () async {
      final video = screenShareVideoTrack();
      final audio = screenShareAudioTrack();
      final videoPub = videoPublication('TR_W', track: video);
      final audioPub = audioPublication('TR_WA', track: audio);
      MvScreenShareCaptureOptions? captured;

      final vc = createController(
        tracksFactory: (options) async {
          captured = options;
          return [video, audio];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);
      stubPublishAudio(audioPub);

      await vc.startWhipScreenShare(
        _FakeWhipSource(hasAudio: true),
        sourceName: 'OBS (WHIP)',
      );

      // リレー由来のソース。解像度上限は付けず、音声はリレーから取る。
      expect(captured, isNotNull);
      expect(captured!.sourceId, 'whip-relay:42');
      expect(captured!.captureScreenAudio, isTrue);
      expect(captured!.maxWidth, isNull);
      expect(captured!.maxHeight, isNull);

      final published = verify(
        () => participant.publishVideoTrack(
          captureAny(),
          publishOptions: captureAny(named: 'publishOptions'),
        ),
      ).captured;
      final options = published[1] as lk.VideoPublishOptions;
      expect(options.videoCodec, 'h264');
      expect(options.backupVideoCodec.enabled, isFalse);
      expect(options.simulcast, isFalse);
      // OBS の設定に従うため、アプリのスライダー上限は使わない。
      expect(
        options.screenShareEncoding!.maxBitrate,
        kWhipPassthroughMaxBitrate,
      );

      verify(() => audio.start()).called(1);
      verify(
        () => participant.publishAudioTrack(
          audio,
          publishOptions: any(named: 'publishOptions'),
        ),
      ).called(1);
      expect(vc.state.screenShareEnabled, isTrue);
      expect(vc.state.screenShareSourceName, 'OBS (WHIP)');
    });

    test('音声なしのセッションは captureScreenAudio なしで映像だけ配信する', () async {
      final video = screenShareVideoTrack();
      final videoPub = videoPublication('TR_W', track: video);
      MvScreenShareCaptureOptions? captured;

      final vc = createController(
        tracksFactory: (options) async {
          captured = options;
          return [video];
        },
      );
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);

      await vc.startWhipScreenShare(_FakeWhipSource(hasAudio: false));

      expect(captured!.captureScreenAudio, isFalse);
      verifyNever(
        () => participant.publishAudioTrack(
          any(),
          publishOptions: any(named: 'publishOptions'),
        ),
      );
      expect(vc.state.screenShareEnabled, isTrue);
    });

    test('サーバーが配信コーデックを書き換えた検査は配信側統計で行う（公開はそのまま始まる）', () async {
      // flutter_webrtc の sender.parameters はアテにできないため、書き換え
      // 検査は publish 完了後の配信側統計 (_checkWhipPublish) で行う。
      // ここでは公開そのものが成功することだけを確認する。
      final video = screenShareVideoTrack();
      final videoPub = videoPublication('TR_W', track: video);

      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);

      await vc.startWhipScreenShare(
        _FakeWhipSource(codec: WhipVideoCodec.h264),
      );

      expect(vc.state.screenShareEnabled, isTrue);
      expect(vc.whipSendStats, isNull); // 検査完了前は未取得
    });

    test('WHIP 共有中は配信設定の即時反映 (applyEncoding) を無視する', () async {
      final encoding = rtc.RTCRtpEncoding(maxBitrate: 1, maxFramerate: 1);
      final sender = _MockRtpSender();
      when(() => sender.parameters).thenReturn(
        rtc.RTCRtpParameters(
          codecs: [rtc.RTCRTPCodec(name: 'H264')],
          encodings: [encoding],
        ),
      );
      when(() => sender.setParameters(any())).thenAnswer((_) async => true);
      final video = screenShareVideoTrack(sender: sender);
      final videoPub = videoPublication('TR_W', track: video);

      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);

      await vc.startWhipScreenShare(_FakeWhipSource());
      expect(vc.state.screenShareEnabled, isTrue);

      await vc.updateBroadcastSettings(
        const BroadcastSettings(
          screenShareBitrateKbps: 1000,
          screenShareFps: 10,
        ),
      );
      verifyNever(() => sender.setParameters(any()));
    });

    test('共有を止めてもソース (WHIP セッション) はそのまま', () async {
      final video = screenShareVideoTrack();
      final videoPub = videoPublication('TR_W', track: video);
      final vc = createController(tracksFactory: (_) async => [video]);
      addTearDown(vc.dispose);
      vc.debugAttachLkRoomForCameraTest(room, matrixRoom: matrixRoom);
      stubPublishVideo(videoPub);

      final source = _FakeWhipSource();
      await vc.startWhipScreenShare(source);
      await vc.stopScreenShare();

      expect(vc.state.screenShareEnabled, isFalse);
      // セッション側 (呼び出し側) はそのまま再度開始できる。
      await vc.startWhipScreenShare(source);
      expect(vc.state.screenShareEnabled, isTrue);
      verify(
        () => participant.publishVideoTrack(
          video,
          publishOptions: any(named: 'publishOptions'),
        ),
      ).called(2);
    });
  });

  group('WHIP 配信側統計の読み取り', () {
    rtc.StatsReport report(
      String id,
      String type,
      Map<String, Object?> values,
    ) => rtc.StatsReport(id, type, 0, values);

    test('videoCodecsInSdp: 映像の m= 行から RTX などを除いて順に返す', () {
      final sdp = [
        'v=0',
        'm=audio 9 UDP/TLS/RTP/SAVPF 111',
        'a=rtpmap:111 opus/48000/2',
        'm=video 9 UDP/TLS/RTP/SAVPF 45 96 98 99 100',
        'a=rtpmap:45 AV1/90000',
        'a=rtpmap:96 VP8/90000',
        'a=rtpmap:98 rtx/90000',
        'a=rtpmap:99 VP9/90000',
        'a=rtpmap:100 H264/90000',
      ].join('\n');
      expect(videoCodecsInSdp(sdp), ['av1', 'vp8', 'vp9', 'h264']);
      expect(videoCodecsInSdp('v=0\n'), isEmpty);
      expect(videoCodecsInSdp(null), isEmpty);
    });

    test('映像の outbound-rtp が無ければ null', () {
      expect(
        parseWhipSendStats([
          report('out-audio', 'outbound-rtp', {
            'kind': 'audio',
            'framesSent': 9,
          }),
        ]),
        isNull,
      );
    });

    test('outbound-rtp と codec-stats からコーデック・実装・フレーム数を求める', () {
      final stats = parseWhipSendStats([
        report('codec-1', 'codec', {'mimeType': 'video/AV1'}),
        report('out-vid', 'outbound-rtp', {
          'kind': 'video',
          'codecId': 'codec-1',
          'encoderImplementation': 'PassthroughAV1',
          'framesSent': 120,
          'framesPerSecond': 29.5,
          'pliCount': 7,
          'firCount': 1,
          'nackCount': 23,
          'retransmittedPacketsSent': 15,
          'hugeFramesSent': 4,
          'packetsSent': 2200,
          'bytesSent': 1040000,
          'ssrc': 333, // ネイティブ実体は int (kUint32 → Dart int)。
          'active': true,
          'targetBitrate': 8500000,
        }),
      ]);
      expect(stats, isNotNull);
      expect(stats!.codecName, 'av1');
      expect(stats.encoderImplementation, 'PassthroughAV1');
      expect(stats.framesSent, 120);
      expect(stats.framesPerSecond, 29.5);
      expect(stats.pliCount, 7);
      expect(stats.firCount, 1);
      expect(stats.nackCount, 23);
      expect(stats.retransmittedPacketsSent, 15);
      expect(stats.hugeFramesSent, 4);
      expect(stats.packetsSent, 2200);
      expect(stats.bytesSent, 1040000);
      expect(stats.ssrc, '333');
      expect(stats.active, true);
      expect(stats.targetBitrate, 8500000);
    });

    test('mediaType が video の古い形式も映像として扱う', () {
      final stats = parseWhipSendStats([
        report('out-vid', 'outbound-rtp', {
          'mediaType': 'video',
          'framesSent': 3,
        }),
      ]);
      expect(stats, isNotNull);
      expect(stats!.codecName, isNull);
      expect(stats.framesSent, 3);
      // 統計に出ていないカウンタは 0、targetBitrate は null。
      expect(stats.pliCount, 0);
      expect(stats.nackCount, 0);
      expect(stats.packetsSent, 0);
      expect(stats.ssrc, isNull);
      expect(stats.active, isNull);
      expect(stats.targetBitrate, isNull);
    });

    test('whipCodecMismatch: 実際のコーデックが読めなければ検証しない', () {
      expect(
        whipCodecMismatch(
          trackCodec: null,
          statsCodecName: null,
          requested: WhipVideoCodec.av1,
        ),
        isNull,
      );
      expect(
        whipCodecMismatch(
          trackCodec: '',
          statsCodecName: '',
          requested: WhipVideoCodec.av1,
        ),
        isNull,
      );
    });

    test('whipCodecMismatch: 一致なら null（統計を優先）', () {
      expect(
        whipCodecMismatch(
          trackCodec: 'AV1',
          statsCodecName: 'AV1',
          requested: WhipVideoCodec.av1,
        ),
        isNull,
      );
      expect(
        whipCodecMismatch(
          trackCodec: null,
          statsCodecName: 'h264',
          requested: WhipVideoCodec.h264,
        ),
        isNull,
      );
      expect(
        whipCodecMismatch(
          trackCodec: 'AV1',
          statsCodecName: null,
          requested: WhipVideoCodec.av1,
        ),
        isNull,
      );
    });

    test('whipCodecMismatch: 統計が要求と違えば trackCodec が一致していても検出する', () {
      // livekit_client の track.codec は要求した av1 のままでも、実際に
      // ネゴシエートされた統計が vp8 ならサーバー側で別コーデックに
      // フォールバックしている。
      expect(
        whipCodecMismatch(
          trackCodec: 'av1',
          statsCodecName: 'vp8',
          requested: WhipVideoCodec.av1,
        ),
        'vp8',
      );
      expect(
        whipCodecMismatch(
          trackCodec: 'vp8',
          statsCodecName: 'av1',
          requested: WhipVideoCodec.av1,
        ),
        isNull,
      );
    });

    test('whipCodecMismatch: 統計が読めなければ trackCodec で検証する', () {
      expect(
        whipCodecMismatch(
          trackCodec: 'vp8',
          statsCodecName: null,
          requested: WhipVideoCodec.av1,
        ),
        'vp8',
      );
    });

    test('formatWhipStatsLog / formatWhipStatsDeltaLog が全診断項目を含む', () {
      const relay1 = WhipRelayStats(frames: 100, keyFrames: 2, dropped: 1);
      const send1 = WhipSendStats(
        codecMime: 'video/AV1',
        encoderImplementation: 'PassthroughAV1',
        framesSent: 95,
        framesPerSecond: 30.0,
        pliCount: 1,
        firCount: 0,
        nackCount: 4,
        retransmittedPacketsSent: 2,
        hugeFramesSent: 3,
        packetsSent: 1000,
        bytesSent: 500000,
        ssrc: '111',
        active: true,
        targetBitrate: 8500000,
      );
      const relay2 = WhipRelayStats(frames: 160, keyFrames: 3, dropped: 2);
      const send2 = WhipSendStats(
        codecMime: 'video/AV1',
        encoderImplementation: 'PassthroughAV1',
        framesSent: 150,
        framesPerSecond: 29.5,
        pliCount: 2,
        firCount: 1,
        nackCount: 9,
        retransmittedPacketsSent: 6,
        hugeFramesSent: 5,
        packetsSent: 1800,
        bytesSent: 920000,
        ssrc: '111',
        active: true,
        targetBitrate: 2300000,
      );

      final initial = formatWhipStatsLog(relay: relay1, send: send1);
      expect(initial, contains('WHIP stats:'));
      expect(initial, contains('relay(frames=100, key=2, dropped=1)'));
      expect(initial, contains('codec=av1'));
      expect(initial, contains('encoder=PassthroughAV1'));
      expect(initial, contains('ssrc=111'));
      expect(initial, contains('active=true'));
      expect(initial, contains('fps=30.0'));
      expect(initial, contains('huge=3'));
      expect(initial, contains('targetMbps=8.5'));
      expect(initial, contains('gap=5'));

      final delta = formatWhipStatsDeltaLog(
        prevRelay: relay1,
        relay: relay2,
        prevSend: send1,
        send: send2,
      );
      expect(delta, contains('WHIP stats delta:'));
      expect(delta, contains('relay(+60, key+1, dropped+1)'));
      expect(delta, contains('send(+55,'));
      expect(delta, contains('codec=av1'));
      expect(delta, contains('encoder=PassthroughAV1'));
      expect(delta, contains('ssrc=111'));
      expect(delta, contains('fps=29.5'));
      expect(delta, contains('huge+2'));
      expect(delta, contains('targetMbps=2.3'));
      expect(delta, contains('active=true'));
      expect(delta, contains('gap=10'));
    });

    test('WhipStatsLogTracker は初回・差分・SSRC 変化を出力する', () {
      final logs = <String>[];
      final sub = log('voice').onRecord.listen((r) => logs.add(r.message));
      addTearDown(sub.cancel);

      final tracker = WhipStatsLogTracker();
      const relay1 = WhipRelayStats(frames: 10, keyFrames: 1, dropped: 0);
      const send1 = WhipSendStats(
        codecMime: 'video/H264',
        encoderImplementation: 'PassthroughH264',
        framesSent: 10,
        framesPerSecond: 60.0,
        pliCount: 0,
        firCount: 0,
        nackCount: 0,
        retransmittedPacketsSent: 0,
        hugeFramesSent: 1,
        packetsSent: 100,
        bytesSent: 50000,
        ssrc: '100',
        active: true,
        targetBitrate: 10000000,
      );
      const relay2 = WhipRelayStats(frames: 70, keyFrames: 2, dropped: 0);
      const send2 = WhipSendStats(
        codecMime: 'video/H264',
        encoderImplementation: 'PassthroughH264',
        framesSent: 70,
        framesPerSecond: 59.8,
        pliCount: 1,
        firCount: 0,
        nackCount: 2,
        retransmittedPacketsSent: 1,
        hugeFramesSent: 2,
        packetsSent: 700,
        bytesSent: 350000,
        ssrc: '200',
        active: true,
        targetBitrate: 9500000,
      );

      tracker.record(relay: relay1, send: send1);
      tracker.record(relay: relay2, send: send2);

      expect(logs, hasLength(3));
      expect(logs[0], startsWith('WHIP stats:'));
      expect(logs[1], 'WHIP send SSRC changed: 100 -> 200');
      expect(logs[2], startsWith('WHIP stats delta:'));
      expect(logs[2], contains('huge+1'));
      expect(logs[2], contains('targetMbps=9.5'));
    });

    test('デバッグ有効時は WHIP 共有中にバックグラウンドで統計ログを定期出力し、停止・破棄で止まる', () async {
      final video = screenShareVideoTrack();
      final videoPub = videoPublication('TR_W', track: video);
      stubPublishVideo(videoPub);

      var sendStats = const WhipSendStats(
        codecMime: 'video/AV1',
        encoderImplementation: 'PassthroughAV1',
        framesSent: 30,
        framesPerSecond: 30.0,
        pliCount: 0,
        firCount: 0,
        nackCount: 0,
        retransmittedPacketsSent: 0,
        hugeFramesSent: 1,
        packetsSent: 300,
        bytesSent: 150000,
        ssrc: '42',
        active: true,
        targetBitrate: 6000000,
      );
      final source = _FakeWhipSource(
        codec: WhipVideoCodec.av1,
        hasAudio: false,
        relayStats: const WhipRelayStats(frames: 32, keyFrames: 1, dropped: 0),
      );
      var polls = 0;

      final controller = VoiceScreenShareController(
        tracksFactory: (_) async => [video],
        whipDebugLoggingEnabled: () => true,
        whipDebugStatsInterval: const Duration(milliseconds: 20),
        whipSendStatsFetcher: () async {
          polls++;
          if (polls == 2) {
            source.relayStats = const WhipRelayStats(
              frames: 92,
              keyFrames: 2,
              dropped: 1,
            );
            sendStats = const WhipSendStats(
              codecMime: 'video/AV1',
              encoderImplementation: 'PassthroughAV1',
              framesSent: 88,
              framesPerSecond: 29.0,
              pliCount: 1,
              firCount: 0,
              nackCount: 3,
              retransmittedPacketsSent: 1,
              hugeFramesSent: 2,
              packetsSent: 900,
              bytesSent: 450000,
              ssrc: '42',
              active: true,
              targetBitrate: 4200000,
            );
          }
          return sendStats;
        },
        room: () => room,
        isConnected: () => true,
        generation: () => 1,
        broadcastSettings: () => const BroadcastSettings(),
        isE2ee: () => false,
        localStreamId: () => localStreamId,
        applyOwnKeyIndex: () async {},
        onStateChanged: ({
          required busy,
          enabled,
          sourceName,
          required clearSourceName,
        }) {},
        onLocalStreamStarted: (_) {},
        onLocalStreamStopped: (_) {},
        onRebuildParticipants: () {},
      );
      addTearDown(controller.beginTeardown);

      final logs = <String>[];
      final sub = log('voice').onRecord.listen((r) => logs.add(r.message));
      addTearDown(sub.cancel);

      await controller.startWhip(source: source, sourceName: 'OBS');
      expect(controller.isWhipDebugStatsLoggingActive, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 70));
      await controller.stop();
      expect(controller.isWhipDebugStatsLoggingActive, isFalse);

      expect(logs.any((m) => m.startsWith('WHIP stats:')), isTrue);
      expect(
        logs.any(
          (m) =>
              m.startsWith('WHIP stats delta:') &&
              m.contains('huge+1') &&
              m.contains('targetMbps=4.2'),
        ),
        isTrue,
      );

      final countAfterStop = polls;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(polls, countAfterStop);
    });

    test('デバッグ無効時は WHIP 共有中でもバックグラウンド統計タイマーを起動しない', () async {
      final video = screenShareVideoTrack();
      final videoPub = videoPublication('TR_W', track: video);
      stubPublishVideo(videoPub);

      final controller = VoiceScreenShareController(
        tracksFactory: (_) async => [video],
        whipDebugLoggingEnabled: () => false,
        whipDebugStatsInterval: const Duration(milliseconds: 10),
        room: () => room,
        isConnected: () => true,
        generation: () => 1,
        broadcastSettings: () => const BroadcastSettings(),
        isE2ee: () => false,
        localStreamId: () => localStreamId,
        applyOwnKeyIndex: () async {},
        onStateChanged: ({
          required busy,
          enabled,
          sourceName,
          required clearSourceName,
        }) {},
        onLocalStreamStarted: (_) {},
        onLocalStreamStopped: (_) {},
        onRebuildParticipants: () {},
      );
      addTearDown(controller.beginTeardown);

      await controller.startWhip(
        source: _FakeWhipSource(hasAudio: false),
        sourceName: 'OBS',
      );
      expect(controller.isWhipDebugStatsLoggingActive, isFalse);
    });
  });
}
