// 動画配信のフルスクリーン表示（終了操作・ルートの開閉）のウィジェットテスト。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/voice/ui/fullscreen_video_view.dart';
import 'package:sardry/features/voice/ui/zoomable_video_viewport.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sardry/platform/video_fullscreen.dart';

const _stream = VoiceVideoStream(
  streamId: '@alice:example.org|DEV1|screenShare',
  userId: '@alice:example.org',
  deviceId: 'DEV1',
  displayName: 'Alice',
  source: VoiceVideoSource.screenShare,
  hasAudio: true,
);

const _localCameraStream = VoiceVideoStream(
  streamId: '@me:example.org|DEV0|camera',
  userId: '@me:example.org',
  deviceId: 'DEV0',
  displayName: '自分',
  source: VoiceVideoSource.camera,
  isLocal: true,
  cameraFacing: VoiceCameraFacing.back,
);

Widget _buildView({required VoidCallback onExit}) => MaterialApp(
  locale: const Locale('ja'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: FullscreenVideoView(
    stream: _stream,
    video: const ColoredBox(color: Colors.black),
    hasAudio: true,
    isAudioMuted: false,
    onToggleAudioMute: () {},
    onOpenAudioMenu: (_) {},
    onExit: onExit,
  ),
);

class _FakeDb extends Fake implements DatabaseApi {}

class _FakeFullscreenSession extends VideoFullscreenSession {
  _FakeFullscreenSession(this.onRestore);

  final VoidCallback onRestore;

  @override
  Future<void> restore() async => onRestore();
}

Widget _buildOpenApp({
  required VoiceController controller,
  required Stream<VoiceCallState> states,
  required void Function(BuildContext context) onOpen,
}) => ProviderScope(
  overrides: [
    voiceControllerProvider.overrideWithValue(controller),
    voiceCallStateProvider.overrideWith((ref) => states),
  ],
  child: MaterialApp(
    locale: const Locale('ja'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) => Column(
          children: [
            const Text('home'),
            TextButton(
              onPressed: () => onOpen(context),
              child: const Text('open'),
            ),
          ],
        ),
      ),
    ),
  ),
);

