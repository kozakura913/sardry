// ビデオ配信視聴機能（ホイール部分ズーム・配信カード・モデル）の単体／ウィジェットテスト。

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/voice/ui/video_stream_tile.dart';
import 'package:sardry/features/voice/ui/zoomable_video_viewport.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

void main() {
  group('computeWheelZoomMatrix', () {
    const viewport = Size(800, 450);

    test('カーソル位置を不動点として拡大・縮小する', () {
      const focal = Offset(600, 300);
      final zoomed = computeWheelZoomMatrix(
        current: Matrix4.identity(),
        focalPoint: focal,
        viewportSize: viewport,
        scaleFactor: 2.0,
      );
      expect(zoomed.getMaxScaleOnAxis(), closeTo(2.0, 1e-6));
      // 等倍の (600, 300) が拡大後も画面上の (600, 300) にあること。
      final tx = zoomed.storage[12];
      final ty = zoomed.storage[13];
      expect(600 * 2.0 + tx, closeTo(600.0, 1e-6));
      expect(300 * 2.0 + ty, closeTo(300.0, 1e-6));

      // 等倍に戻すと単位行列になること。
      final back = computeWheelZoomMatrix(
        current: zoomed,
        focalPoint: focal,
        viewportSize: viewport,
        scaleFactor: 0.5,
      );
      expect(back.isIdentity(), isTrue);
    });

    test('倍率は最小 1.0〜最大 6.0 にクランプされ、平行移動もビューポート内に収まる', () {
      final over = computeWheelZoomMatrix(
        current: Matrix4.identity(),
        focalPoint: const Offset(0, 0),
        viewportSize: viewport,
        scaleFactor: 20.0,
      );
      expect(over.getMaxScaleOnAxis(), closeTo(kMaxVideoZoom, 1e-6));
      expect(over.storage[12], 0.0);
      expect(over.storage[13], 0.0);

      final bottomRight = computeWheelZoomMatrix(
        current: Matrix4.identity(),
        focalPoint: const Offset(800, 450),
        viewportSize: viewport,
        scaleFactor: 3.0,
      );
      expect(bottomRight.storage[12], closeTo(-1600.0, 1e-6));
      expect(bottomRight.storage[13], closeTo(-900.0, 1e-6));

      final under = computeWheelZoomMatrix(
        current: Matrix4.identity(),
        focalPoint: const Offset(400, 225),
        viewportSize: viewport,
        scaleFactor: 0.2,
      );
      expect(under.isIdentity(), isTrue);
    });

    test('不正な scaleFactor（0 以下・NaN）は現在の行列を維持する', () {
      final base = computeWheelZoomMatrix(
        current: Matrix4.identity(),
        focalPoint: const Offset(400, 225),
        viewportSize: viewport,
        scaleFactor: 2.0,
      );
      expect(
        computeWheelZoomMatrix(
          current: base,
          focalPoint: const Offset(400, 225),
          viewportSize: viewport,
          scaleFactor: 0,
        ),
        base,
      );
      expect(
        computeWheelZoomMatrix(
          current: base,
          focalPoint: const Offset(400, 225),
          viewportSize: viewport,
          scaleFactor: double.nan,
        ),
        base,
      );
    });
  });

  group('ZoomableVideoViewport', () {
    testWidgets(
      'マウスホイールで kWheelZoomStep 倍にカーソル基準ズームし、親 setState 込みの配信切替でも例外が出ない',
      (tester) async {
        final key = GlobalKey<ZoomableVideoViewportState>();
        var reportedZoom = 1.0;
        var streamKey = 'stream-a';

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 600,
                  height: 360,
                  child: StatefulBuilder(
                    builder: (context, setState) => Column(
                      children: [
                        Text('zoom:${reportedZoom.toStringAsFixed(2)}'),
                        Expanded(
                          child: ZoomableVideoViewport(
                            key: key,
                            streamKey: streamKey,
                            onZoomChanged: (z) =>
                                setState(() => reportedZoom = z),
                            child: const ColoredBox(color: Colors.black),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            streamKey = 'stream-b';
                            reportedZoom = kMinVideoZoom;
                          }),
                          child: const Text('switch'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final rect = tester.getRect(find.byType(ZoomableVideoViewport));
        // 左上寄りの位置で 1 ノッチ (-100) 拡大 → InteractiveViewer に横取りされず
        // 正確に kWheelZoomStep (1.18x) になることを検証。
        final focalGlobal = Offset(rect.left + 150, rect.top + 90);
        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(focalGlobal));
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
        await tester.pump();

        expect(key.currentState!.scale, closeTo(kWheelZoomStep, 1e-3));
        expect(reportedZoom, closeTo(kWheelZoomStep, 1e-3));
        // カーソル位置 (150, 90) が不動点になっていること。
        final m = key.currentState!.matrix;
        expect(150 * kWheelZoomStep + m.storage[12], closeTo(150.0, 1.0));
        expect(90 * kWheelZoomStep + m.storage[13], closeTo(90.0, 1.0));

        // ダブルタップでリセット
        await tester.tapAt(rect.center);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(rect.center);
        await tester.pumpAndSettle();
        expect(key.currentState!.scale, closeTo(1.0, 1e-3));
        expect(reportedZoom, closeTo(1.0, 1e-3));

        // 再度拡大してから streamKey を変更しても build 中の setState 例外が起きずリセットされる
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, -200)));
        await tester.pump();
        expect(key.currentState!.scale, greaterThan(1.3));

        await tester.tap(find.text('switch'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(key.currentState!.scale, closeTo(1.0, 1e-3));
      },
    );

    testWidgets('拡大後にビューポートが縮小されると平行移動が新しい境界内に再クランプされる', (tester) async {
      final key = GlobalKey<ZoomableVideoViewportState>();
      var width = 600.0;
      var height = 360.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: StatefulBuilder(
                builder: (context, setState) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: width,
                      height: height,
                      child: ZoomableVideoViewport(
                        key: key,
                        child: const ColoredBox(color: Colors.black),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        width = 300;
                        height = 180;
                      }),
                      child: const Text('shrink'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final rect = tester.getRect(find.byType(ZoomableVideoViewport));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      // 右下付近で大きく拡大して tx/ty を大きく負にする
      await tester.sendEventToBinding(
        pointer.hover(Offset(rect.right - 10, rect.bottom - 10)),
      );
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -300)));
      await tester.pump();
      final scaleBefore = key.currentState!.scale;
      expect(scaleBefore, greaterThan(1.5));

      await tester.tap(find.text('shrink'));
      await tester.pumpAndSettle();

      final m = key.currentState!.matrix;
      final minTx = 300.0 * (1.0 - scaleBefore);
      final minTy = 180.0 * (1.0 - scaleBefore);
      expect(m.storage[12], greaterThanOrEqualTo(minTx - 1e-3));
      expect(m.storage[13], greaterThanOrEqualTo(minTy - 1e-3));
    });

    testWidgets('等倍時のダブルタップで onDoubleTap が 1 回だけ呼ばれる', (tester) async {
      var doubleTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 360,
              child: ZoomableVideoViewport(
                onDoubleTap: () => doubleTaps++,
                child: const ColoredBox(color: Colors.black),
              ),
            ),
          ),
        ),
      );

      final rect = tester.getRect(find.byType(ZoomableVideoViewport));
      await tester.tapAt(rect.center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(rect.center);
      await tester.pumpAndSettle();

      expect(doubleTaps, 1);
    });

    testWidgets('マウスのダブルクリックでも onDoubleTap が呼ばれる', (tester) async {
      var doubleTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 360,
              child: ZoomableVideoViewport(
                onDoubleTap: () => doubleTaps++,
                child: const ColoredBox(color: Colors.black),
              ),
            ),
          ),
        ),
      );

      final rect = tester.getRect(find.byType(ZoomableVideoViewport));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(rect.center));
      await tester.sendEventToBinding(
        pointer.down(rect.center, buttons: kPrimaryMouseButton),
      );
      await tester.sendEventToBinding(pointer.up());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.sendEventToBinding(
        pointer.down(rect.center, buttons: kPrimaryMouseButton),
      );
      await tester.sendEventToBinding(pointer.up());
      await tester.pumpAndSettle();

      expect(doubleTaps, 1);
    });

    testWidgets('ズーム中のダブルタップは等倍に戻し、onDoubleTap は呼ばない', (tester) async {
      final key = GlobalKey<ZoomableVideoViewportState>();
      var doubleTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 360,
              child: ZoomableVideoViewport(
                key: key,
                onDoubleTap: () => doubleTaps++,
                child: const ColoredBox(color: Colors.black),
              ),
            ),
          ),
        ),
      );

      final rect = tester.getRect(find.byType(ZoomableVideoViewport));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(rect.center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
      await tester.pump();
      expect(key.currentState!.scale, greaterThan(kMinVideoZoom + 0.01));

      await tester.tapAt(rect.center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(rect.center);
      await tester.pumpAndSettle();

      expect(key.currentState!.scale, closeTo(kMinVideoZoom, 1e-3));
      expect(doubleTaps, 0);
    });

    Future<ColoredBox> pumpDefaultBackground(
      WidgetTester tester,
      AppPalette palette,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(palette),
          home: const Scaffold(
            body: SizedBox(
              width: 600,
              height: 360,
              child: ZoomableVideoViewport(child: SizedBox.expand()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      return tester.widget<ColoredBox>(
        find.descendant(
          of: find.byType(ZoomableVideoViewport),
          matching: find.byType(ColoredBox),
        ),
      );
    }

    testWidgets('backgroundColor は既定でテーマの background を使い、指定時はその色を使う', (
      tester,
    ) async {
      for (final palette in [
        AppBuiltinThemes.green.light,
        AppBuiltinThemes.green.dark,
      ]) {
        final coloredBox = await pumpDefaultBackground(tester, palette);
        expect(coloredBox.color, palette.background);
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(AppBuiltinThemes.green.light),
          home: const Scaffold(
            body: SizedBox(
              width: 600,
              height: 360,
              child: ZoomableVideoViewport(
                backgroundColor: Colors.black,
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      );

      final coloredBox = tester.widget<ColoredBox>(
        find.descendant(
          of: find.byType(ZoomableVideoViewport),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(coloredBox.color, Colors.black);
    });
  });

  group('VideoStreamTile', () {
    testWidgets('配信音声ミュートボタンを表示し、カード全体のタップで選択できる', (tester) async {
      var selected = 0;
      var mutedToggled = 0;

      const screenWithAudio = VoiceVideoStream(
        streamId: '@alice:example.org|DEV1|screenShare',
        userId: '@alice:example.org',
        deviceId: 'DEV1',
        displayName: 'Alice',
        source: VoiceVideoSource.screenShare,
        hasAudio: true,
        isAudioMuted: false,
      );
      const cameraNoAudio = VoiceVideoStream(
        streamId: '@bob:example.org|DEV2|camera',
        userId: '@bob:example.org',
        deviceId: 'DEV2',
        displayName: 'Bob',
        source: VoiceVideoSource.camera,
        hasAudio: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 260,
                  height: 160,
                  child: VideoStreamTile(
                    stream: screenWithAudio,
                    videoBuilder: (_) => const ColoredBox(color: Colors.blue),
                    onSelect: () => selected++,
                    onToggleAudioMute: () => mutedToggled++,
                  ),
                ),
                SizedBox(
                  width: 260,
                  height: 160,
                  child: VideoStreamTile(
                    stream: cameraNoAudio,
                    videoBuilder: (_) => const ColoredBox(color: Colors.green),
                    onSelect: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('画面共有'), findsOneWidget);
      expect(find.text('カメラ'), findsOneWidget);
      expect(find.text('視聴する'), findsNothing);
      expect(find.byType(StreamAudioMuteButton), findsOneWidget);
      expect(find.byType(StreamFullscreenButton), findsNothing);

      await tester.tap(find.byType(StreamAudioMuteButton));
      await tester.pump();
      expect(mutedToggled, 1);
      expect(selected, 0);

      // 「視聴する」ピルを廃止してもカード全体のタップで選択できる。
      await tester.tap(find.text('Alice'));
      await tester.pump();
      expect(selected, 1);
    });

    testWidgets('onFullscreen を渡すと音声なしの配信でもフルスクリーンボタンが表示され、選択は呼ばれない', (
      tester,
    ) async {
      var fullscreenTaps = 0;
      var selected = 0;

      const cameraNoAudio = VoiceVideoStream(
        streamId: '@bob:example.org|DEV2|camera',
        userId: '@bob:example.org',
        deviceId: 'DEV2',
        displayName: 'Bob',
        source: VoiceVideoSource.camera,
        hasAudio: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 260,
              height: 160,
              child: VideoStreamTile(
                stream: cameraNoAudio,
                videoBuilder: (_) => const ColoredBox(color: Colors.green),
                onSelect: () => selected++,
                onFullscreen: () => fullscreenTaps++,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(StreamFullscreenButton), findsOneWidget);
      expect(find.byType(StreamAudioMuteButton), findsNothing);

      await tester.tap(find.byType(StreamFullscreenButton));
      await tester.pump();
      expect(fullscreenTaps, 1);
      expect(selected, 0);
    });

    testWidgets('右クリックで配信音量ポップオーバーが開き、音量変更・100% リセット・ミュート・フルスクリーンができる', (
      tester,
    ) async {
      double? lastVolume;
      bool? lastMuted;
      bool? lastFullscreen;

      const screenWithAudio = VoiceVideoStream(
        streamId: '@alice:example.org|DEV1|screenShare',
        userId: '@alice:example.org',
        deviceId: 'DEV1',
        displayName: 'Alice',
        source: VoiceVideoSource.screenShare,
        hasAudio: true,
        audioVolume: 1.5,
      );
      const cameraNoAudio = VoiceVideoStream(
        streamId: '@bob:example.org|DEV2|camera',
        userId: '@bob:example.org',
        deviceId: 'DEV2',
        displayName: 'Bob',
        source: VoiceVideoSource.camera,
        hasAudio: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Row(
                children: [
                  SizedBox(
                    width: 260,
                    height: 160,
                    child: VideoStreamTile(
                      stream: screenWithAudio,
                      videoBuilder: (_) => const ColoredBox(color: Colors.blue),
                      onSelect: () {},
                      onOpenAudioMenu: (pos) => showStreamAudioVolumePopover(
                        context,
                        stream: screenWithAudio,
                        position: pos,
                        onVolumeChanged: (v) => lastVolume = v,
                        onMuteChanged: (m) => lastMuted = m,
                        onFullscreenChanged: (v) => lastFullscreen = v,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 260,
                    height: 160,
                    child: VideoStreamTile(
                      stream: cameraNoAudio,
                      videoBuilder: (_) =>
                          const ColoredBox(color: Colors.green),
                      onSelect: () {},
                      onOpenAudioMenu: (pos) => showStreamAudioVolumePopover(
                        context,
                        stream: cameraNoAudio,
                        position: pos,
                        onVolumeChanged: (_) {},
                        onMuteChanged: (_) {},
                        onFullscreenChanged: (_) {},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 音声付き画面共有を右クリック
      await tester.tapAt(
        tester.getCenter(find.text('Alice')),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      expect(find.text('Alice — 配信音量'), findsOneWidget);
      expect(find.text('150%'), findsOneWidget);
      expect(find.text('この配信の音声だけミュート'), findsOneWidget);
      expect(find.text('フルスクリーン'), findsOneWidget);

      // 100% リセットをタップ
      await tester.tap(find.text('100%'));
      await tester.pump();
      expect(lastVolume, 1.0);

      // ミュートチェックボックスを ON
      await tester.tap(find.text('この配信の音声だけミュート'));
      await tester.pump();
      expect(lastMuted, isTrue);

      // フルスクリーンチェックボックスを ON → ダイアログが閉じてコールバック
      await tester.tap(find.text('フルスクリーン'));
      await tester.pumpAndSettle();
      expect(lastFullscreen, isTrue);
      expect(find.text('Alice — 配信音量'), findsNothing);

      // ダイアログを閉じて音声なしカメラを右クリック
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      await tester.tapAt(
        tester.getCenter(find.text('Bob')),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(find.text('Bob — 配信音量'), findsOneWidget);
      expect(find.textContaining('独立した音声トラックがありません'), findsOneWidget);
      // 音声トラックがなくてもフルスクリーンのチェックは出す。
      expect(find.text('フルスクリーン'), findsOneWidget);
      expect(find.text('この配信の音声だけミュート'), findsNothing);
    });

    testWidgets('フルスクリーン中に開いたメニューはチェック済みで、外すと false が届く', (tester) async {
      bool? lastFullscreen;

      const cameraNoAudio = VoiceVideoStream(
        streamId: '@bob:example.org|DEV2|camera',
        userId: '@bob:example.org',
        deviceId: 'DEV2',
        displayName: 'Bob',
        source: VoiceVideoSource.camera,
        hasAudio: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: SizedBox(
                  width: 260,
                  height: 160,
                  child: VideoStreamTile(
                    stream: cameraNoAudio,
                    videoBuilder: (_) => const ColoredBox(color: Colors.green),
                    onSelect: () {},
                    onOpenAudioMenu: (pos) => showStreamAudioVolumePopover(
                      context,
                      stream: cameraNoAudio,
                      position: pos,
                      onVolumeChanged: (_) {},
                      onMuteChanged: (_) {},
                      isFullscreen: true,
                      onFullscreenChanged: (v) => lastFullscreen = v,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tapAt(
        tester.getCenter(find.text('Bob')),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(checkbox.value, isTrue);

      await tester.tap(find.text('フルスクリーン'));
      await tester.pumpAndSettle();
      expect(lastFullscreen, isFalse);
      expect(find.text('フルスクリーン'), findsNothing);
    });

    testWidgets('ミュート中も音量スライダーと 100% リセットを操作でき、ミュートは解除しない（#85）', (
      tester,
    ) async {
      final volumes = <double>[];
      final mutes = <bool>[];
      const mutedStream = VoiceVideoStream(
        streamId: '@alice:example.org|DEV1|screenShare',
        userId: '@alice:example.org',
        deviceId: 'DEV1',
        displayName: 'Alice',
        source: VoiceVideoSource.screenShare,
        hasAudio: true,
        isAudioMuted: true,
        audioVolume: 1.5,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showStreamAudioVolumePopover(
                  context,
                  stream: mutedStream,
                  position: const Offset(20, 20),
                  onVolumeChanged: volumes.add,
                  onMuteChanged: mutes.add,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('150%'), findsOneWidget);
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNotNull);

      await tester.drag(find.byType(Slider), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(volumes, isNotEmpty);
      expect(volumes.last, lessThan(1.5));
      // 音量を変えてもミュートは解除しない。
      expect(mutes, isEmpty);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );

      await tester.tap(find.text('100%'));
      await tester.pumpAndSettle();
      expect(volumes.last, 1.0);
      expect(mutes, isEmpty);
    });

    testWidgets('videoBuilder が null のときは視聴前プレースホルダを表示し、ミュートボタンを出さない', (
      tester,
    ) async {
      var selected = 0;
      const screenWithAudio = VoiceVideoStream(
        streamId: '@alice:example.org|DEV1|screenShare',
        userId: '@alice:example.org',
        deviceId: 'DEV1',
        displayName: 'Alice',
        source: VoiceVideoSource.screenShare,
        hasAudio: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 182,
                child: VideoStreamTile(
                  stream: screenWithAudio,
                  onSelect: () => selected++,
                  onToggleAudioMute: () {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('視聴する'), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);
      expect(find.byType(StreamAudioMuteButton), findsNothing);

      // 「視聴する」ピルまたはカード全体タップで onSelect が呼ばれる。
      await tester.tap(find.text('視聴する'));
      await tester.pump();
      expect(selected, 1);

      await tester.tap(find.text('Alice'));
      await tester.pump();
      expect(selected, 2);
    });

    testWidgets(
      'compact プレースホルダ（172x96 / 204x112 / 240x148）でオーバーフローせずフルスクリーンボタンも独立して押せる',
      (tester) async {
        var selected = 0;
        var fullscreenTapped = 0;
        const stream = VoiceVideoStream(
          streamId: '@alice:example.org|DEV1|screenShare',
          userId: '@alice:example.org',
          deviceId: 'DEV1',
          displayName: 'Alice',
          source: VoiceVideoSource.screenShare,
          hasAudio: true,
        );

        for (final size in const [
          Size(172, 96),
          Size(204, 112),
          Size(240, 148),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              locale: const Locale('ja'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: size.width,
                    height: size.height,
                    child: VideoStreamTile(
                      stream: stream,
                      compact: true,
                      onSelect: () => selected++,
                      onFullscreen: () => fullscreenTapped++,
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: 'overflow at $size');
          expect(find.text('視聴する'), findsOneWidget);
          expect(find.byType(StreamAudioMuteButton), findsNothing);
        }

        // フルスクリーンボタンタップで onSelect が誤発火しないこと。
        await tester.tap(find.byType(StreamFullscreenButton));
        await tester.pump();
        expect(fullscreenTapped, 1);
        expect(selected, 0);
        expect(find.byType(StreamStopWatchingButton), findsNothing);
      },
    );

    testWidgets('視聴中タイルでは右上の視聴終了（×）ボタンで onStopWatching が呼ばれ onSelect は発火しない', (
      tester,
    ) async {
      var selected = 0;
      var stopped = 0;
      const stream = VoiceVideoStream(
        streamId: '@alice:example.org|DEV1|screenShare',
        userId: '@alice:example.org',
        deviceId: 'DEV1',
        displayName: 'Alice',
        source: VoiceVideoSource.screenShare,
        hasAudio: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 182,
                child: VideoStreamTile(
                  stream: stream,
                  videoBuilder: (_) => const ColoredBox(color: Colors.black),
                  onSelect: () => selected++,
                  onStopWatching: () => stopped++,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(StreamStopWatchingButton), findsOneWidget);
      await tester.tap(find.byType(StreamStopWatchingButton));
      await tester.pump();
      expect(stopped, 1);
      expect(selected, 0);

      await tester.tap(find.text('Alice'));
      await tester.pump();
      expect(selected, 1);
    });
  });

  group('VoiceCallState videoStreams', () {
    test('copyWith で videoStreams をクリアでき、trackId 変化を等価判定で検知する', () {
      const s1 = VoiceVideoStream(
        streamId: '@a:x|D1|screenShare',
        userId: '@a:x',
        deviceId: 'D1',
        displayName: 'Alice',
        source: VoiceVideoSource.screenShare,
        trackId: 'TR_1',
        hasAudio: true,
      );
      expect(s1 == s1.copyWith(trackId: 'TR_2'), isFalse);
      final state = const VoiceCallState().copyWith(videoStreams: [s1]);
      expect(state.videoStreams, [s1]);
      expect(state.copyWith(videoStreams: const []).videoStreams, isEmpty);
    });

    test('migrateStreamId はハッシュ化 ID の配信 ID を正規の参加者キーへ移行する', () {
      const idMap = {'hashedId123': '@alice:matrix.org|ALICE1'};
      expect(
        VoiceController.migrateStreamId('hashedId123|screenShare', idMap),
        '@alice:matrix.org|ALICE1|screenShare',
      );
      expect(
        VoiceController.migrateStreamId('@bob:example.org|BOB1|camera', idMap),
        '@bob:example.org|BOB1|camera',
      );
    });
  });
}
