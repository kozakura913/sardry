// ボイスチャンネル参加前のプレビュー画面とサイドバータップ挙動のウィジェットテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/channel_sidebar.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ui/participant_tile.dart';
import 'package:sardry/features/voice/ui/voice_channel_view.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _FakeDb extends Fake implements DatabaseApi {}

class _MockVoiceController extends Mock implements VoiceController {}

class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

class _FakeBroadcastSettings extends Fake implements BroadcastSettings {}

void main() {
  const roomId = '!voice:example.org';
  const otherRoomId = '!other-voice:example.org';
  const alice = VoiceParticipant(
    userId: '@alice:example.org',
    deviceId: 'DEV1',
    displayName: 'Alice',
  );
  const bob = VoiceParticipant(
    userId: '@bob:example.org',
    deviceId: 'DEV2',
    displayName: 'Bob',
  );

  late _MockClient client;
  late _MockRoom room;
  late _MockVoiceController voiceController;

  setUpAll(() {
    registerFallbackValue(const RoomId(roomId));
    registerFallbackValue(_MockRoom());
    registerFallbackValue(_FakeBroadcastSettings());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
    room = _MockRoom();
    voiceController = _MockVoiceController();

    when(() => room.id).thenReturn(const RoomId(roomId));
    when(() => room.getLocalizedDisplayname()).thenReturn('雑談ボイス');
    when(() => room.isUnread).thenReturn(false);
    when(() => room.hasNewMessages).thenReturn(false);
    when(() => room.notificationCount).thenReturn(0);
    when(() => room.isDirectChat).thenReturn(false);
    when(() => room.highlightCount).thenReturn(0);
    // 未参加ルーム（参加処理の前にメンバーシップを確認する）。
    when(() => room.membership).thenReturn(Membership.leave);

    when(() => client.getRoomById(const RoomId(roomId))).thenReturn(room);
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((_) async => const RoomId(roomId));
    when(() => voiceController.join(any())).thenAnswer((_) async {});
    when(() => voiceController.leave()).thenAnswer((_) async {});
    when(() => voiceController.updateBroadcastSettings(any()))
        .thenAnswer((_) async {});
  });

  Future<ProviderContainer> pumpVoiceView(
    WidgetTester tester, {
    required VoiceCallState callState,
    required List<VoiceParticipant> participants,
    Size surfaceSize = const Size(1200, 800),
  }) async {
    await tester.binding.setSurfaceSize(surfaceSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWith((ref) => const Stream<int>.empty()),
        voiceControllerProvider.overrideWithValue(voiceController),
        voiceCallStateProvider.overrideWith((ref) => Stream.value(callState)),
        roomVoiceParticipantsProvider(roomId)
            .overrideWith((ref) => Stream.value(participants)),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        // ホスト OS によって通話バーに画面共有ボタンが増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: VoiceChannelView(roomId: roomId)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  group('VoiceChannelTile', () {
    testWidgets('タップしても通話に自動参加せず MainView.voice を開くだけにする', (tester) async {
      var navigated = 0;
      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          voiceControllerProvider.overrideWithValue(voiceController),
          voiceCallStateProvider.overrideWith(
            (ref) => Stream.value(const VoiceCallState()),
          ),
          roomVoiceParticipantsProvider(roomId)
              .overrideWith((ref) => Stream.value(const [alice])),
        ],
      );
      addTearDown(container.dispose);

      const entry = ChannelEntry(
        roomId: roomId,
        name: '雑談ボイス',
        kind: ChannelKind.voice,
        joined: true,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 240,
                child: VoiceChannelTile(
                  entry: entry,
                  selected: false,
                  onNavigate: () => navigated++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('雑談ボイス'));
      await tester.pumpAndSettle();

      final nav = container.read(navProvider);
      expect(nav.roomId, roomId);
      expect(nav.mainView, MainView.voice);
      expect(navigated, 1);
      verifyNever(() => voiceController.join(any()));
    });

    testWidgets('未参加ルームでも配信中・マイクミュート・スピーカーミュートを表示する', (tester) async {
      const streaming = VoiceParticipant(
        userId: '@alice:example.org',
        deviceId: 'DEV1',
        displayName: 'Alice',
        isStreaming: true,
      );
      const muted = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'DEV2',
        displayName: 'Bob',
        isMuted: true,
      );
      const deafened = VoiceParticipant(
        userId: '@carol:example.org',
        deviceId: 'DEV3',
        displayName: 'Carol',
        isDeafened: true,
      );
      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          voiceControllerProvider.overrideWithValue(voiceController),
          voiceCallStateProvider.overrideWith(
            (ref) => Stream.value(const VoiceCallState()),
          ),
          roomVoiceParticipantsProvider(roomId).overrideWith(
            (ref) => Stream.value(const [streaming, muted, deafened]),
          ),
        ],
      );
      addTearDown(container.dispose);

      const entry = ChannelEntry(
        roomId: roomId,
        name: '雑談ボイス',
        kind: ChannelKind.voice,
        joined: true,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 240,
                child: VoiceChannelTile(entry: entry, selected: false),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('LIVE'), findsOneWidget);
      expect(find.byIcon(Icons.mic_off), findsOneWidget);
      expect(find.byIcon(Icons.headset_off), findsOneWidget);
    });

    testWidgets('未参加の Matrix ルームでもルーム参加のみ行い通話には自動参加しない', (tester) async {
      // join 前に登録する同期購読用（参加後はローカルで参加済みになり待たない）。
      final syncClient = Client('voice-preview-test', database: _FakeDb());
      when(() => client.onSync).thenReturn(syncClient.onSync);
      // join 後はローカルでも参加済みになる（同期待ちをスキップする）。
      final joinedRoom = _MockRoom();
      when(() => joinedRoom.membership).thenReturn(Membership.join);
      var joined = false;
      when(() => client.getRoomById(const RoomId(roomId)))
          .thenAnswer((_) => joined ? joinedRoom : room);
      when(() => client.joinRoom(roomId, via: any(named: 'via')))
          .thenAnswer((_) async {
            joined = true;
            return const RoomId(roomId);
          });

      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          voiceControllerProvider.overrideWithValue(voiceController),
          voiceCallStateProvider.overrideWith(
            (ref) => Stream.value(const VoiceCallState()),
          ),
          roomVoiceParticipantsProvider(roomId)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );
      addTearDown(container.dispose);

      const entry = ChannelEntry(
        roomId: roomId,
        name: '未参加ボイス',
        kind: ChannelKind.voice,
        joined: false,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 240,
                child: VoiceChannelTile(entry: entry, selected: false),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('未参加ボイス'));
      await tester.pumpAndSettle();

      verify(() => client.joinRoom(roomId, via: any(named: 'via'))).called(1);
      expect(container.read(navProvider).roomId, roomId);
      expect(container.read(navProvider).mainView, MainView.voice);
      verifyNever(() => voiceController.join(any()));
    });

    testWidgets('未参加チャンネルを連続タップしても参加リクエストは 1 回だけ', (tester) async {
      final syncClient = Client('voice-preview-test', database: _FakeDb());
      when(() => client.onSync).thenReturn(syncClient.onSync);
      final joinedRoom = _MockRoom();
      when(() => joinedRoom.membership).thenReturn(Membership.join);
      var joined = false;
      when(() => client.getRoomById(const RoomId(roomId)))
          .thenAnswer((_) => joined ? joinedRoom : room);
      final joinCompleter = Completer<RoomId>();
      when(() => client.joinRoom(roomId, via: any(named: 'via')))
          .thenAnswer((_) => joinCompleter.future);

      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          voiceControllerProvider.overrideWithValue(voiceController),
          voiceCallStateProvider.overrideWith(
            (ref) => Stream.value(const VoiceCallState()),
          ),
          roomVoiceParticipantsProvider(roomId)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );
      addTearDown(container.dispose);

      const entry = ChannelEntry(
        roomId: roomId,
        name: '未参加ボイス',
        kind: ChannelKind.voice,
        joined: false,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 240,
                child: VoiceChannelTile(entry: entry, selected: false),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 参加処理中に 2 回タップする。
      await tester.tap(find.text('未参加ボイス'));
      await tester.tap(find.text('未参加ボイス'));

      joined = true;
      joinCompleter.complete(const RoomId(roomId));
      await tester.pumpAndSettle();

      verify(() => client.joinRoom(roomId, via: any(named: 'via'))).called(1);
    });
  });

  group('VoiceChannelView プレビュー', () {
    testWidgets('未参加・参加者あり: ユーザー一覧と下部の「通話に参加」ボタンを表示し、プレビュー中は音量メニューを開かない', (
      tester,
    ) async {
      await pumpVoiceView(
        tester,
        callState: const VoiceCallState(),
        participants: const [alice, bob],
      );

      expect(find.byType(ParticipantTile), findsNWidgets(2));
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);

      // 未参加プレビュー中の長押しで音量ポップオーバーが開かないこと。
      await tester.longPress(find.text('Alice'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);

      final joinButton = find.byKey(const Key('voiceChannelView.joinButton'));
      expect(joinButton, findsOneWidget);
      expect(find.text('通話に参加'), findsOneWidget);

      await tester.tap(joinButton);
      await tester.pump();
      verify(() => voiceController.join(room)).called(1);
    });

    testWidgets('未参加・参加者あり: LIVE バッジ・ミュートアイコン・ヘッダーの配信件数を表示する', (tester) async {
      const streaming = VoiceParticipant(
        userId: '@alice:example.org',
        deviceId: 'DEV1',
        displayName: 'Alice',
        isStreaming: true,
      );
      const muted = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'DEV2',
        displayName: 'Bob',
        isMuted: true,
      );
      const deafened = VoiceParticipant(
        userId: '@carol:example.org',
        deviceId: 'DEV3',
        displayName: 'Carol',
        isDeafened: true,
      );
      await pumpVoiceView(
        tester,
        callState: const VoiceCallState(),
        participants: const [streaming, muted, deafened],
      );

      expect(find.text('LIVE'), findsOneWidget);
      expect(find.byIcon(Icons.mic_off), findsOneWidget);
      expect(find.byIcon(Icons.headset_off), findsOneWidget);
      expect(find.text('3人が参加中 ・ 配信 1件'), findsOneWidget);
    });

    testWidgets('未参加・参加者なし: 空状態メッセージを表示し「通話に参加」ボタンは下部に 1 つだけ表示する', (
      tester,
    ) async {
      await pumpVoiceView(
        tester,
        callState: const VoiceCallState(),
        participants: const [],
      );

      expect(find.text('まだ誰も通話していません'), findsOneWidget);
      expect(find.byType(ParticipantTile), findsNothing);
      expect(find.text('通話に参加'), findsOneWidget);

      final joinButton = find.byKey(const Key('voiceChannelView.joinButton'));
      expect(joinButton, findsOneWidget);

      await tester.tap(joinButton);
      await tester.pump();
      verify(() => voiceController.join(room)).called(1);
    });

    testWidgets('別ルーム通話中・未参加: 下部ボタンは「この通話に移動」となり処理中の連打を抑止して移動する', (
      tester,
    ) async {
      final completer = Completer<void>();
      when(() => voiceController.join(room))
          .thenAnswer((_) => completer.future);

      await pumpVoiceView(
        tester,
        callState: const VoiceCallState(
          roomId: otherRoomId,
          status: VoiceConnectionStatus.connected,
        ),
        participants: const [alice],
      );

      expect(find.byType(ParticipantTile), findsOneWidget);
      expect(find.text('この通話に移動'), findsOneWidget);
      expect(find.text('通話に参加'), findsNothing);

      final joinButton = find.byKey(const Key('voiceChannelView.joinButton'));
      await tester.tap(joinButton);
      await tester.pump();
      // 参加処理完了前の連打は無視される。
      await tester.tap(joinButton);
      await tester.pump();

      verify(() => voiceController.join(room)).called(1);
      verifyNever(() => voiceController.leave());

      completer.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('接続失敗後: エラーバナーと下部の「通話に参加」ボタンを表示しリトライできる', (tester) async {
      await pumpVoiceView(
        tester,
        callState: const VoiceCallState(
          roomId: roomId,
          status: VoiceConnectionStatus.failed,
          error: '接続に失敗しました',
        ),
        participants: const [alice],
      );

      expect(find.text('接続に失敗しました'), findsOneWidget);
      final joinButton = find.byKey(const Key('voiceChannelView.joinButton'));
      expect(joinButton, findsOneWidget);

      await tester.tap(joinButton);
      await tester.pump();
      verify(() => voiceController.join(room)).called(1);
    });

    testWidgets('参加中: 「通話に参加」ボタンは表示されず通話コントロールが表示される', (tester) async {
      await pumpVoiceView(
        tester,
        callState: const VoiceCallState(
          roomId: roomId,
          status: VoiceConnectionStatus.connected,
          participants: [alice],
        ),
        participants: const [alice],
      );

      expect(
        find.byKey(const Key('voiceChannelView.joinButton')),
        findsNothing,
      );
      expect(find.text('通話に参加'), findsNothing);
      expect(find.byIcon(Icons.call_end), findsOneWidget);
    });

    testWidgets(
      'モバイル（compact）UI で下部の「この通話ルームのチャットを開く」は表示されず、ヘッダーのチャットボタンから遷移できる',
      (tester) async {
        final container = await pumpVoiceView(
          tester,
          callState: const VoiceCallState(),
          participants: const [alice],
          surfaceSize: const Size(390, 844),
        );
        container
            .read(navProvider.notifier)
            .openRoom(roomId, view: MainView.voice);
        await tester.pump();

        expect(find.text('この通話ルームのチャットを開く'), findsNothing);
        expect(find.byType(ListTile), findsNothing);
        expect(
          find.byKey(const Key('voiceChannelView.joinButton')),
          findsOneWidget,
        );

        await tester.tap(find.byIcon(Icons.chat_bubble_outline));
        await tester.pump();
        expect(container.read(navProvider).mainView, MainView.chat);
      },
    );
  });

  group('NavController スペース切替時の MainView 復元', () {
    test('ボイスチャンネルを開いていたスペースに戻ると MainView.voice が復元される', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final nav = container.read(navProvider.notifier);
      nav.openRoom(
        roomId,
        view: MainView.voice,
        spaceId: '!space1:example.org',
      );
      expect(container.read(navProvider).mainView, MainView.voice);

      nav.selectSpace('!space2:example.org');
      expect(container.read(navProvider).roomId, isNull);
      expect(container.read(navProvider).mainView, MainView.chat);

      nav.selectSpace('!space1:example.org');
      final restored = container.read(navProvider);
      expect(restored.roomId, roomId);
      expect(restored.mainView, MainView.voice);
    });
  });
}