void main() {
  group('FullscreenVideoView', () {
    testWidgets('fullscreen_exit ボタンで onExit が呼ばれる', (tester) async {
      var exits = 0;
      await tester.pumpWidget(_buildView(onExit: () => exits++));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
      await tester.tap(find.byIcon(Icons.fullscreen_exit));
      await tester.pump();

      expect(exits, 1);
    });

    testWidgets('Esc で onExit が呼ばれる', (tester) async {
      var exits = 0;
      await tester.pumpWidget(_buildView(onExit: () => exits++));
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(exits, 1);
    });

    testWidgets('動画領域のダブルタップで onExit が呼ばれる', (tester) async {
      var exits = 0;
      await tester.pumpWidget(_buildView(onExit: () => exits++));
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byType(ZoomableVideoViewport));
      await tester.tapAt(rect.center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(rect.center);
      await tester.pumpAndSettle();

      expect(exits, 1);
    });
  });

  group('FullscreenVideoPage 音量メニュー', () {
    Future<void> openPage(WidgetTester tester, VoiceVideoStream stream) async {
      final controller = VoiceController(
        Client(
          'sardry_fullscreen_menu_${stream.streamId.hashCode}',
          database: _FakeDb(),
        ),
      );
      addTearDown(controller.dispose);
      const roomId = '!room:example.org';
      final call = VoiceCallState(
        roomId: roomId,
        status: VoiceConnectionStatus.connected,
        videoStreams: [stream],
      );

      await tester.pumpWidget(
        _buildOpenApp(
          controller: controller,
          states: Stream.value(call),
          onOpen: (context) => unawaited(
            openFullscreenVideo(
              context,
              roomId: roomId,
              streamId: stream.streamId,
              enterFullscreen: () async => _FakeFullscreenSession(() {}),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(FullscreenVideoView), findsOneWidget);
    }

    testWidgets('ローカル配信では長押ししても音量メニューを開かない', (tester) async {
      final l10n = lookupAppLocalizations(const Locale('ja'));
      await openPage(tester, _localCameraStream);

      await tester.longPress(find.byType(ZoomableVideoViewport));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceStreamVolume('自分')), findsNothing);
      expect(find.byType(FullscreenVideoView), findsOneWidget);
    });

    testWidgets('リモート配信では長押しで音量メニューを開く', (tester) async {
      final l10n = lookupAppLocalizations(const Locale('ja'));
      await openPage(tester, _stream);

      await tester.longPress(find.byType(ZoomableVideoViewport));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceStreamVolume('Alice')), findsOneWidget);
    });
  });

  group('openFullscreenVideo', () {
    testWidgets('フルスクリーンルートを開き、終了ボタンで閉じてウィンドウ状態を戻す', (tester) async {
      final controller = VoiceController(
        Client('sardry_fullscreen_test', database: _FakeDb()),
      );
      addTearDown(controller.dispose);

      var restores = 0;
      const roomId = '!room:example.org';
      const call = VoiceCallState(
        roomId: roomId,
        status: VoiceConnectionStatus.connected,
        videoStreams: [_stream],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            voiceControllerProvider.overrideWithValue(controller),
            voiceCallStateProvider.overrideWith((ref) => Stream.value(call)),
          ],
          child: MaterialApp(
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => unawaited(
                    openFullscreenVideo(
                      context,
                      roomId: roomId,
                      streamId: _stream.streamId,
                      enterFullscreen: () async =>
                          _FakeFullscreenSession(() => restores++),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(FullscreenVideoView), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.fullscreen_exit));
      await tester.pumpAndSettle();

      expect(find.byType(FullscreenVideoView), findsNothing);
      expect(restores, 1);
    });

    testWidgets('対象の配信が終了したら自動で閉じる', (tester) async {
      final controller = VoiceController(
        Client('sardry_fullscreen_auto_close', database: _FakeDb()),
      );
      addTearDown(controller.dispose);
      final calls = StreamController<VoiceCallState>();
      addTearDown(calls.close);

      var restores = 0;
      const roomId = '!room:example.org';
      const call = VoiceCallState(
        roomId: roomId,
        status: VoiceConnectionStatus.connected,
        videoStreams: [_stream],
      );
      calls.add(call);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            voiceControllerProvider.overrideWithValue(controller),
            voiceCallStateProvider.overrideWith((ref) => calls.stream),
          ],
          child: MaterialApp(
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => unawaited(
                    openFullscreenVideo(
                      context,
                      roomId: roomId,
                      streamId: _stream.streamId,
                      enterFullscreen: () async =>
                          _FakeFullscreenSession(() => restores++),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(FullscreenVideoView), findsOneWidget);

      // 配信者が配信を止めた（videoStreams から消えた）。
      calls.add(call.copyWith(videoStreams: const []));
      await tester.pumpAndSettle();

      expect(find.byType(FullscreenVideoView), findsNothing);
      expect(restores, 1);
    });

    testWidgets('通話から退出したら自動で閉じる', (tester) async {
      final controller = VoiceController(
        Client('sardry_fullscreen_call_end', database: _FakeDb()),
      );
      addTearDown(controller.dispose);
      final calls = StreamController<VoiceCallState>();
      addTearDown(calls.close);

      var restores = 0;
      const roomId = '!room:example.org';
      const call = VoiceCallState(
        roomId: roomId,
        status: VoiceConnectionStatus.connected,
        videoStreams: [_stream],
      );
      calls.add(call);

      await tester.pumpWidget(
        _buildOpenApp(
          controller: controller,
          states: calls.stream,
          onOpen: (context) => unawaited(
            openFullscreenVideo(
              context,
              roomId: roomId,
              streamId: _stream.streamId,
              enterFullscreen: () async =>
                  _FakeFullscreenSession(() => restores++),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(FullscreenVideoView), findsOneWidget);

      calls.add(call.copyWith(status: VoiceConnectionStatus.disconnected));
      await tester.pumpAndSettle();

      expect(find.byType(FullscreenVideoView), findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect(restores, 1);
    });

    testWidgets('別ルームへ移動したら自動で閉じる', (tester) async {
      final controller = VoiceController(
        Client('sardry_fullscreen_room_change', database: _FakeDb()),
      );
      addTearDown(controller.dispose);
      final calls = StreamController<VoiceCallState>();
      addTearDown(calls.close);

      var restores = 0;
      const roomId = '!room:example.org';
      const call = VoiceCallState(
        roomId: roomId,
        status: VoiceConnectionStatus.connected,
        videoStreams: [_stream],
      );
      calls.add(call);

      await tester.pumpWidget(
        _buildOpenApp(
          controller: controller,
          states: calls.stream,
          onOpen: (context) => unawaited(
            openFullscreenVideo(
              context,
              roomId: roomId,
              streamId: _stream.streamId,
              enterFullscreen: () async =>
                  _FakeFullscreenSession(() => restores++),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(FullscreenVideoView), findsOneWidget);

      calls.add(call.copyWith(roomId: '!other:example.org'));
      await tester.pumpAndSettle();

      expect(find.byType(FullscreenVideoView), findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect(restores, 1);
    });

    testWidgets('戻る操作の途中で配信が終了しても下のルートを閉じない', (tester) async {
      final controller = VoiceController(
        Client('sardry_fullscreen_pop_race', database: _FakeDb()),
      );
      addTearDown(controller.dispose);
      final calls = StreamController<VoiceCallState>();
      addTearDown(calls.close);

      var restores = 0;
      const roomId = '!room:example.org';
      const call = VoiceCallState(
        roomId: roomId,
        status: VoiceConnectionStatus.connected,
        videoStreams: [_stream],
      );
      calls.add(call);

      await tester.pumpWidget(
        _buildOpenApp(
          controller: controller,
          states: calls.stream,
          onOpen: (context) => unawaited(
            openFullscreenVideo(
              context,
              roomId: roomId,
              streamId: _stream.streamId,
              enterFullscreen: () async =>
                  _FakeFullscreenSession(() => restores++),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(FullscreenVideoView), findsOneWidget);

      // Android の戻る操作などで pop を開始した直後に配信が終了する。
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 50));
      calls.add(call.copyWith(videoStreams: const []));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(FullscreenVideoView), findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect(restores, 1);
    });

    testWidgets('読み込み中でも終了ボタンで閉じられる', (tester) async {
      final controller = VoiceController(
        Client('sardry_fullscreen_loading', database: _FakeDb()),
      );
      addTearDown(controller.dispose);
      final calls = StreamController<VoiceCallState>();
      addTearDown(calls.close);

      var restores = 0;
      const roomId = '!room:example.org';

      await tester.pumpWidget(
        _buildOpenApp(
          controller: controller,
          states: calls.stream,
          onOpen: (context) => unawaited(
            openFullscreenVideo(
              context,
              roomId: roomId,
              streamId: _stream.streamId,
              enterFullscreen: () async =>
                  _FakeFullscreenSession(() => restores++),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(FullscreenVideoView), findsNothing);
      expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);

      await tester.tap(find.byIcon(Icons.fullscreen_exit));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('home'), findsOneWidget);
      expect(restores, 1);
    });
  });

  group('フルスクリーンの背景色', () {
    Widget buildView(AppPalette palette) => MaterialApp(
      theme: buildAppTheme(palette),
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: FullscreenVideoView(
        stream: _stream,
        video: const ColoredBox(color: Colors.blue),
        hasAudio: true,
        isAudioMuted: false,
        onToggleAudioMute: () {},
        onOpenAudioMenu: (_) {},
        onExit: () {},
      ),
    );

    Finder findViewportBackground() => find.ancestor(
      of: find.byType(InteractiveViewer),
      matching: find.descendant(
        of: find.byType(ZoomableVideoViewport),
        matching: find.byType(ColoredBox),
      ),
    );

    testWidgets('ライト・ダークテーマのどちらでもビューポートの背景は黒になる', (tester) async {
      for (final palette in [
        AppBuiltinThemes.green.light,
        AppBuiltinThemes.green.dark,
      ]) {
        await tester.pumpWidget(buildView(palette));
        await tester.pumpAndSettle();

        final coloredBox = tester.widget<ColoredBox>(findViewportBackground());
        expect(coloredBox.color, Colors.black);
      }
    });

    testWidgets('読み込み待機中・トラック未到着時のスピナーは白 70% で背景は黒になる', (tester) async {
      const roomId = '!room:example.org';
      final waitingController = VoiceController(
        Client('sardry_fullscreen_waiting_spinner', database: _FakeDb()),
      );
      addTearDown(waitingController.dispose);
      final calls = StreamController<VoiceCallState>();
      addTearDown(calls.close);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            voiceControllerProvider.overrideWithValue(waitingController),
            voiceCallStateProvider.overrideWith((ref) => calls.stream),
          ],
          child: MaterialApp(
            theme: buildAppTheme(AppBuiltinThemes.green.dark),
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FullscreenVideoPage(
              roomId: roomId,
              streamId: _stream.streamId,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(FullscreenVideoView), findsNothing);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .color,
        Colors.white70,
      );
      expect(
        find.descendant(
          of: find.byType(FullscreenVideoPage),
          matching: find.byWidgetPredicate(
            (widget) => widget is Material && widget.color == Colors.black,
          ),
        ),
        findsOneWidget,
      );

      final arrivedController = VoiceController(
        Client('sardry_fullscreen_light_spinner', database: _FakeDb()),
      );
      addTearDown(arrivedController.dispose);
      const call = VoiceCallState(
        roomId: roomId,
        status: VoiceConnectionStatus.connected,
        videoStreams: [_stream],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            voiceControllerProvider.overrideWithValue(arrivedController),
            voiceCallStateProvider.overrideWith((ref) => Stream.value(call)),
          ],
          child: MaterialApp(
            theme: buildAppTheme(AppBuiltinThemes.green.light),
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FullscreenVideoPage(
              roomId: roomId,
              streamId: _stream.streamId,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(FullscreenVideoView), findsOneWidget);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .color,
        Colors.white70,
      );
    });
  });
}
