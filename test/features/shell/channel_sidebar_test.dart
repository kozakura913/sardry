// チャンネルサイドバーのカテゴリ折りたたみ状態に関する回帰テスト。
//
// カテゴリの並び順が変わったときや、別のスペースへ切り替えたときに、
// 折りたたみ状態が別のカテゴリへ移らないことを確認する（Issue #27）。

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
import 'package:sardry/features/shell/channel_sidebar.dart';
import 'package:sardry/features/spaces/space_actions.dart';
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
const _channelA = '!channel-a:example.org';
const _channelB = '!channel-b:example.org';
const _channelC = '!channel-c:example.org';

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
  when(() => room.canChangeStateEvent(EventTypes.SpaceChild)).thenReturn(true);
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
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      voiceCallStateProvider.overrideWithValue(
        const AsyncData(VoiceCallState()),
      ),
      // 毎回新しい Map を返し、invalidate のたびに確実に再描画させる。
      spaceHierarchyProvider.overrideWith(
        (ref, id) async => Map<String, SpaceRoomInfo>.of(hierarchies[id] ?? {}),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.read(navProvider.notifier).selectSpace(spaceId);

  await tester.binding.setSurfaceSize(const Size(1000, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        locale: Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ChannelSidebar()),
      ),
    ),
  );
  await tester.pumpAndSettle();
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
          children: [SpaceChildRef(_channelB)],
        ),
        _categoryC: const SpaceRoomInfo(
          id: _categoryC,
          name: 'C',
          isSpace: true,
          children: [SpaceChildRef(_channelC)],
        ),
        _channelB: const SpaceRoomInfo(id: _channelB, name: 'B のチャンネル'),
        _channelC: const SpaceRoomInfo(id: _channelC, name: 'C のチャンネル'),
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
    expect(find.text('B のチャンネル'), findsOneWidget);
    expect(find.text('C のチャンネル'), findsOneWidget);

    // C を折りたたむ。
    await tester.tap(find.text('▼ C'));
    await tester.pumpAndSettle();
    expect(find.text('▶ C'), findsOneWidget);
    expect(find.text('C のチャンネル'), findsNothing);
    expect(find.text('B のチャンネル'), findsOneWidget);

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
    expect(find.text('C のチャンネル'), findsNothing);
    expect(find.text('▼ B'), findsOneWidget);
    expect(find.text('B のチャンネル'), findsOneWidget);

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
    final spaceA = _spaceRoom(_spaceA, 'スペース A', [_spaceChild(_channelA, 'a')]);
    final spaceB = _spaceRoom(_spaceB, 'スペース B', [_spaceChild(_channelB, 'a')]);
    final client = _clientWith({_spaceA: spaceA, _spaceB: spaceB});
    final hierarchies = <String, Map<String, SpaceRoomInfo>>{
      _spaceA: {
        _channelA: const SpaceRoomInfo(id: _channelA, name: 'A のチャンネル'),
      },
      _spaceB: {
        _channelB: const SpaceRoomInfo(id: _channelB, name: 'B のチャンネル'),
      },
    };

    final container = await _pumpSidebar(
      tester,
      client: client,
      hierarchies: hierarchies,
      spaceId: _spaceA,
    );

    expect(find.text('スペース A'), findsOneWidget);
    expect(find.text('A のチャンネル'), findsOneWidget);

    // スペース A の既定テキストカテゴリを折りたたむ。
    await tester.tap(find.text('▼ $defaultText'));
    await tester.pumpAndSettle();
    expect(find.text('▶ $defaultText'), findsOneWidget);
    expect(find.text('A のチャンネル'), findsNothing);

    // スペース B へ切り替える。
    container.read(navProvider.notifier).selectSpace(_spaceB);
    await tester.pumpAndSettle();

    expect(find.text('スペース B'), findsOneWidget);
    // スペース B の既定テキストカテゴリは展開されている。
    expect(find.text('▼ $defaultText'), findsOneWidget);
    expect(find.text('B のチャンネル'), findsOneWidget);
    expect(find.text('A のチャンネル'), findsNothing);
  });

  testWidgets('スペースを切り替えるとスクロール位置は先頭に戻る', (tester) async {
    // どちらのスペースもサイドバーより縦に長くし、切り替え時に
    // コンテンツが短いせいで 0 にクランプされる偽陽性を避ける。
    const count = 18;
    String categoryId(String space, int i) => '!$space-category-$i:example.org';
    String channelId(String space, int i) => '!$space-channel-$i:example.org';

    List<SpaceChild> spaceChildren(String space) => [
      for (var i = 0; i < count; i++) _spaceChild(categoryId(space, i), 'o$i'),
    ];

    Map<String, SpaceRoomInfo> hierarchyOf(String space) => {
      for (var i = 0; i < count; i++)
        categoryId(space, i): SpaceRoomInfo(
          id: categoryId(space, i),
          name: '$space カテゴリ $i',
          isSpace: true,
          children: [SpaceChildRef(channelId(space, i))],
        ),
      for (var i = 0; i < count; i++)
        channelId(space, i): SpaceRoomInfo(
          id: channelId(space, i),
          name: '$space チャンネル $i',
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
      of: find.byType(ChannelSidebar),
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
}
