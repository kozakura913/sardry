// 未参加ルーム・カテゴリのスペース階層キャッシュ自動更新と手動更新のテスト（Issue #61）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/space_list.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_hierarchy_cache.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

const _spaceId = '!space:example.org';
const _childSpaceId = '!child-space:example.org';
const _unjoinedRoomId = '!unjoined:example.org';
const _unrelatedRoomId = '!unrelated:example.org';
const _testDebounce = Duration(milliseconds: 20);

/// テスト用のデバウンス時間が確実に経過するまで待つ。
Future<void> _waitForDebounce() async {
  await Future<void>.delayed(_testDebounce * 3);
  await pumpEventQueue();
}

SpaceRoomsChunk$2 _chunk(String roomId, String name) =>
    SpaceRoomsChunk$2.fromJson({
      'room_id': roomId,
      'name': name,
      'children_state': <Object>[],
      'num_joined_members': 1,
      'world_readable': false,
      'guest_can_join': false,
    });

GetSpaceHierarchyResponse _hierarchyResponse(List<SpaceRoomsChunk$2> rooms) =>
    GetSpaceHierarchyResponse(rooms: rooms);

SpaceChild _spaceChild(String roomId) {
  final event = _MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn(const <String, Object?>{});
  return SpaceChild.fromState(event);
}

_MockRoom _mockSpaceRoom(String id, List<SpaceChild> children) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(true);
  when(() => room.getLocalizedDisplayname()).thenReturn('テストスペース');
  when(() => room.spaceChildren).thenReturn(children);
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.canChangeStateEvent(EventTypes.SpaceChild)).thenReturn(true);
  return room;
}

