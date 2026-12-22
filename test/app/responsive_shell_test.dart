// レスポンシブシェルのモバイルでのスレッドドロワーに関するウィジェットテスト。
//
// モバイルではスレッドを右ドロワー（endDrawer）に表示し、デスクトップでは
// 従来どおり右カラムにインライン表示する（Issue #15）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/app/responsive_shell.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/thread_panel.dart';
import 'package:sardry/features/shell/member_list.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockTimeline extends Mock implements Timeline {}

const _roomId = '!room:example.org';
const _otherRoomId = '!other:example.org';
const _rootId = r'$root';

class _Fixture {
  _Fixture() {
    client = _MockClient();
    room = _makeRoom(_roomId);
    otherRoom = _makeRoom(_otherRoomId);

    when(() => client.rooms).thenReturn(const <Room>[]);
    when(() => client.getRoomById(any())).thenAnswer((invocation) {
      final id = invocation.positionalArguments.first as RoomId;
      if (id == const RoomId(_roomId)) return room;
      if (id == const RoomId(_otherRoomId)) return otherRoom;
      return null;
    });
    when(() => client.userID).thenReturn(const UserId('@me:example.org'));
    when(() => client.encryptionEnabled).thenReturn(false);
    when(() => client.fetchOwnProfile()).thenAnswer(
      (_) async =>
          Profile(userId: const UserId('@me:example.org'), displayName: 'Me'),
    );
    when(
      () => client.getRelatingEventsWithRelType(
        any(),
        any(),
        any(),
        from: any(named: 'from'),
        limit: any(named: 'limit'),
        dir: any(named: 'dir'),
      ),
    ).thenAnswer((_) async => GetRelatingEventsWithRelTypeResponse(chunk: []));
  }

  late final _MockClient client;
  late final _MockRoom room;
  late final _MockRoom otherRoom;

  _MockRoom _makeRoom(String id) {
    final room = _MockRoom();
    final timeline = _MockTimeline();
    when(() => room.id).thenReturn(RoomId(id));
    when(() => room.client).thenReturn(client);
    when(() => room.membership).thenReturn(Membership.join);
    when(() => room.isSpace).thenReturn(false);
    when(() => room.isDirectChat).thenReturn(false);
    when(() => room.encrypted).thenReturn(false);
    when(() => room.topic).thenReturn('');
    when(() => room.getLocalizedDisplayname()).thenReturn('general');
    when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
    when(() => room.canSendDefaultMessages).thenReturn(true);
    when(() => room.getParticipants()).thenReturn(const <User>[]);
    when(() => room.isUnread).thenReturn(false);
    when(() => room.notificationCount).thenReturn(0);
    when(() => room.highlightCount).thenReturn(0);
    when(() => room.lastEvent).thenReturn(null);
    when(() => room.getTimeline(onUpdate: any(named: 'onUpdate')))
        .thenAnswer((_) async => timeline);
    when(() => timeline.room).thenReturn(room);
    when(() => timeline.events).thenReturn(const <Event>[]);
    when(() => timeline.canRequestHistory).thenReturn(false);
    when(() => timeline.getEventById(any())).thenAnswer((_) async => null);
    return room;
  }
}

Future<ProviderContainer> _pumpShell(
  WidgetTester tester, {
  required _Fixture fixture,
  Size size = const Size(400, 800),
  bool prepareThread = false,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(fixture.client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      isDesktopPlatformProvider.overrideWithValue(false),
      voiceCallStateProvider.overrideWith(
        (ref) => Stream.value(const VoiceCallState()),
      ),
      roomMembersProvider(_roomId).overrideWith((ref) async => const <User>[]),
      roomMembersProvider(_otherRoomId)
          .overrideWith((ref) async => const <User>[]),
    ],
  );
  addTearDown(container.dispose);
  final nav = container.read(navProvider.notifier);
  nav.openRoom(_roomId);
  if (prepareThread) nav.openThread(_rootId);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildMvTheme(),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ResponsiveShell(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

ScaffoldState _scaffoldState(WidgetTester tester) =>
    tester.state<ScaffoldState>(find.byType(Scaffold).first);

void main() {
  setUpAll(() {
    registerFallbackValue(Direction.b);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('モバイルでスレッドを開くと右ドロワーが開いてスレッドパネルを表示する', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);

    expect(_scaffoldState(tester).isEndDrawerOpen, isFalse);

    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();

    expect(_scaffoldState(tester).isEndDrawerOpen, isTrue);
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('モバイルでスレッドを閉じると右ドロワーも閉じる', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_scaffoldState(tester).isEndDrawerOpen, isTrue);

    await tester.tap(
      find.byTooltip(lookupAppLocalizations(const Locale('ja')).commonClose),
    );
    await tester.pumpAndSettle();

    expect(_scaffoldState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);
  });

  testWidgets('モバイルで右ドロワーをスワイプ等で閉じるとスレッド選択も解除される', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_scaffoldState(tester).isEndDrawerOpen, isTrue);

    _scaffoldState(tester).closeEndDrawer();
    await tester.pumpAndSettle();

    expect(_scaffoldState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);
  });

  testWidgets('右ドロワーを半分以上閉じる方向へドラッグして戻すとスレッドは開いたままになる', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_scaffoldState(tester).isEndDrawerOpen, isTrue);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(RightColumn)),
    );
    await gesture.moveBy(const Offset(220, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-220, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(_scaffoldState(tester).isEndDrawerOpen, isTrue);
    expect(container.read(navProvider).threadRootId, _rootId);
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('初期表示でスレッド状態が残っていてもドロワーを自動で開かず選択を解除する', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(
      tester,
      fixture: fixture,
      prepareThread: true,
    );

    expect(_scaffoldState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);
  });

  testWidgets('初期表示で残ったスレッド状態を解除したあと、同じスレッドを開くとドロワーが開く', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(
      tester,
      fixture: fixture,
      prepareThread: true,
    );
    expect(container.read(navProvider).threadRootId, isNull);

    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();

    expect(_scaffoldState(tester).isEndDrawerOpen, isTrue);
    expect(container.read(navProvider).threadRootId, _rootId);
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('モバイルで別ルームへ切り替えるとスレッドドロワーを閉じる', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_scaffoldState(tester).isEndDrawerOpen, isTrue);

    container.read(navProvider.notifier).openRoom(_otherRoomId);
    await tester.pumpAndSettle();

    expect(_scaffoldState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);
  });

  testWidgets('デスクトップではスレッドを右カラムにインライン表示しドロワーを開かない', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(
      tester,
      fixture: fixture,
      size: const Size(1200, 800),
    );

    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();

    expect(find.byType(RightColumn), findsOneWidget);
    expect(find.byType(ThreadPanel), findsOneWidget);
    expect(find.byType(Drawer), findsNothing);
    expect(_scaffoldState(tester).isEndDrawerOpen, isFalse);
  });
}
