// ルームサイドバーのカテゴリ折りたたみ状態に関する回帰テスト。
//
// カテゴリの並び順が変わったときや、別のスペースへ切り替えたときに、
// 折りたたみ状態が別のカテゴリへ移らないことを確認する（Issue #27）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// `SpaceChild` は SDK の公開 API から export されていないが、
// `Room.spaceChildren` の要素型として組み立てる必要がある。
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/room_sidebar.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_hierarchy_cache.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

const _spaceA = '!space-a:example.org';
const _spaceB = '!space-b:example.org';
const _categoryB = '!category-b:example.org';
const _categoryC = '!category-c:example.org';
const _roomA = '!room-a:example.org';
const _roomB = '!room-b:example.org';
const _roomC = '!room-c:example.org';

/// スペースの `m.space.child` 1 件分。子ルームの情報自体は
/// `spaceHierarchyProvider` の override から供給する。
SpaceChild _spaceChild(String roomId, String order) {
  final event = _MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn({'order': order});
  return SpaceChild.fromState(event);
}

/// スペースの [Room]。`buildSpaceTree` と `_SpaceHeader` が読むものだけを返す。
_MockRoom _spaceRoom(String id, String name, List<SpaceChild> children) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(true);
  when(() => room.getLocalizedDisplayname()).thenReturn(name);
  when(() => room.spaceChildren).thenReturn(children);
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.canChangeStateEvent(EventTypes.SpaceChild)).thenReturn(true);
  return room;
}

/// 参加済みの通常ルーム。
_MockRoom _joinedRoom(String id, String name) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(false);
  when(() => room.getLocalizedDisplayname()).thenReturn(name);
  when(() => room.spaceChildren).thenReturn(const []);
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  return room;
}

/// スペースの Room だけを返し、子ルームは階層プロバイダに任せる Client。
_MockClient _clientWith(Map<String, Room> rooms) {
  final client = _MockClient();
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    return rooms[id];
  });
  return client;
}