void main() {
  late _MockClient client;
  late CachedStreamController<({String roomId, StrippedStateEvent state})>
  roomStateController;

  setUpAll(() {
    registerFallbackValue(const RoomId(_spaceId));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
    roomStateController = CachedStreamController();
    when(() => client.onRoomState).thenReturn(roomStateController);
    when(() => client.getRoomById(any())).thenReturn(null);
  });

  Future<void> waitForRoomName(ProviderContainer container, String name) async {
    if (container
            .read(spaceHierarchyProvider(_spaceId))
            .value?[_unjoinedRoomId]
            ?.name ==
        name) {
      return;
    }
    final completer = Completer<void>();
    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, next) {
      if (next.value?[_unjoinedRoomId]?.name == name &&
          !completer.isCompleted) {
        completer.complete();
      }
    }, fireImmediately: true);
    try {
      await completer.future.timeout(const Duration(seconds: 2));
    } finally {
      sub.close();
    }
  }

  tearDown(() async {
    await roomStateController.close();
  });

  test('定期更新で未参加ルーム名の変更が自動反映される', () async {
    var callCount = 0;
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      return _hierarchyResponse([
        _chunk(_unjoinedRoomId, callCount == 1 ? '旧ルーム名' : '新ルーム名'),
      ]);
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 40),
        ),
        spaceHierarchyRefreshDebounceProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);

    final updated = Completer<String>();
    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, next) {
      final name = next.value?[_unjoinedRoomId]?.name;
      if (name == '新ルーム名' && !updated.isCompleted) {
        updated.complete(name);
      }
    }, fireImmediately: true);
    addTearDown(sub.close);

    final first = await container.read(spaceHierarchyProvider(_spaceId).future);
    expect(first[_unjoinedRoomId]?.name, '旧ルーム名');

    final secondName = await updated.future.timeout(const Duration(seconds: 2));
    expect(secondName, '新ルーム名');
    expect(callCount, greaterThanOrEqualTo(2));
  });

  test('対象スペースまたは子スペースの m.space.child 更新で即時再取得する', () async {
    final spaceRoom = _mockSpaceRoom(_spaceId, [_spaceChild(_childSpaceId)]);
    when(() => client.getRoomById(const RoomId(_spaceId)))
        .thenReturn(spaceRoom);

    var callCount = 0;
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      return _hierarchyResponse([_chunk(_unjoinedRoomId, '名前$callCount')]);
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(Duration.zero),
        spaceHierarchyRefreshDebounceProvider.overrideWithValue(_testDebounce),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, _) {});
    addTearDown(sub.close);

    expect(
      (await container.read(
        spaceHierarchyProvider(_spaceId).future,
      ))[_unjoinedRoomId]?.name,
      '名前1',
    );

    // 対象外のイベントでは再取得しない。デバウンス時間が経過しても
    // 再取得が走らないことを確認する。
    final topicEvent = _MockStrippedStateEvent();
    when(() => topicEvent.type).thenReturn(EventTypes.RoomTopic);
    roomStateController.add((roomId: _spaceId, state: topicEvent));
    await _waitForDebounce();
    expect(callCount, 1);

    // 無関係なルームの m.space.child 更新でも再取得しない。
    final unrelatedChildEvent = _MockStrippedStateEvent();
    when(() => unrelatedChildEvent.type).thenReturn(EventTypes.SpaceChild);
    roomStateController.add((
      roomId: _unrelatedRoomId,
      state: unrelatedChildEvent,
    ));
    await _waitForDebounce();
    expect(callCount, 1);

    // 対象スペースの m.space.child 更新で再取得する。
    final childEvent = _MockStrippedStateEvent();
    when(() => childEvent.type).thenReturn(EventTypes.SpaceChild);
    roomStateController.add((roomId: _spaceId, state: childEvent));
    await waitForRoomName(container, '名前2');
    expect(callCount, 2);
    expect(
      container
          .read(spaceHierarchyProvider(_spaceId))
          .value?[_unjoinedRoomId]
          ?.name,
      '名前2',
    );

    // 子スペースの m.space.child 更新でも再取得する。
    roomStateController.add((roomId: _childSpaceId, state: childEvent));
    await waitForRoomName(container, '名前3');
    await _waitForDebounce();
    expect(callCount, 3);
    expect(
      container
          .read(spaceHierarchyProvider(_spaceId))
          .value?[_unjoinedRoomId]
          ?.name,
      '名前3',
    );
  });

  test('デバウンス時間内に m.space.child が連続受信しても再取得は 1 回に合流する', () async {
    final spaceRoom = _mockSpaceRoom(_spaceId, [_spaceChild(_childSpaceId)]);
    when(() => client.getRoomById(const RoomId(_spaceId)))
        .thenReturn(spaceRoom);

    var callCount = 0;
    final refreshStarted = Completer<void>();
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      if (callCount == 2 && !refreshStarted.isCompleted) {
        refreshStarted.complete();
      }
      return _hierarchyResponse([_chunk(_unjoinedRoomId, '名前$callCount')]);
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(Duration.zero),
        spaceHierarchyRefreshDebounceProvider.overrideWithValue(_testDebounce),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, _) {});
    addTearDown(sub.close);

    expect(
      (await container.read(
        spaceHierarchyProvider(_spaceId).future,
      ))[_unjoinedRoomId]?.name,
      '名前1',
    );
    expect(callCount, 1);

    final childEvent = _MockStrippedStateEvent();
    when(() => childEvent.type).thenReturn(EventTypes.SpaceChild);
    // イベントを別ターンに分けて送出し、デバウンス中に連続する状況を作る。
    for (final roomId in [_spaceId, _spaceId, _childSpaceId]) {
      roomStateController.add((roomId: roomId, state: childEvent));
      await Future<void>.delayed(Duration.zero);
    }

    await refreshStarted.future.timeout(const Duration(seconds: 2));
    await _waitForDebounce();
    expect(callCount, 2);
    expect(
      container
          .read(spaceHierarchyProvider(_spaceId))
          .value?[_unjoinedRoomId]
          ?.name,
      '名前2',
    );
  });

  test('再取得が一時失敗しても直前の未参加ルーム情報を保持する', () async {
    var callCount = 0;
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      if (callCount == 1) {
        return _hierarchyResponse([_chunk(_unjoinedRoomId, '初期ルーム名')]);
      }
      throw Exception('temporary network error');
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, _) {});
    addTearDown(sub.close);

    final store = container.read(spaceHierarchyCacheStoreProvider);
    final first = await container.read(spaceHierarchyProvider(_spaceId).future);
    expect(first[_unjoinedRoomId]?.name, '初期ルーム名');
    await pumpEventQueue();
    await store.idle;
    expect(
      container
          .read(spaceHierarchyCacheProvider)[_spaceId]?[_unjoinedRoomId]
          ?.name,
      '初期ルーム名',
    );
    expect((await store.load())[_spaceId]?[_unjoinedRoomId]?.name, '初期ルーム名');

    container.invalidate(spaceHierarchyProvider(_spaceId));
    await expectLater(
      container.read(spaceHierarchyProvider(_spaceId).future),
      throwsException,
    );

    // AsyncError でも .value は直前の成功データを保持する。
    final state = container.read(spaceHierarchyProvider(_spaceId));
    expect(state.hasError, isTrue);
    expect(state.value?[_unjoinedRoomId]?.name, '初期ルーム名');
    expect(
      container
          .read(spaceHierarchyCacheProvider)[_spaceId]?[_unjoinedRoomId]
          ?.name,
      '初期ルーム名',
    );
    expect((await store.load())[_spaceId]?[_unjoinedRoomId]?.name, '初期ルーム名');
  });

  testWidgets('SpaceList は階層取得に失敗してもキャッシュを表示する', (tester) async {
    final spaceRoom = _mockSpaceRoom(_spaceId, [_spaceChild(_unjoinedRoomId)]);
    when(() => client.getRoomById(const RoomId(_spaceId)))
        .thenReturn(spaceRoom);
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async => throw Exception('offline'));

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWithValue(const AsyncData(0)),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);
    container.read(spaceHierarchyCacheProvider.notifier).put(_spaceId, {
      _unjoinedRoomId: const SpaceRoomInfo(
        id: _unjoinedRoomId,
        name: 'キャッシュ表示',
      ),
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SpaceList(spaceId: _spaceId)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('キャッシュ表示'), findsOneWidget);
  });

  testWidgets('SpaceList の引っ張り更新で未参加ルーム名が更新される', (tester) async {
    final spaceRoom = _mockSpaceRoom(_spaceId, [_spaceChild(_unjoinedRoomId)]);
    when(() => client.getRoomById(const RoomId(_spaceId)))
        .thenReturn(spaceRoom);

    var callCount = 0;
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      return _hierarchyResponse([
        _chunk(_unjoinedRoomId, callCount == 1 ? '未参加・旧名' : '未参加・新名'),
      ]);
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWithValue(const AsyncData(0)),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(Duration.zero),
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
          home: Scaffold(body: SpaceList(spaceId: _spaceId)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('未参加・旧名'), findsOneWidget);

    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(find.text('未参加・新名'), findsOneWidget);
    expect(find.text('未参加・旧名'), findsNothing);
  });
}
