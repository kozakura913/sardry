// 複数配信のグリッド表示・単一ステージ・下部ストリップのウィジェットテスト。

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ui/fullscreen_video_view.dart';
import 'package:sardry/features/voice/ui/participant_grid.dart';
import 'package:sardry/features/voice/ui/participant_tile.dart';
import 'package:sardry/features/voice/ui/stream_grid_layout.dart';
import 'package:sardry/features/voice/ui/stream_selector_layout.dart';
import 'package:sardry/features/voice/ui/stream_stage_tile.dart';
import 'package:sardry/features/voice/ui/video_stream_tile.dart';
import 'package:sardry/features/voice/ui/voice_room_view.dart';
import 'package:sardry/features/voice/ui/watched_streams_layout.dart';
import 'package:sardry/features/voice/ui/zoomable_video_viewport.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockVoiceController extends Mock implements VoiceController {}

class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

class _FixedBroadcastSettingsNotifier extends BroadcastSettingsNotifier {
  _FixedBroadcastSettingsNotifier(this.initial);

  final BroadcastSettings initial;

  @override
  Future<BroadcastSettings> build() async => initial;
}

void main() {
  const roomId = '!voice:example.org';
  const me = '@me:example.org';
  const myDevice = 'DEV0';
  const alice = VoiceParticipant(
    userId: '@alice:example.org',
    deviceId: 'DEV1',
    displayName: 'Alice',
  );

  const s1 = VoiceVideoStream(
    streamId: '@alice:example.org|DEV1|screenShare',
    userId: '@alice:example.org',
    deviceId: 'DEV1',
    displayName: 'Alice',
    source: VoiceVideoSource.screenShare,
    hasAudio: true,
  );
  const s2 = VoiceVideoStream(
    streamId: '@bob:example.org|DEV2|camera',
    userId: '@bob:example.org',
    deviceId: 'DEV2',
    displayName: 'Bob',
    source: VoiceVideoSource.camera,
  );
  const s3 = VoiceVideoStream(
    streamId: '@carol:example.org|DEV3|screenShare',
    userId: '@carol:example.org',
    deviceId: 'DEV3',
    displayName: 'Carol',
    source: VoiceVideoSource.screenShare,
  );
  const s4 = VoiceVideoStream(
    streamId: '@dave:example.org|DEV4|camera',
    userId: '@dave:example.org',
    deviceId: 'DEV4',
    displayName: 'Dave',
    source: VoiceVideoSource.camera,
  );
  const localCamera = VoiceVideoStream(
    streamId: '$me|$myDevice|camera',
    userId: me,
    deviceId: myDevice,
    displayName: '自分',
    source: VoiceVideoSource.camera,
    isLocal: true,
    cameraFacing: VoiceCameraFacing.back,
  );

  VoiceVideoStream remoteStream(int i) => VoiceVideoStream(
    streamId: '@user$i:example.org|DEV$i|screenShare',
    userId: '@user$i:example.org',
    deviceId: 'DEV$i',
    displayName: 'User $i',
    source: VoiceVideoSource.screenShare,
  );

  late _MockClient client;
  late _MockRoom room;
  late _MockVoiceController controller;

  setUpAll(() {
    registerFallbackValue(const RoomId(roomId));
    registerFallbackValue(_MockRoom());
    registerFallbackValue(const AudioSettings());
    registerFallbackValue(const BroadcastSettings());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
    room = _MockRoom();
    controller = _MockVoiceController();

    when(() => room.id).thenReturn(const RoomId(roomId));
    when(() => room.getLocalizedDisplayname()).thenReturn('雑談ボイス');
    when(() => room.isUnread).thenReturn(false);
    when(() => room.hasNewMessages).thenReturn(false);
    when(() => room.notificationCount).thenReturn(0);
    when(() => room.isDirectChat).thenReturn(false);
    when(() => room.highlightCount).thenReturn(0);
    when(() => client.getRoomById(const RoomId(roomId))).thenReturn(room);

    when(() => controller.audioDevicesChanged)
        .thenAnswer((_) => const Stream<void>.empty());
    when(() => controller.inputLevelDb)
        .thenAnswer((_) => const Stream<double>.empty());
    when(() => controller.updateSettings(any())).thenAnswer((_) async {});
    when(() => controller.updateBroadcastSettings(any()))
        .thenAnswer((_) async {});
    when(() => controller.setCameraEnabled(any())).thenAnswer((_) async {});
    when(() => controller.switchCamera()).thenAnswer((_) async {});
    when(() => controller.videoTrackFor(any())).thenReturn(null);
    when(() => controller.watchStream(any())).thenAnswer((_) {});
    when(() => controller.unwatchStream(any())).thenAnswer((_) {});
    when(() => controller.minimizeStream(any())).thenAnswer((_) {});
    when(() => controller.setStreamAudioMuted(any(), any()))
        .thenAnswer((_) async {});
    when(() => controller.setStreamAudioVolume(any(), any()))
        .thenAnswer((_) async {});
    when(() => controller.leave()).thenAnswer((_) async {});
    when(() => controller.join(any())).thenAnswer((_) async {});
    when(() => controller.setMuted(any())).thenAnswer((_) async {});
    when(() => controller.setDeafened(any())).thenAnswer((_) async {});
  });

  VoiceCallState joinedState({
    List<VoiceVideoStream> streams = const [],
    Set<String> watched = const {},
    Set<String> minimized = const {},
    bool cameraEnabled = false,
  }) => VoiceCallState(
    roomId: roomId,
    status: VoiceConnectionStatus.connected,
    participants: const [alice],
    videoStreams: streams,
    watchedStreamIds: watched,
    minimizedStreamIds: minimized,
    cameraEnabled: cameraEnabled,
  );

  Future<ProviderContainer> pumpCall(
    WidgetTester tester, {
    required VoiceCallState callState,
    Size size = const Size(1200, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    when(() => controller.state).thenReturn(callState);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWith((ref) => const Stream<int>.empty()),
        voiceControllerProvider.overrideWithValue(controller),
        voiceCallStateProvider.overrideWith((ref) => Stream.value(callState)),
        roomVoiceParticipantsProvider(roomId)
            .overrideWith((ref) => Stream.value(callState.participants)),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        broadcastSettingsProvider.overrideWith(
          () => _FixedBroadcastSettingsNotifier(const BroadcastSettings()),
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(true),
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildAppTheme(AppBuiltinThemes.green.dark),
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: VoiceRoomView(roomId: roomId)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return container;
  }

  group('視聴本数によるレイアウト出し分け', () {
    testWidgets('視聴中 0 本なら選択画面、1 本なら単一ステージと下部ストリップを表示する', (tester) async {
      await pumpCall(tester, callState: joinedState(streams: const [s1, s2]));

      expect(find.byType(StreamSelectorLayout), findsOneWidget);
      expect(find.byType(WatchedStreamsLayout), findsNothing);
      expect(find.byType(VideoStreamTile), findsNWidgets(2));
      expect(find.byType(StreamStageTile), findsNothing);
      expect(find.text('視聴する'), findsNWidgets(2));

      await pumpCall(
        tester,
        callState: joinedState(streams: const [s1, s2], watched: {s1.streamId}),
      );

      expect(find.byType(WatchedStreamsLayout), findsOneWidget);
      expect(find.byType(StreamGridStage), findsNothing);
      expect(find.byType(StreamStageTile), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(StreamStageTile),
          matching: find.byType(ZoomableVideoViewport),
        ),
        findsOneWidget,
      );
      expect(find.byKey(ValueKey('small:${s2.streamId}')), findsOneWidget);
      final l10n = lookupAppLocalizations(const Locale('ja'));
      expect(find.text(l10n.voiceOthersAndParticipants(1, 1)), findsOneWidget);
      expect(find.byType(ParticipantTile), findsOneWidget);
    });

    testWidgets('視聴中 2 本以上は 16:9 のグリッド表示になり、狭い幅では 1 列になる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2],
          watched: {s1.streamId, s2.streamId},
        ),
      );

      expect(find.byType(StreamGridStage), findsOneWidget);
      expect(find.byType(StreamStageTile), findsNWidgets(2));
      expect(find.byType(ZoomableVideoViewport), findsNothing);
      final r1 = tester.getRect(find.byKey(ValueKey(s1.streamId)));
      final r2 = tester.getRect(find.byKey(ValueKey(s2.streamId)));
      expect(r1.top, closeTo(r2.top, 0.01));
      expect(r1.width / r1.height, closeTo(16 / 9, 0.01));

      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2],
          watched: {s1.streamId, s2.streamId},
        ),
        size: const Size(400, 900),
      );

      final narrow1 = tester.getRect(find.byKey(ValueKey(s1.streamId)));
      final narrow2 = tester.getRect(find.byKey(ValueKey(s2.streamId)));
      expect(narrow2.top, greaterThan(narrow1.bottom));
      expect(narrow1.left, closeTo(narrow2.left, 0.01));
      expect(tester.takeException(), isNull);
    });

    testWidgets('視聴中 3 本は上段 2・下段 1 の中央寄せグリッドになる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2, s3],
          watched: {s1.streamId, s2.streamId, s3.streamId},
        ),
      );

      expect(find.byType(StreamGridStage), findsOneWidget);
      expect(find.byType(StreamStageTile), findsNWidgets(3));

      final r1 = tester.getRect(find.byKey(ValueKey(s1.streamId)));
      final r2 = tester.getRect(find.byKey(ValueKey(s2.streamId)));
      final r3 = tester.getRect(find.byKey(ValueKey(s3.streamId)));

      expect(r1.top, closeTo(r2.top, 0.01));
      expect(r3.top, greaterThan(r1.bottom));
      expect(r3.center.dx, closeTo((r1.left + r2.right) / 2, 0.5));
    });

    testWidgets('視聴中 4 本は 2×2 グリッドになる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2, s3, s4],
          watched: {s1.streamId, s2.streamId, s3.streamId, s4.streamId},
        ),
      );

      expect(find.byType(StreamStageTile), findsNWidgets(4));
      final r1 = tester.getRect(find.byKey(ValueKey(s1.streamId)));
      final r2 = tester.getRect(find.byKey(ValueKey(s2.streamId)));
      final r3 = tester.getRect(find.byKey(ValueKey(s3.streamId)));
      final r4 = tester.getRect(find.byKey(ValueKey(s4.streamId)));

      expect(r1.top, closeTo(r2.top, 0.01));
      expect(r3.top, closeTo(r4.top, 0.01));
      expect(r3.top, greaterThan(r1.bottom));
      expect(r1.left, closeTo(r3.left, 0.01));
      expect(r2.left, closeTo(r4.left, 0.01));
    });

    testWidgets('視聴中 5 本は 3 列グリッドになり、最終行が中央寄せになる', (tester) async {
      final streams = [for (var i = 0; i < 5; i++) remoteStream(i)];
      await pumpCall(
        tester,
        callState: joinedState(
          streams: streams,
          watched: {for (final s in streams) s.streamId},
        ),
      );

      expect(find.byType(StreamStageTile), findsNWidgets(5));
      final rects = [
        for (final s in streams)
          tester.getRect(find.byKey(ValueKey(s.streamId))),
      ];
      // 1 行目は 3 本が同じ高さで横に並ぶ。
      expect(rects[0].top, closeTo(rects[1].top, 0.01));
      expect(rects[1].top, closeTo(rects[2].top, 0.01));
      expect(rects[1].left, greaterThan(rects[0].left));
      expect(rects[2].left, greaterThan(rects[1].left));
      // 2 行目は 2 本が中央寄せで並ぶ。
      expect(rects[3].top, closeTo(rects[4].top, 0.01));
      expect(rects[3].top, greaterThan(rects[0].bottom));
      expect(
        (rects[3].left + rects[4].right) / 2,
        closeTo((rects[0].left + rects[2].right) / 2, 0.5),
      );
    });

    testWidgets('中幅（添付1相当: 700px）でも 3 本は縦 1 列に並ぶ', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2, s3],
          watched: {s1.streamId, s2.streamId, s3.streamId},
        ),
        size: const Size(700, 900),
      );

      final r1 = tester.getRect(find.byKey(ValueKey(s1.streamId)));
      final r2 = tester.getRect(find.byKey(ValueKey(s2.streamId)));
      final r3 = tester.getRect(find.byKey(ValueKey(s3.streamId)));
      expect(r2.top, greaterThan(r1.bottom));
      expect(r3.top, greaterThan(r2.bottom));
      expect(r1.left, closeTo(r2.left, 0.01));
      expect(r2.left, closeTo(r3.left, 0.01));
      expect(tester.takeException(), isNull);
    });

    testWidgets('横広（添付2相当: 1656x900）で 3 本視聴時はスクロールなしで全画面が収まる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2, s3],
          watched: {s1.streamId, s2.streamId, s3.streamId},
        ),
        size: const Size(1656, 900),
      );

      final stageRect = tester.getRect(find.byType(StreamGridStage));
      final r1 = tester.getRect(find.byKey(ValueKey(s1.streamId)));
      final r2 = tester.getRect(find.byKey(ValueKey(s2.streamId)));
      final r3 = tester.getRect(find.byKey(ValueKey(s3.streamId)));

      // 上段 2・下段 1（中央寄せ）で、全タイルがステージ領域内に収まる。
      expect(r1.top, closeTo(r2.top, 0.01));
      expect(r3.top, greaterThan(r1.bottom));
      expect(r3.center.dx, closeTo((r1.left + r2.right) / 2, 0.5));
      expect(r1.top, greaterThanOrEqualTo(stageRect.top - 0.5));
      expect(r3.bottom, lessThanOrEqualTo(stageRect.bottom + 0.5));

      final scrollView = tester.widget<SingleChildScrollView>(
        find.descendant(
          of: find.byType(StreamGridStage),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(scrollView, isNotNull);
      final scrollableState = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(StreamGridStage),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollableState.position.maxScrollExtent, closeTo(0.0, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('グリッドが縦に収まらない場合はスクロールして最後のタイルを表示できる', (tester) async {
      final streams = [for (var i = 0; i < 10; i++) remoteStream(i)];
      await pumpCall(
        tester,
        callState: joinedState(
          streams: streams,
          watched: {for (final s in streams) s.streamId},
        ),
        size: const Size(800, 600),
      );

      expect(find.byType(StreamStageTile), findsNWidgets(10));
      expect(tester.takeException(), isNull);

      final scrollView = find.descendant(
        of: find.byType(StreamGridStage),
        matching: find.byType(SingleChildScrollView),
      );
      expect(scrollView, findsOneWidget);
      final lastTile = find.byKey(ValueKey(streams.last.streamId));
      expect(lastTile.hitTestable(), findsNothing);

      await tester.ensureVisible(lastTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(lastTile.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('配信数が多い場合は下限 200px で縦スクロールして最後のタイルを表示できる', (tester) async {
      final streams = [for (var i = 0; i < 31; i++) remoteStream(i)];
      await pumpCall(
        tester,
        callState: joinedState(
          streams: streams,
          watched: {for (final s in streams) s.streamId},
        ),
        size: const Size(1656, 700),
      );

      final firstRect = tester.getRect(
        find.byKey(ValueKey(streams.first.streamId)),
      );
      expect(firstRect.width, closeTo(kStreamGridFitMinTileWidth, 0.5));

      final scrollableState = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(StreamGridStage),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollableState.position.maxScrollExtent, greaterThan(0));

      final lastTile = find.byKey(ValueKey(streams.last.streamId));
      await tester.ensureVisible(lastTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(lastTile.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('下部ストリップとタイル操作', () {
    testWidgets('未視聴プレースホルダをタップすると watchStream が呼ばれる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(streams: const [s1, s2], watched: {s1.streamId}),
      );

      await tester.tap(find.byKey(ValueKey('small:${s2.streamId}')));
      await tester.pump();

      verify(() => controller.watchStream(s2.streamId)).called(1);
    });

    testWidgets('リモートタイルの × で unwatchStream が呼ばれる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2],
          watched: {s1.streamId, s2.streamId},
        ),
      );

      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey(s1.streamId)),
          matching: find.byType(StreamStopWatchingButton),
        ),
      );
      await tester.pump();

      verify(() => controller.unwatchStream(s1.streamId)).called(1);
    });

    testWidgets('ローカル配信タイルの × は配信停止（カメラ OFF）になる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [localCamera],
          watched: {localCamera.streamId},
          cameraEnabled: true,
        ),
      );

      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey(localCamera.streamId)),
          matching: find.byType(StreamStopWatchingButton),
        ),
      );
      await tester.pump();

      verify(() => controller.setCameraEnabled(false)).called(1);
      verifyNever(() => controller.unwatchStream(any()));
    });

    testWidgets('グリッドタイルに音声ミュートボタンを出さず、カメラ切替ボタンが動作する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, localCamera],
          watched: {s1.streamId, localCamera.streamId},
          cameraEnabled: true,
        ),
      );

      expect(find.byType(StreamGridStage), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(StreamStageTile),
          matching: find.byType(StreamAudioMuteButton),
        ),
        findsNothing,
      );

      final switchButton = find.descendant(
        of: find.byKey(ValueKey(localCamera.streamId)),
        matching: find.byType(StreamCameraSwitchButton),
      );
      expect(switchButton, findsOneWidget);
      await tester.tap(switchButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('切り替える'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      verify(() => controller.switchCamera()).called(1);
    });

    testWidgets('ステージタイルの最小化ボタンで minimizeStream が呼ばれる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(streams: const [s1, s2], watched: {s1.streamId}),
      );

      final minimizeButton = find.descendant(
        of: find.byType(StreamStageTile),
        matching: find.byType(StreamMinimizeButton),
      );
      expect(minimizeButton, findsOneWidget);

      await tester.tap(minimizeButton);
      await tester.pump();

      verify(() => controller.minimizeStream(s1.streamId)).called(1);
    });

    testWidgets('グリッドタイルはシングルクリックで何もせず、ダブルクリックでフルスクリーンを開く', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2],
          watched: {s1.streamId, s2.streamId},
        ),
      );

      final tile = find.byKey(ValueKey(s1.streamId));
      final center = tester.getCenter(tile);
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(FullscreenVideoView), findsNothing);
      verifyNever(() => controller.watchStream(any()));
      verifyNever(() => controller.unwatchStream(any()));

      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(FullscreenVideoView), findsOneWidget);
      verify(() => controller.watchStream(s1.streamId)).called(1);
    });

    testWidgets('グリッドタイルのフルスクリーンボタンでフルスクリーンを開く', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2],
          watched: {s1.streamId, s2.streamId},
        ),
      );

      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey(s2.streamId)),
          matching: find.byType(StreamFullscreenButton),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(FullscreenVideoView), findsOneWidget);
      verify(() => controller.watchStream(s2.streamId)).called(1);
    });

    testWidgets('グリッドタイルの長押しで音量メニューが開く', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2],
          watched: {s1.streamId, s2.streamId},
        ),
      );

      await tester.longPressAt(
        tester.getCenter(find.byKey(ValueKey(s1.streamId))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final l10n = lookupAppLocalizations(const Locale('ja'));
      expect(find.text(l10n.voiceStreamVolume('Alice')), findsOneWidget);

      // 右上のミュートボタンを廃止しても、音量メニューからミュートできる。
      await tester.tap(find.text(l10n.voiceStreamAudioMute));
      await tester.pump();
      verify(() => controller.setStreamAudioMuted(s1.streamId, true)).called(1);
    });

    testWidgets('狭い幅でローカルカメラをズームしてもステージタイルがオーバーフローしない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [localCamera],
          watched: {localCamera.streamId},
          cameraEnabled: true,
        ),
        size: const Size(320, 700),
      );

      final viewport = find.byType(ZoomableVideoViewport);
      expect(viewport, findsOneWidget);
      final rect = tester.getRect(viewport);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(rect.center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
      await tester.pump();

      expect(find.text('1.2x'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('配信の最小化', () {
    testWidgets('最小化した配信はメインに出さず、下部ストリップにライブ小画面で表示する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2],
          watched: {s1.streamId, s2.streamId},
          minimized: {s1.streamId},
        ),
      );

      expect(find.byType(StreamStageTile), findsOneWidget);
      expect(
        tester.widget<StreamStageTile>(find.byType(StreamStageTile)).stream,
        s2,
      );
      expect(find.byKey(ValueKey(s1.streamId)), findsNothing);

      final minimizedTile = find.byKey(ValueKey('minimized:${s1.streamId}'));
      expect(minimizedTile, findsOneWidget);
      final tileWidget = tester.widget<VideoStreamTile>(minimizedTile);
      expect(tileWidget.videoBuilder, isNotNull);
      expect(
        find.descendant(of: minimizedTile, matching: find.text('視聴する')),
        findsNothing,
      );

      final l10n = lookupAppLocalizations(const Locale('ja'));
      expect(find.text(l10n.voiceOthersAndParticipants(1, 1)), findsOneWidget);

      await tester.tap(minimizedTile);
      await tester.pump();
      verify(() => controller.watchStream(s1.streamId)).called(1);

      await tester.tap(
        find.descendant(
          of: minimizedTile,
          matching: find.byType(StreamStopWatchingButton),
        ),
      );
      await tester.pump();
      verify(() => controller.unwatchStream(s1.streamId)).called(1);
    });

    testWidgets('メイン・最小化・未視聴が混在する場合はそれぞれ表示する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1, s2, s3],
          watched: {s1.streamId, s2.streamId},
          minimized: {s2.streamId},
        ),
      );

      expect(find.byType(StreamStageTile), findsOneWidget);
      expect(
        tester.widget<StreamStageTile>(find.byType(StreamStageTile)).stream,
        s1,
      );

      final minimizedTile = find.byKey(ValueKey('minimized:${s2.streamId}'));
      expect(minimizedTile, findsOneWidget);
      expect(
        tester.widget<VideoStreamTile>(minimizedTile).videoBuilder,
        isNotNull,
      );

      final otherTile = find.byKey(ValueKey('small:${s3.streamId}'));
      expect(otherTile, findsOneWidget);
      expect(
        find.descendant(of: otherTile, matching: find.text('視聴する')),
        findsOneWidget,
      );

      final l10n = lookupAppLocalizations(const Locale('ja'));
      expect(find.text(l10n.voiceOthersAndParticipants(2, 1)), findsOneWidget);
    });

    testWidgets('全視聴配信が最小化されているときはメインに参加者グリッドを表示する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [s1],
          watched: {s1.streamId},
          minimized: {s1.streamId},
        ),
      );

      expect(find.byType(WatchedStreamsLayout), findsOneWidget);
      expect(find.byType(StreamSelectorLayout), findsNothing);
      expect(find.byType(StreamStageTile), findsNothing);
      expect(find.byType(ParticipantGrid), findsOneWidget);
      expect(find.byKey(ValueKey('strip:${alice.key}')), findsOneWidget);
      expect(find.byKey(ValueKey('minimized:${s1.streamId}')), findsOneWidget);

      final l10n = lookupAppLocalizations(const Locale('ja'));
      expect(find.text(l10n.voiceOthersAndParticipants(1, 1)), findsOneWidget);
    });

    testWidgets('ローカル配信を最小化した小画面の × は配信停止になる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          streams: const [localCamera],
          watched: {localCamera.streamId},
          minimized: {localCamera.streamId},
          cameraEnabled: true,
        ),
      );

      final minimizedTile = find.byKey(
        ValueKey('minimized:${localCamera.streamId}'),
      );
      expect(minimizedTile, findsOneWidget);

      await tester.tap(
        find.descendant(
          of: minimizedTile,
          matching: find.byType(StreamStopWatchingButton),
        ),
      );
      await tester.pump();

      verify(() => controller.setCameraEnabled(false)).called(1);
      verifyNever(() => controller.unwatchStream(any()));
    });
  });
}