Future<ProviderContainer> _pumpSidebar(
  WidgetTester tester, {
  required Client client,
  required Map<String, Map<String, SpaceRoomInfo>> hierarchies,
  required String spaceId,
  Future<Map<String, SpaceRoomInfo>> Function(String spaceId)? loadHierarchy,
  bool settle = true,
  void Function(ProviderContainer container)? prepare,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      voiceCallStateProvider.overrideWithValue(
        const AsyncData(VoiceCallState()),
      ),
      // 毎回新しい Map を返し、invalidate のたびに確実に再描画させる。
      spaceHierarchyProvider.overrideWith((ref, id) async {
        if (loadHierarchy != null) return loadHierarchy(id);
        return Map<String, SpaceRoomInfo>.of(hierarchies[id] ?? {});
      }),
    ],
  );
  addTearDown(container.dispose);
  container.read(navProvider.notifier).selectSpace(spaceId);
  prepare?.call(container);

  await tester.binding.setSurfaceSize(const Size(1000, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        locale: Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: RoomSidebar()),
      ),
    ),
  );
  await tester.pump();
  if (settle) await tester.pumpAndSettle();
  return container;
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  final defaultText = l10n.spacesDefaultTextCategory;

  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('カテゴリの並び順が変わっても折りたたみ状態は同じカテゴリに残る', (tester) async {
    final space = _spaceRoom(_spaceA, 'スペース A', [
      _spaceChild(_categoryB, 'a'),
      _spaceChild(_categoryC, 'b'),
    ]);
    final client = _clientWith({_spaceA: space});
    final hierarchies = <String, Map<String, SpaceRoomInfo>>{
      _spaceA: {
        _categoryB: const SpaceRoomInfo(
          id: _categoryB,
          name: 'B',
          isSpace: true,
          children: [SpaceChildRef(_roomB)],
        ),
        _categoryC: const SpaceRoomInfo(
          id: _categoryC,
          name: 'C',
          isSpace: true,
          children: [SpaceChildRef(_roomC)],
        ),
        _roomB: const SpaceRoomInfo(id: _roomB, name: 'B のルーム'),
        _roomC: const SpaceRoomInfo(id: _roomC, name: 'C のルーム'),
      },
    };

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: hierarchies,
      spaceId: _spaceA,
    );

    // 初期状態は 展開: B → 展開: C の順。
    expect(find.text('▼ B'), findsOneWidget);
    expect(find.text('▼ C'), findsOneWidget);
    expect(find.text('B のルーム'), findsOneWidget);
    expect(find.text('C のルーム'), findsOneWidget);

    // C を折りたたむ。
    await tester.tap(find.text('▼ C'));
    await tester.pumpAndSettle();
    expect(find.text('▶ C'), findsOneWidget);
    expect(find.text('C のルーム'), findsNothing);
    expect(find.text('B のルーム'), findsOneWidget);

    // 同期で order が入れ替わった（B: 'b', C: 'a'）状態を作る。
    final reordered = [
      _spaceChild(_categoryC, 'a'),
      _spaceChild(_categoryB, 'b'),
    ];
    when(() => space.spaceChildren).thenReturn(reordered);
    container.invalidate(spaceHierarchyProvider(_spaceA));
    await tester.pumpAndSettle();

    // 折りたたんだ C は折りたたまれたまま、B は展開されたまま。
    expect(find.text('▶ C'), findsOneWidget);
    expect(find.text('C のルーム'), findsNothing);
    expect(find.text('▼ B'), findsOneWidget);
    expect(find.text('B のルーム'), findsOneWidget);

    // 実際に並び順が C → B に入れ替わっている。
    expect(
      tester.getTopLeft(find.text('▶ C')).dy,
      lessThan(tester.getTopLeft(find.text('▼ B')).dy),
    );
  });

  testWidgets('スペースヘッダーに m.space タグを表示しない', (tester) async {
    final space = _spaceRoom(_spaceA, 'スペース A', const []);
    final client = _clientWith({_spaceA: space});

    await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
    );

    expect(find.text('スペース A'), findsOneWidget);
    expect(find.text('m.space'), findsNothing);
  });

  testWidgets('別のスペースに切り替えると折りたたみ状態は引き継がれない', (tester) async {
    final spaceA = _spaceRoom(_spaceA, 'スペース A', [_spaceChild(_roomA, 'a')]);
    final spaceB = _spaceRoom(_spaceB, 'スペース B', [_spaceChild(_roomB, 'a')]);
    final client = _clientWith({_spaceA: spaceA, _spaceB: spaceB});
    final hierarchies = <String, Map<String, SpaceRoomInfo>>{
      _spaceA: {_roomA: const SpaceRoomInfo(id: _roomA, name: 'A のルーム')},
      _spaceB: {_roomB: const SpaceRoomInfo(id: _roomB, name: 'B のルーム')},
    };

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: hierarchies,
      spaceId: _spaceA,
    );

    expect(find.text('スペース A'), findsOneWidget);
    expect(find.text('A のルーム'), findsOneWidget);

    // スペース A の既定テキストカテゴリを折りたたむ。
    await tester.tap(find.text('▼ $defaultText'));
    await tester.pumpAndSettle();
    expect(find.text('▶ $defaultText'), findsOneWidget);
    expect(find.text('A のルーム'), findsNothing);

    // スペース B へ切り替える。
    container.read(navProvider.notifier).selectSpace(_spaceB);
    await tester.pumpAndSettle();

    expect(find.text('スペース B'), findsOneWidget);
    // スペース B の既定テキストカテゴリは展開されている。
    expect(find.text('▼ $defaultText'), findsOneWidget);
    expect(find.text('B のルーム'), findsOneWidget);
    expect(find.text('A のルーム'), findsNothing);
  });

  testWidgets('スペースを切り替えるとスクロール位置は先頭に戻る', (tester) async {
    // どちらのスペースもサイドバーより縦に長くし、切り替え時に
    // コンテンツが短いせいで 0 にクランプされる偽陽性を避ける。
    const count = 18;
    String categoryId(String space, int i) => '!$space-category-$i:example.org';
    String roomId(String space, int i) => '!$space-room-$i:example.org';

    List<SpaceChild> spaceChildren(String space) => [
      for (var i = 0; i < count; i++) _spaceChild(categoryId(space, i), 'o$i'),
    ];

    Map<String, SpaceRoomInfo> hierarchyOf(String space) => {
      for (var i = 0; i < count; i++)
        categoryId(space, i): SpaceRoomInfo(
          id: categoryId(space, i),
          name: '$space カテゴリ $i',
          isSpace: true,
          children: [SpaceChildRef(roomId(space, i))],
        ),
      for (var i = 0; i < count; i++)
        roomId(space, i): SpaceRoomInfo(
          id: roomId(space, i),
          name: '$space ルーム $i',
        ),
    };

    final spaceA = _spaceRoom(_spaceA, 'スペース A', spaceChildren('a'));
    final spaceB = _spaceRoom(_spaceB, 'スペース B', spaceChildren('b'));
    final client = _clientWith({_spaceA: spaceA, _spaceB: spaceB});
    final hierarchies = <String, Map<String, SpaceRoomInfo>>{
      _spaceA: hierarchyOf('a'),
      _spaceB: hierarchyOf('b'),
    };

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: hierarchies,
      spaceId: _spaceA,
    );

    expect(find.text('スペース A'), findsOneWidget);
    final scrollable = find.descendant(
      of: find.byType(RoomSidebar),
      matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);
    expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);

    // スペース B の階層を先に読み込んでおき、切り替え直後にツリーが
    // 一瞬空になってスクロール位置が 0 にクランプされるのを避ける。
    final keepB = container.listen(
      spaceHierarchyProvider(_spaceB),
      (previous, next) {},
      fireImmediately: true,
    );
    addTearDown(keepB.close);
    await tester.pumpAndSettle();

    // 下方向へスクロールしておく。
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(0),
    );

    // スペース B へ切り替えると、スクロール位置は先頭に戻る。
    container.read(navProvider.notifier).selectSpace(_spaceB);
    await tester.pumpAndSettle();

    expect(find.text('スペース B'), findsOneWidget);
    expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);
  });

  testWidgets('初回取得中は参加済みルームを描画せず、完了後に同時に描画する', (tester) async {
    final space = _spaceRoom(_spaceA, 'スペース A', [
      // 参加済みを order 'b'、未参加を order 'a' にして、参加済みだけを
      // 先に描画した場合に並び順が崩れる状態を作る。
      _spaceChild(_roomA, 'b'),
      _spaceChild(_roomB, 'a'),
    ]);
    final client = _clientWith({
      _spaceA: space,
      _roomA: _joinedRoom(_roomA, '参加済みルーム'),
    });
    final completer = Completer<Map<String, SpaceRoomInfo>>();

    await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      loadHierarchy: (_) => completer.future,
      settle: false,
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('スペース A'), findsOneWidget);
    expect(find.text('参加済みルーム'), findsNothing);

    completer.complete({
      _roomB: const SpaceRoomInfo(id: _roomB, name: '未参加ルーム'),
    });
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加ルーム'), findsOneWidget);
    // 取得完了後は order 順どおり未参加ルームが上に来る。
    expect(
      tester.getTopLeft(find.text('未参加ルーム')).dy,
      lessThan(tester.getTopLeft(find.text('参加済みルーム')).dy),
    );
  });

  testWidgets('キャッシュがある場合は取得完了を待たずに描画し、取得後に最新データへ更新する', (tester) async {
    final space = _spaceRoom(_spaceA, 'スペース A', [
      _spaceChild(_roomA, 'a'),
      _spaceChild(_roomB, 'b'),
    ]);
    final client = _clientWith({_spaceA: space});
    final completer = Completer<Map<String, SpaceRoomInfo>>();

    await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      loadHierarchy: (_) => completer.future,
      prepare: (container) {
        container.read(spaceHierarchyCacheProvider.notifier).put(_spaceA, {
          _roomA: const SpaceRoomInfo(id: _roomA, name: 'キャッシュ A'),
          _roomB: const SpaceRoomInfo(id: _roomB, name: 'キャッシュ B'),
        });
      },
      settle: false,
    );

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('キャッシュ A'), findsOneWidget);
    expect(find.text('キャッシュ B'), findsOneWidget);

    completer.complete({
      _roomA: const SpaceRoomInfo(id: _roomA, name: '最新 A'),
      _roomB: const SpaceRoomInfo(id: _roomB, name: '最新 B'),
    });
    await tester.pumpAndSettle();

    expect(find.text('最新 A'), findsOneWidget);
    expect(find.text('最新 B'), findsOneWidget);
    expect(find.text('キャッシュ A'), findsNothing);
    expect(find.text('キャッシュ B'), findsNothing);
  });

  testWidgets('全ルーム参加済みのスペースはキャッシュが無くても取得完了を待たずに描画する', (tester) async {
    final space = _spaceRoom(_spaceA, 'スペース A', [
      _spaceChild(_roomA, 'a'),
      _spaceChild(_roomB, 'b'),
    ]);
    final client = _clientWith({
      _spaceA: space,
      _roomA: _joinedRoom(_roomA, '参加済み A'),
      _roomB: _joinedRoom(_roomB, '参加済み B'),
    });
    final completer = Completer<Map<String, SpaceRoomInfo>>();

    await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      loadHierarchy: (_) => completer.future,
      settle: false,
    );

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('参加済み A'), findsOneWidget);
    expect(find.text('参加済み B'), findsOneWidget);

    completer.complete(const {});
    await tester.pumpAndSettle();
  });

  testWidgets('別スペースへの切り替え時も取得完了まで参加済みルームを描画しない', (tester) async {
    final spaceA = _spaceRoom(_spaceA, 'スペース A', [_spaceChild(_roomA, 'a')]);
    final spaceB = _spaceRoom(_spaceB, 'スペース B', [
      _spaceChild(_roomB, 'a'),
      _spaceChild(_roomC, 'b'),
    ]);
    final client = _clientWith({
      _spaceA: spaceA,
      _spaceB: spaceB,
      _roomB: _joinedRoom(_roomB, 'B の参加済み'),
    });
    final completerB = Completer<Map<String, SpaceRoomInfo>>();

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      loadHierarchy: (id) {
        if (id == _spaceA) {
          return Future.value({
            _roomA: const SpaceRoomInfo(id: _roomA, name: 'A の未参加'),
          });
        }
        return completerB.future;
      },
    );

    expect(find.text('A の未参加'), findsOneWidget);

    container.read(navProvider.notifier).selectSpace(_spaceB);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('スペース B'), findsOneWidget);
    expect(find.text('B の参加済み'), findsNothing);
    expect(find.text('A の未参加'), findsNothing);

    completerB.complete({
      _roomC: const SpaceRoomInfo(id: _roomC, name: 'B の未参加'),
    });
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('B の参加済み'), findsOneWidget);
    expect(find.text('B の未参加'), findsOneWidget);
  });

  testWidgets('再取得中は直前のルーム一覧を維持する', (tester) async {
    final space = _spaceRoom(_spaceA, 'スペース A', [
      _spaceChild(_roomA, 'a'),
      _spaceChild(_roomB, 'b'),
    ]);
    final client = _clientWith({
      _spaceA: space,
      _roomA: _joinedRoom(_roomA, '参加済みルーム'),
    });
    var calls = 0;
    final refreshCompleter = Completer<Map<String, SpaceRoomInfo>>();

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      loadHierarchy: (_) {
        calls++;
        if (calls == 1) {
          return Future.value({
            _roomB: const SpaceRoomInfo(id: _roomB, name: '未参加・旧名'),
          });
        }
        return refreshCompleter.future;
      },
    );

    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加・旧名'), findsOneWidget);

    container.invalidate(spaceHierarchyProvider(_spaceA));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加・旧名'), findsOneWidget);

    refreshCompleter.complete({
      _roomB: const SpaceRoomInfo(id: _roomB, name: '未参加・新名'),
    });
    await tester.pumpAndSettle();

    expect(find.text('未参加・新名'), findsOneWidget);
    expect(find.text('未参加・旧名'), findsNothing);
  });

  testWidgets('初回取得に失敗した場合は参加済みルームでフォールバックする', (tester) async {
    final space = _spaceRoom(_spaceA, 'スペース A', [
      _spaceChild(_roomA, 'a'),
      _spaceChild(_roomB, 'b'),
    ]);
    final client = _clientWith({
      _spaceA: space,
      _roomA: _joinedRoom(_roomA, '参加済みルーム'),
    });
    var calls = 0;
    final retryCompleter = Completer<Map<String, SpaceRoomInfo>>();

    await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      loadHierarchy: (_) async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return retryCompleter.future;
      },
    );

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加ルーム'), findsNothing);

    // Pull-to-Refresh で再取得を開始し、完了を保留する。
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 再試行中もフォールバック表示と RefreshIndicator を維持する。
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加ルーム'), findsNothing);

    retryCompleter.complete({
      _roomB: const SpaceRoomInfo(id: _roomB, name: '未参加ルーム'),
    });
    await tester.pumpAndSettle();

    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加ルーム'), findsOneWidget);
  });

  testWidgets('スペース A の更新中にスペース B へ切り替えると B 側に更新表示が残らない', (tester) async {
    final spaceA = _spaceRoom(_spaceA, 'スペース A', [_spaceChild(_roomA, 'a')]);
    final spaceB = _spaceRoom(_spaceB, 'スペース B', [_spaceChild(_roomB, 'a')]);
    final client = _clientWith({_spaceA: spaceA, _spaceB: spaceB});
    var aCalls = 0;
    final refreshCompleter = Completer<Map<String, SpaceRoomInfo>>();

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      loadHierarchy: (id) {
        if (id == _spaceA) {
          aCalls++;
          if (aCalls == 1) {
            return Future.value({
              _roomA: const SpaceRoomInfo(id: _roomA, name: 'A の未参加'),
            });
          }
          return refreshCompleter.future;
        }
        return Future.value({
          _roomB: const SpaceRoomInfo(id: _roomB, name: 'B の未参加'),
        });
      },
    );

    expect(find.text('A の未参加'), findsOneWidget);

    // B の階層を先に読み込んでおき、切り替え時に初回ローディングを挟まず
    // RefreshIndicator の State が再利用される状況を作る。
    final keepB = container.listen(
      spaceHierarchyProvider(_spaceB),
      (previous, next) {},
      fireImmediately: true,
    );
    addTearDown(keepB.close);
    await tester.pumpAndSettle();
    expect(find.text('A の未参加'), findsOneWidget);

    // A で Pull-to-Refresh を開始し、完了を保留する。
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    expect(aCalls, 2);

    // B へ切り替えると、A の更新状態を引き継がず refresh 表示が消える。
    container.read(navProvider.notifier).selectSpace(_spaceB);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('スペース B'), findsOneWidget);
    expect(find.text('B の未参加'), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    refreshCompleter.complete(const {});
    await tester.pumpAndSettle();
  });

  testWidgets('スペース退出時にそのスペースのキャッシュだけをメモリと保存先から削除する', (tester) async {
    final spaceA = _spaceRoom(_spaceA, 'スペース A', [_spaceChild(_roomA, 'a')]);
    final spaceB = _spaceRoom(_spaceB, 'スペース B', [_spaceChild(_roomB, 'a')]);
    when(() => spaceA.leave()).thenAnswer((_) async {});
    final client = _clientWith({_spaceA: spaceA, _spaceB: spaceB});
    when(() => client.rooms).thenReturn(const []);

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      prepare: (container) {
        final cache = container.read(spaceHierarchyCacheProvider.notifier);
        cache.put(_spaceA, {
          _roomA: const SpaceRoomInfo(id: _roomA, name: 'A キャッシュ'),
        });
        cache.put(_spaceB, {
          _roomB: const SpaceRoomInfo(id: _roomB, name: 'B キャッシュ'),
        });
      },
    );
    await tester.pumpAndSettle();
    final store = container.read(spaceHierarchyCacheStoreProvider);
    await store.idle;
    expect((await store.load()).keys.toSet(), {_spaceA, _spaceB});

    await tester.tap(find.byTooltip(l10n.shellSpaceMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.shellLeaveSpace));
    await tester.pumpAndSettle();
    await store.idle;

    verify(() => spaceA.leave()).called(1);
    final memory = container.read(spaceHierarchyCacheProvider);
    expect(memory.containsKey(_spaceA), isFalse);
    expect(memory.containsKey(_spaceB), isTrue);
    final disk = await store.load();
    expect(disk.containsKey(_spaceA), isFalse);
    expect(disk.containsKey(_spaceB), isTrue);
  });

  testWidgets('スペース退出に失敗した場合はキャッシュを残す', (tester) async {
    final spaceA = _spaceRoom(_spaceA, 'スペース A', [_spaceChild(_roomA, 'a')]);
    final spaceB = _spaceRoom(_spaceB, 'スペース B', [_spaceChild(_roomB, 'a')]);
    when(() => spaceA.leave())
        .thenAnswer((_) async => throw Exception('leave failed'));
    final client = _clientWith({_spaceA: spaceA, _spaceB: spaceB});

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: _spaceA,
      prepare: (container) {
        final cache = container.read(spaceHierarchyCacheProvider.notifier);
        cache.put(_spaceA, {
          _roomA: const SpaceRoomInfo(id: _roomA, name: 'A キャッシュ'),
        });
        cache.put(_spaceB, {
          _roomB: const SpaceRoomInfo(id: _roomB, name: 'B キャッシュ'),
        });
      },
    );
    await tester.pumpAndSettle();
    final store = container.read(spaceHierarchyCacheStoreProvider);
    await store.idle;

    await tester.tap(find.byTooltip(l10n.shellSpaceMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.shellLeaveSpace));
    await tester.pumpAndSettle();
    await store.idle;

    verify(() => spaceA.leave()).called(1);
    final memory = container.read(spaceHierarchyCacheProvider);
    expect(memory.containsKey(_spaceA), isTrue);
    expect(memory.containsKey(_spaceB), isTrue);
    final disk = await store.load();
    expect(disk.containsKey(_spaceA), isTrue);
    expect(disk.containsKey(_spaceB), isTrue);
  });
}
