// Android カメラ配信 UI（設定画面のカメラ欄・通話画面のカメラ操作）のウィジェットテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_card.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ui/camera_settings_page.dart';
import 'package:sardry/features/voice/ui/stream_stage_tile.dart';
import 'package:sardry/features/voice/ui/video_stream_tile.dart';
import 'package:sardry/features/voice/ui/video_view_helpers.dart';
import 'package:sardry/features/voice/ui/voice_room_view.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_error_format.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockVoiceController extends Mock implements VoiceController {}

class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  _FixedAudioSettingsNotifier(this.initial);

  final AudioSettings initial;

  @override
  Future<AudioSettings> build() async => initial;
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
  const localStreamId = '$me|$myDevice|camera';
  const alice = VoiceParticipant(
    userId: '@alice:example.org',
    deviceId: 'DEV1',
    displayName: 'Alice',
  );
  final l10n = lookupAppLocalizations(const Locale('ja'));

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
    when(() => controller.listAudioDevices()).thenAnswer((_) async => const []);
    when(() => controller.startMicTest()).thenAnswer((_) async {});
    when(() => controller.stopMicTest()).thenAnswer((_) async {});
    when(() => controller.updateSettings(any())).thenAnswer((_) async {});
    when(() => controller.updateBroadcastSettings(any()))
        .thenAnswer((_) async {});
    when(() => controller.setCameraEnabled(any())).thenAnswer((_) async {});
    when(() => controller.switchCamera()).thenAnswer((_) async {});
    when(() => controller.videoTrackFor(any())).thenReturn(null);
    when(() => controller.watchStream(any())).thenAnswer((_) {});
    when(() => controller.unwatchStream(any())).thenAnswer((_) {});
    when(() => controller.leave()).thenAnswer((_) async {});
    when(() => controller.join(any())).thenAnswer((_) async {});
    when(() => controller.setMuted(any())).thenAnswer((_) async {});
    when(() => controller.setDeafened(any())).thenAnswer((_) async {});
  });

  VoiceVideoStream localCamera({
    VoiceCameraFacing facing = VoiceCameraFacing.back,
  }) => VoiceVideoStream(
    streamId: localStreamId,
    userId: me,
    deviceId: myDevice,
    displayName: '自分',
    source: VoiceVideoSource.camera,
    trackId: 'TR_local',
    isLocal: true,
    cameraFacing: facing,
  );

  VoiceCallState joinedState({
    bool cameraEnabled = false,
    bool cameraBusy = false,
    VoiceCameraFacing cameraFacing = VoiceCameraFacing.back,
    List<VoiceVideoStream> streams = const [],
    Set<String> watched = const {},
    VoiceConnectionStatus status = VoiceConnectionStatus.connected,
  }) => VoiceCallState(
    roomId: roomId,
    status: status,
    participants: const [alice],
    videoStreams: streams,
    watchedStreamIds: watched,
    cameraEnabled: cameraEnabled,
    cameraBusy: cameraBusy,
    cameraFacing: cameraFacing,
  );

  Future<ProviderContainer> pumpSettingsPage(
    WidgetTester tester,
    Widget page, {
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    bool isMobile = true,
  }) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        voiceControllerProvider.overrideWithValue(controller),
        audioSettingsProvider.overrideWith(
          () => _FixedAudioSettingsNotifier(const AudioSettings()),
        ),
        broadcastSettingsProvider.overrideWith(
          () => _FixedBroadcastSettingsNotifier(broadcastSettings),
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(true),
        isMobilePlatformProvider.overrideWithValue(isMobile),
        // このファイルはカメラ UI のテストなので、ホスト OS によって
        // 画面共有ボタンが増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<ProviderContainer> pumpCameraSettings(
    WidgetTester tester, {
    required BroadcastSettings initial,
    bool isMobile = true,
  }) => pumpSettingsPage(
    tester,
    const CameraSettingsPage(),
    broadcastSettings: initial,
    isMobile: isMobile,
  );

  Future<ProviderContainer> pumpCall(
    WidgetTester tester, {
    required VoiceCallState callState,
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    bool cameraUiSupported = true,
  }) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWith((ref) => const Stream<int>.empty()),
        voiceControllerProvider.overrideWithValue(controller),
        voiceCallStateProvider.overrideWith((ref) => Stream.value(callState)),
        roomVoiceParticipantsProvider(roomId)
            .overrideWith((ref) => Stream.value(callState.participants)),
        audioSettingsProvider.overrideWith(
          () => _FixedAudioSettingsNotifier(const AudioSettings()),
        ),
        broadcastSettingsProvider.overrideWith(
          () => _FixedBroadcastSettingsNotifier(broadcastSettings),
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(cameraUiSupported),
        // このファイルはカメラ UI のテストなので、ホスト OS によって
        // 画面共有ボタンが増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    when(() => controller.state).thenReturn(callState);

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
    // ローカルカメラのプレビューは購読前ローディング（無限アニメーション）を
    // 表示するため pumpAndSettle は使わない。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return container;
  }

  MvRoundButton cameraButton(WidgetTester tester) =>
      tester.widget<MvRoundButton>(
        find.byKey(const Key('voiceRoomView.cameraButton')),
      );

  group('CameraSettingsPage カメラ', () {
    testWidgets('カメラセクションが表示され、トグルで設定が変わる', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
      );

      final backToggle = find.byKey(
        const Key('voiceSettings.backCameraEnabled'),
      );
      await tester.scrollUntilVisible(
        backToggle,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(backToggle, findsOneWidget);
      expect(find.text(l10n.voiceCameraSettingsTitle), findsOneWidget);
      expect(find.text(l10n.voiceCameraSettingsDescription), findsOneWidget);

      await tester.tap(
        find.descendant(of: backToggle, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(broadcastSettingsProvider).value?.backCameraEnabled,
        isFalse,
      );
      // フロントのみ有効になったため、初期向きはフロントへフォールバックする。
      expect(
        container.read(broadcastSettingsProvider).value?.defaultCameraFacing,
        VoiceCameraFacing.front,
      );
      verify(() => controller.updateBroadcastSettings(any()))
          .called(greaterThan(0));
    });

    testWidgets('無効にしたカメラは初期カメラ向きで選べない', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(frontCameraEnabled: false),
      );

      final facingSwitch = find.byKey(
        const Key('voiceSettings.defaultCameraFacing'),
      );
      await tester.scrollUntilVisible(
        facingSwitch,
        200,
        scrollable: find.byType(Scrollable).first,
      );

      final frontSeg = find.byKey(
        const Key('voiceSettings.defaultCameraFacing.front'),
      );
      expect(
        find.descendant(
          of: frontSeg,
          matching: find.byIcon(Icons.lock_outline),
        ),
        findsOneWidget,
      );

      await tester.tap(frontSeg);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.defaultCameraFacing,
        VoiceCameraFacing.back,
      );

      // 無効な向きを選ぼうとしても設定変更が発生しない。
      verifyNever(
        () => controller.updateBroadcastSettings(
          any(
            that: isA<BroadcastSettings>().having(
              (s) => s.defaultCameraFacing,
              'defaultCameraFacing',
              VoiceCameraFacing.front,
            ),
          ),
        ),
      );
    });

    testWidgets('両方無効のときは警告を表示し、向きを選べない', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(
          backCameraEnabled: false,
          frontCameraEnabled: false,
        ),
      );

      final facingSwitch = find.byKey(
        const Key('voiceSettings.defaultCameraFacing'),
      );
      await tester.scrollUntilVisible(
        facingSwitch,
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text(l10n.voiceCameraAllDisabledHint), findsOneWidget);

      final backSeg = find.byKey(
        const Key('voiceSettings.defaultCameraFacing.back'),
      );
      await tester.tap(backSeg);
      await tester.pumpAndSettle();
      // タップしても変更されない（初期値のまま）。
      expect(
        container.read(broadcastSettingsProvider).value?.backCameraEnabled,
        isFalse,
      );
    });

    testWidgets('Wi-Fi / モバイル回線タブを切り替えて各回線の画質を独立して変更できる', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
      );

      // 初期状態は Wi-Fi タブ。
      expect(find.text(l10n.voiceCameraWifiHint), findsOneWidget);
      expect(find.text(l10n.voiceCameraBitrateValue(3000)), findsOneWidget);

      // Wi-Fi の解像度を 1080p に変更する。
      final p1080 = find.byKey(const Key('cameraSettings.resolution.p1080'));
      await tester.scrollUntilVisible(
        p1080,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(p1080);
      await tester.pumpAndSettle();

      var current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraWifiQuality.resolution, CameraResolution.p1080);
      expect(current.cameraMobileQuality.resolution, CameraResolution.p720);

      // モバイル回線タブへ切り替える。
      final mobileTab = find.byKey(
        const Key('cameraSettings.networkTab.mobile'),
      );
      await tester.tap(mobileTab);
      await tester.pumpAndSettle();

      expect(find.text(l10n.voiceCameraMobileHint), findsOneWidget);
      expect(find.text(l10n.voiceCameraBitrateValue(1200)), findsOneWidget);

      // モバイル回線の解像度を 480p に変更する。
      final p480 = find.byKey(const Key('cameraSettings.resolution.p480'));
      await tester.tap(p480);
      await tester.pumpAndSettle();

      current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraMobileQuality.resolution, CameraResolution.p480);
      expect(current.cameraWifiQuality.resolution, CameraResolution.p1080);
    });

    testWidgets('狭幅画面でも回線タブごとのビットレートスライダーの下限と操作が機能する', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
      );
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();

      // Wi-Fi タブのビットレートスライダーは下限 500 kbps、上限 10000 kbps。
      final bitrateFinder = find.byKey(
        const Key('cameraSettings.bitrateSlider'),
      );
      await tester.scrollUntilVisible(
        bitrateFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final wifiSlider = tester.widget<Slider>(bitrateFinder);
      expect(wifiSlider.min, kMinCameraBitrateKbps.toDouble());
      expect(wifiSlider.min, 500);
      expect(wifiSlider.max, kMaxCameraBitrateKbps.toDouble());
      expect(wifiSlider.max, 10000);
      wifiSlider.onChangeEnd?.call(5000);
      await tester.pumpAndSettle();

      var current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraWifiQuality.bitrateKbps, 5000);
      expect(
        current.cameraMobileQuality.bitrateKbps,
        kDefaultCameraMobileBitrateKbps,
      );

      // モバイル回線タブでも下限 500 kbps / 上限 10000 kbps で、独立して更新できる。
      final mobileTab = find.byKey(
        const Key('cameraSettings.networkTab.mobile'),
      );
      await tester.scrollUntilVisible(
        mobileTab,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(mobileTab);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        bitrateFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final mobileSlider = tester.widget<Slider>(bitrateFinder);
      expect(mobileSlider.min, kMinCameraBitrateKbps.toDouble());
      expect(mobileSlider.min, 500);
      expect(mobileSlider.max, kMaxCameraBitrateKbps.toDouble());
      expect(mobileSlider.max, 10000);
      // 下限未満（400 kbps）を設定しようとしても 500 kbps にクランプされる。
      mobileSlider.onChangeEnd?.call(400);
      await tester.pumpAndSettle();

      current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraMobileQuality.bitrateKbps, kMinCameraBitrateKbps);
      expect(current.cameraMobileQuality.bitrateKbps, 500);
      expect(current.cameraWifiQuality.bitrateKbps, 5000);
    });

    testWidgets('モバイル以外では回線タブを出さず Wi-Fi 側の画質のみ変更できる', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
        isMobile: false,
      );

      // 回線タブは表示せず、Wi-Fi 側の見出しだけを表示する。
      expect(
        find.byKey(const Key('cameraSettings.networkTab.wifi')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('cameraSettings.networkTab.mobile')),
        findsNothing,
      );
      expect(find.text(l10n.voiceCameraNetworkWifi), findsOneWidget);
      expect(find.text(l10n.voiceCameraWifiHint), findsOneWidget);
      expect(find.text(l10n.voiceCameraMobileHint), findsNothing);

      final p1080 = find.byKey(const Key('cameraSettings.resolution.p1080'));
      await tester.scrollUntilVisible(
        p1080,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(p1080);
      await tester.pumpAndSettle();

      final bitrateFinder = find.byKey(
        const Key('cameraSettings.bitrateSlider'),
      );
      await tester.scrollUntilVisible(
        bitrateFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      tester.widget<Slider>(bitrateFinder).onChangeEnd?.call(5000);
      await tester.pumpAndSettle();

      final current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraWifiQuality.resolution, CameraResolution.p1080);
      expect(current.cameraWifiQuality.bitrateKbps, 5000);
      // モバイル回線側の設定は変更されない。
      expect(current.cameraMobileQuality, kDefaultCameraMobileQuality);

      // 非モバイル用の注記を表示し、回線自動切替の注記は出さない。
      final note = find.text(l10n.voiceCameraQualityApplyNoteWifiOnly);
      await tester.scrollUntilVisible(
        note,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(note, findsOneWidget);
      expect(find.text(l10n.voiceCameraQualityApplyNote), findsNothing);
    });
  });

  group('VoiceRoomView カメラボタン', () {
    testWidgets('カメラ対応プラットフォームでは参加中に表示し、確認ダイアログの確定で開始する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNotNull);
      expect(button.icon, Icons.videocam_off_outlined);

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.voiceCameraStartConfirmTitle), findsOneWidget);
      expect(find.text(l10n.voiceCameraStartConfirmBody), findsOneWidget);
      expect(find.text(l10n.commonCancel), findsOneWidget);
      expect(find.text(l10n.voiceCameraStartConfirmAction), findsOneWidget);
      // 確定前は開始しない。
      verifyNever(() => controller.setCameraEnabled(any()));

      await tester.tap(find.text(l10n.voiceCameraStartConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsNothing);
      verify(() => controller.setCameraEnabled(true)).called(1);
    });

    testWidgets('確認ダイアログでキャンセルすると開始しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text(l10n.commonCancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsNothing);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('確認ダイアログのバリアタップでは開始しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);

      // ダイアログの外側（左上のバリア）をタップして閉じる。
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsNothing);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('確認ダイアログ表示中に再接続状態になったら開始しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);

      when(() => controller.state)
          .thenReturn(joinedState(status: VoiceConnectionStatus.reconnecting));
      await tester.tap(find.text(l10n.voiceCameraStartConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceCameraNotConnected), findsOneWidget);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('確認ダイアログ表示中に別ルームへ移動したら開始しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);

      when(() => controller.state)
          .thenReturn(joinedState().copyWith(roomId: '!other:example.org'));
      await tester.tap(find.text(l10n.voiceCameraStartConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceCameraNotConnected), findsOneWidget);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('再接続中でも配信中なら確認ダイアログなしでカメラを OFF にできる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          status: VoiceConnectionStatus.reconnecting,
        ),
        broadcastSettings: const BroadcastSettings(),
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();

      expect(find.byType(AlertDialog), findsNothing);
      verify(() => controller.setCameraEnabled(false)).called(1);
    });

    testWidgets('非対応プラットフォームではカメラボタンを出さない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
        cameraUiSupported: false,
      );

      expect(find.byKey(const Key('voiceRoomView.cameraButton')), findsNothing);
    });

    testWidgets('両方のカメラが無効ならグレーアウトして押せない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(
          backCameraEnabled: false,
          frontCameraEnabled: false,
        ),
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNull);
      expect(find.byTooltip(l10n.voiceCameraDisabledTooltip), findsOneWidget);

      final opacities = tester
          .widgetList<Opacity>(
            find.ancestor(
              of: find.byKey(const Key('voiceRoomView.cameraButton')),
              matching: find.byType(Opacity),
            ),
          )
          .map((o) => o.opacity);
      expect(opacities, contains(0.4));

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('配信中はアイコンと強調色が切り替わる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(cameraEnabled: true),
        broadcastSettings: const BroadcastSettings(),
      );

      final button = cameraButton(tester);
      expect(button.icon, Icons.videocam);
      expect(button.background, AppBuiltinThemes.green.dark.accentSurface);
      expect(button.foreground, AppBuiltinThemes.green.dark.accentText);
      expect(button.onPressed, isNotNull);
    });

    testWidgets('処理中（busy）は押せない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(cameraBusy: true),
        broadcastSettings: const BroadcastSettings(),
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNull);
    });

    testWidgets('権限拒否で開始に失敗したら SnackBar を出し、通話画面は残る', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );
      when(() => controller.setCameraEnabled(any())).thenThrow(
        const VoiceCameraException(VoiceCameraErrorCode.permissionDenied),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(l10n.voiceCameraStartConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceErrorCameraPermissionDenied), findsOneWidget);
      expect(find.byType(VoiceRoomView), findsOneWidget);
    });
  });

  group('VoiceRoomView カメラ切替', () {
    testWidgets('片方のカメラが無効なら切替ボタンを出さない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(frontCameraEnabled: false),
      );

      expect(
        find.byKey(const Key('voiceRoomView.switchCameraButton')),
        findsNothing,
      );
    });

    testWidgets('再接続中は切替ボタンを出さない（押しても何も起きない状態を防ぐ）', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          status: VoiceConnectionStatus.reconnecting,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
      );

      expect(
        find.byKey(const Key('voiceRoomView.switchCameraButton')),
        findsNothing,
      );
    });

    testWidgets('両方有効なら切替ボタンを出し、確認ダイアログの確定でのみ切り替える', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
      );

      final switchButton = find.byKey(
        const Key('voiceRoomView.switchCameraButton'),
      );
      expect(switchButton, findsOneWidget);

      // キャンセルでは切り替えない。
      await tester.tap(switchButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(l10n.voiceCameraSwitchConfirmTitle), findsOneWidget);
      expect(find.text(l10n.voiceCameraSwitchConfirmToFront), findsOneWidget);
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      verifyNever(() => controller.switchCamera());

      // 確定では切り替える。
      await tester.tap(switchButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(l10n.voiceCameraSwitchConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      verify(() => controller.switchCamera()).called(1);
    });

    testWidgets('切替に失敗したら SnackBar で理由を表示する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
      );
      when(() => controller.switchCamera()).thenThrow(
        const VoiceCameraException(VoiceCameraErrorCode.switchFailed),
      );

      await tester.tap(
        find.byKey(const Key('voiceRoomView.switchCameraButton')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(l10n.voiceCameraSwitchConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceErrorCameraSwitchFailed), findsOneWidget);
    });

    testWidgets('ローカル配信タイルの停止ボタンはカメラをオフにする', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
      );

      expect(
        find.descendant(
          of: find.byType(StreamStageTile),
          matching: find.byTooltip(l10n.voiceCameraStop),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(StreamStopWatchingButton));
      await tester.pump();

      verify(() => controller.setCameraEnabled(false)).called(1);
    });
  });

  group('resolveVideoMirrorMode', () {
    VoiceVideoStream stream({
      required bool isLocal,
      VoiceCameraFacing? facing,
      VoiceVideoSource source = VoiceVideoSource.camera,
    }) => VoiceVideoStream(
      streamId: 'stream',
      userId: '@user:example.org',
      deviceId: 'DEV',
      displayName: 'User',
      source: source,
      isLocal: isLocal,
      cameraFacing: facing,
    );

    test('ローカルフロントはミラー', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, facing: VoiceCameraFacing.front),
        ),
        lk.VideoViewMirrorMode.mirror,
      );
    });

    test('ローカルリアは正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, facing: VoiceCameraFacing.back),
        ),
        lk.VideoViewMirrorMode.off,
      );
    });

    test('リモートはカメラ向きや向き不明でも正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: false, facing: VoiceCameraFacing.front),
        ),
        lk.VideoViewMirrorMode.off,
      );
      expect(
        resolveVideoMirrorMode(stream(isLocal: false)),
        lk.VideoViewMirrorMode.off,
      );
    });

    test('ローカル画面共有はカメラ向きがあっても正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(
            isLocal: true,
            source: VoiceVideoSource.screenShare,
            facing: VoiceCameraFacing.front,
          ),
        ),
        lk.VideoViewMirrorMode.off,
      );
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, source: VoiceVideoSource.screenShare),
        ),
        lk.VideoViewMirrorMode.off,
      );
    });
  });
}
