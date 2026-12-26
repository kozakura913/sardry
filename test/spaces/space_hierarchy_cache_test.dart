// スペース階層キャッシュと全ルーム参加済み判定のテスト。

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// `SpaceChild` は SDK の公開 API から export されていないが、
// `Room.spaceChildren` の要素型として組み立てる必要がある。
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/spaces/space_hierarchy_cache.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

class _DelayedPreferencesStore extends InMemorySharedPreferencesStore {
  _DelayedPreferencesStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return super.setValue(valueType, key, value);
  }
}

class _DelayedCacheStore extends SpaceHierarchyCacheStore {
  final loadCompleter = Completer<Map<String, Map<String, SpaceRoomInfo>>>();
  final saved = <Map<String, Map<String, SpaceRoomInfo>>>[];
  int clearCalls = 0;

  @override
  Future<Map<String, Map<String, SpaceRoomInfo>>> load() =>
      loadCompleter.future;

  @override
  Future<void> saveAll(Map<String, Map<String, SpaceRoomInfo>> data) async {
    saved.add({
      for (final entry in data.entries) entry.key: Map.of(entry.value),
    });
  }

  @override
  Future<void> clear() async {
    clearCalls++;
  }
}

SpaceChild _spaceChild(String roomId) {
  final event = _MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn(const <String, Object?>{});
  return SpaceChild.fromState(event);
}

_MockRoom _room(
  String id, {
  Membership membership = Membership.join,
  bool isSpace = false,
  List<SpaceChild> children = const [],
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(membership);
  when(() => room.isSpace).thenReturn(isSpace);
  when(() => room.spaceChildren).thenReturn(children);
  return room;
}

_MockClient _clientWith(Map<String, Room> rooms) {
  final client = _MockClient();
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    return rooms[id];
  });
  return client;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('キャッシュ JSON', () {
    test('SpaceRoomInfo / SpaceChildRef を往復できる', () {
      const info = SpaceRoomInfo(
        id: '!sub:example.org',
        name: 'サブスペース',
        isSpace: true,
        isVoice: false,
        topic: 'トピック',
        children: [
          SpaceChildRef(
            '!room:example.org',
            order: 'a',
            suggested: true,
            via: ['hs.example.org'],
          ),
        ],
      );

      final restored = SpaceRoomInfo.fromCacheJson(info.toCacheJson());
      expect(restored, isNotNull);
      expect(restored!.id, info.id);
      expect(restored.name, info.name);
      expect(restored.isSpace, isTrue);
      expect(restored.isVoice, isFalse);
      expect(restored.topic, info.topic);
      expect(restored.joined, isFalse);
      expect(restored.unread, 0);
      expect(restored.highlight, 0);
      expect(restored.encrypted, isFalse);
      expect(restored.children, hasLength(1));
      final child = restored.children.single;
      expect(child.roomId, '!room:example.org');
      expect(child.order, 'a');
      expect(child.suggested, isTrue);
      expect(child.via, ['hs.example.org']);
    });

    test('キャッシュには補完に必要な項目だけを保存する', () {
      const info = SpaceRoomInfo(
        id: '!room:example.org',
        name: 'ルーム',
        unread: 3,
        highlight: 2,
        encrypted: true,
        joined: true,
      );

      final json = info.toCacheJson();
      expect(
        json.keys,
        containsAll(['id', 'name', 'isSpace', 'isVoice', 'topic', 'children']),
      );
      expect(json, isNot(contains('joined')));
      expect(json, isNot(contains('unread')));
      expect(json, isNot(contains('highlight')));
      expect(json, isNot(contains('encrypted')));
    });

    test('破損データ・型不一致は null / 既定値へフォールバックする', () {
      expect(SpaceRoomInfo.fromCacheJson(null), isNull);
      expect(SpaceRoomInfo.fromCacheJson('not a map'), isNull);
      expect(SpaceRoomInfo.fromCacheJson(['!room']), isNull);
      expect(SpaceRoomInfo.fromCacheJson(const {}), isNull);
      expect(SpaceRoomInfo.fromCacheJson(const {'id': 1}), isNull);
      expect(SpaceRoomInfo.fromCacheJson(const {'id': ''}), isNull);

      final info = SpaceRoomInfo.fromCacheJson({
        'id': '!room:example.org',
        'name': 42,
        'isSpace': 'yes',
        'isVoice': 1,
        'topic': ['topic'],
        'children': 'broken',
      });
      expect(info, isNotNull);
      expect(info!.name, '!room:example.org');
      expect(info.isSpace, isFalse);
      expect(info.isVoice, isFalse);
      expect(info.topic, '');
      expect(info.children, isEmpty);
      expect(info.joined, isFalse);

      final withBrokenChildren = SpaceRoomInfo.fromCacheJson({
        'id': '!room:example.org',
        'name': 'room',
        'children': [
          'broken',
          {'roomId': 1},
          {
            'roomId': '!ok:example.org',
            'order': 2,
            'suggested': 'x',
            'via': [1, 'hs'],
          },
        ],
      });
      expect(withBrokenChildren!.children, hasLength(1));
      final child = withBrokenChildren.children.single;
      expect(child.roomId, '!ok:example.org');
      expect(child.order, isNull);
      expect(child.suggested, isFalse);
      expect(child.via, ['hs']);

      expect(SpaceChildRef.fromCacheJson(null), isNull);
      expect(SpaceChildRef.fromCacheJson('broken'), isNull);
      expect(SpaceChildRef.fromCacheJson(const {}), isNull);
      expect(SpaceChildRef.fromCacheJson(const {'roomId': 1}), isNull);
      expect(SpaceChildRef.fromCacheJson(const {'roomId': ''}), isNull);
    });

    test('ID の形式・長さが不正なものは null にする', () {
      final longId = '!${'a' * 255}:example.org';
      expect(longId.length, greaterThan(255));
      expect(SpaceRoomInfo.fromCacheJson(const {'id': 'no-bang'}), isNull);
      expect(SpaceRoomInfo.fromCacheJson({'id': longId}), isNull);
      expect(SpaceChildRef.fromCacheJson(const {'roomId': 'no-bang'}), isNull);
      expect(SpaceChildRef.fromCacheJson({'roomId': longId}), isNull);
      expect(
        SpaceRoomInfo.fromCacheJson({
          'id': '!room:example.org',
          'children': [
            {'roomId': 'no-bang'},
            {'roomId': longId},
            {'roomId': '!ok:example.org'},
          ],
        })!.children.map((c) => c.roomId),
        ['!ok:example.org'],
      );
    });

    test('children の重複・不正 order を除外し、件数上限で打ち切る', () {
      final info = SpaceRoomInfo.fromCacheJson({
        'id': '!space:example.org',
        'children': [
          {'roomId': '!a:example.org', 'order': 'a'},
          {'roomId': '!a:example.org', 'order': 'b'},
          'broken',
          {'roomId': '!b:example.org', 'order': 'x' * 51},
          {'roomId': '!c:example.org', 'order': 'has\u0001control'},
        ],
      })!;
      expect(info.children.map((c) => c.roomId), [
        '!a:example.org',
        '!b:example.org',
        '!c:example.org',
      ]);
      expect(info.children[0].order, 'a');
      expect(info.children[1].order, isNull);
      expect(info.children[2].order, isNull);

      final many = SpaceRoomInfo.fromCacheJson({
        'id': '!space:example.org',
        'children': [
          for (var i = 0; i < 1005; i++) {'roomId': '!child-$i:example.org'},
        ],
      })!;
      expect(many.children, hasLength(1000));
      expect(many.children.map((c) => c.roomId).toSet(), hasLength(1000));
    });

    test('via は空・重複・長すぎる値を除き、件数上限で打ち切る', () {
      final info = SpaceRoomInfo.fromCacheJson({
        'id': '!space:example.org',
        'children': [
          {
            'roomId': '!a:example.org',
            'via': [
              '',
              'hs1.example.org',
              'hs1.example.org',
              123,
              'x' * 256,
              for (var i = 0; i < 15; i++) 'hs$i.example.org',
            ],
          },
        ],
      })!;
      final via = info.children.single.via;
      expect(via, hasLength(10));
      expect(via.take(2), ['hs1.example.org', 'hs0.example.org']);
      expect(via.toSet(), hasLength(via.length));
      expect(via.every((v) => v.isNotEmpty && v.length <= 255), isTrue);
    });
  });

  group('SpaceHierarchyCacheStore', () {
    test('saveAll → load → clear できる', () async {
      final store = SpaceHierarchyCacheStore();
      final data = <String, Map<String, SpaceRoomInfo>>{
        '!space:example.org': {
          '!room:example.org': const SpaceRoomInfo(
            id: '!room:example.org',
            name: 'ルーム',
            topic: 'topic',
          ),
        },
      };

      await store.saveAll(data);
      final loaded = await store.load();
      expect(loaded.keys, ['!space:example.org']);
      final room = loaded['!space:example.org']!['!room:example.org'];
      expect(room, isNotNull);
      expect(room!.id, '!room:example.org');
      expect(room.name, 'ルーム');
      expect(room.topic, 'topic');
      expect(room.joined, isFalse);

      await store.clear();
      expect(await store.load(), isEmpty);
    });

    test('壊れた JSON や想定外の形は空で返し例外を投げない', () async {
      SharedPreferences.setMockInitialValues({
        'space_hierarchy_cache.v1': '{not json',
      });
      expect(await SpaceHierarchyCacheStore().load(), isEmpty);

      SharedPreferences.setMockInitialValues({
        'space_hierarchy_cache.v1': '["not", "a", "map"]',
      });
      expect(await SpaceHierarchyCacheStore().load(), isEmpty);

      SharedPreferences.setMockInitialValues({
        'space_hierarchy_cache.v1': '{"!space":{"!bad":1,"!good":{"id":"!good","name":"good"}},"bad":1}',
      });
      final loaded = await SpaceHierarchyCacheStore().load();
      expect(loaded.keys, ['!space']);
      expect(loaded['!space']!.keys, ['!good']);
    });

    test('不正 ID・キーと id 不一致・全滅スペースをスキップし、空スペースは残す', () async {
      final longId = '!${'a' * 256}:example.org';
      SharedPreferences.setMockInitialValues({
        'space_hierarchy_cache.v1': jsonEncode({
          '!space:example.org': {
            'no-bang': {'id': 'no-bang', 'name': 'bad'},
            longId: {'id': longId, 'name': 'too long'},
            '!mismatch:example.org': {
              'id': '!other:example.org',
              'name': 'mismatch',
            },
            '!bad:example.org': 'broken',
            '!ok:example.org': {'id': '!ok:example.org', 'name': 'ok'},
          },
          'bad-space': {},
          longId: {},
          '!broken:example.org': {
            '!bad:example.org': 'broken',
            '!mismatch:example.org': {'id': '!other:example.org'},
          },
          '!empty:example.org': <String, Object?>{},
        }),
      });

      final loaded = await SpaceHierarchyCacheStore().load();
      expect(loaded.keys.toSet(), {'!space:example.org', '!empty:example.org'});
      expect(loaded['!space:example.org']!.keys, ['!ok:example.org']);
      expect(loaded['!empty:example.org'], isEmpty);
    });

    test('スペース数・ルーム数・raw サイズの上限を超えたデータを打ち切る', () async {
      final tooManySpaces = <String, Object?>{
        for (var i = 0; i < 201; i++)
          '!space-$i:example.org': <String, Object?>{},
      };
      SharedPreferences.setMockInitialValues({
        'space_hierarchy_cache.v1': jsonEncode(tooManySpaces),
      });
      final spaces = await SpaceHierarchyCacheStore().load();
      expect(spaces, hasLength(200));

      final tooManyRooms = <String, Object?>{
        '!space:example.org': {
          for (var i = 0; i < 10001; i++)
            '!room-$i:example.org': {'id': '!room-$i:example.org', 'name': 'r'},
        },
      };
      SharedPreferences.setMockInitialValues({
        'space_hierarchy_cache.v1': jsonEncode(tooManyRooms),
      });
      final rooms = await SpaceHierarchyCacheStore().load();
      expect(rooms['!space:example.org'], hasLength(10000));

      SharedPreferences.setMockInitialValues({
        'space_hierarchy_cache.v1': 'x' * (8 * 1024 * 1024 + 1),
      });
      expect(await SpaceHierarchyCacheStore().load(), isEmpty);
    });

    test('saveAll は raw 上限を超えるデータを書き込まず既存キャッシュを残す', () async {
      final store = SpaceHierarchyCacheStore();
      await store.saveAll({
        '!space:example.org': {
          '!keep:example.org': const SpaceRoomInfo(
            id: '!keep:example.org',
            name: 'keep',
          ),
        },
      });

      final hugeName = 'x' * 1000;
      await store.saveAll({
        '!huge:example.org': {
          for (var i = 0; i < 9000; i++)
            '!r$i:example.org': SpaceRoomInfo(
              id: '!r$i:example.org',
              name: hugeName,
            ),
        },
      });

      final loaded = await store.load();
      expect(loaded.keys, ['!space:example.org']);
      expect(loaded['!space:example.org']!.keys, ['!keep:example.org']);
    });

    test('load は保留中の保存を待ってから読む', () async {
      final original = SharedPreferencesStorePlatform.instance;
      final platform = _DelayedPreferencesStore();
      SharedPreferencesStorePlatform.instance = platform;
      SharedPreferences.resetStatic();
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = original;
        SharedPreferences.resetStatic();
      });

      final store = SpaceHierarchyCacheStore();
      unawaited(
        store.saveAll({
          '!space:example.org': {
            '!room:example.org': const SpaceRoomInfo(
              id: '!room:example.org',
              name: 'room',
            ),
          },
        }),
      );

      final loaded = await store.load();
      expect(loaded['!space:example.org']!.keys, ['!room:example.org']);
    });

    test('saveAll を続けて呼ぶと最後の値が残る', () async {
      final store = SpaceHierarchyCacheStore();
      final first = store.saveAll({
        '!space:example.org': {
          '!first:example.org': const SpaceRoomInfo(
            id: '!first:example.org',
            name: 'first',
          ),
        },
      });
      final second = store.saveAll({
        '!space:example.org': {
          '!second:example.org': const SpaceRoomInfo(
            id: '!second:example.org',
            name: 'second',
          ),
        },
      });
      await store.idle;
      await first;
      await second;

      final loaded = await store.load();
      expect(loaded['!space:example.org']!.keys, ['!second:example.org']);
    });

    test('saveAll の完了前に clear が呼ばれても、後から保存が復活しない', () async {
      final original = SharedPreferencesStorePlatform.instance;
      final platform = _DelayedPreferencesStore();
      SharedPreferencesStorePlatform.instance = platform;
      SharedPreferences.resetStatic();
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = original;
        SharedPreferences.resetStatic();
      });

      final store = SpaceHierarchyCacheStore();
      final save = store.saveAll({
        '!space:example.org': {
          '!room:example.org': const SpaceRoomInfo(
            id: '!room:example.org',
            name: 'room',
          ),
        },
      });
      final clear = store.clear();
      await Future.wait([save, clear]);
      await store.idle;

      expect(
        await platform.getAll(),
        isNot(contains('flutter.space_hierarchy_cache.v1')),
      );
    });
  });

  group('SpaceHierarchyCacheNotifier', () {
    test('遅延ロード中に put / remove したスペースは古い結果で上書きしない', () async {
      final store = _DelayedCacheStore();
      final container = ProviderContainer(
        overrides: [spaceHierarchyCacheStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(spaceHierarchyCacheProvider.notifier);
      notifier.put('!a:example.org', {
        '!new:example.org': const SpaceRoomInfo(
          id: '!new:example.org',
          name: 'new',
        ),
      });
      notifier.remove('!b:example.org');

      expect(
        container
            .read(spaceHierarchyCacheProvider)['!a:example.org']!
            .containsKey('!new:example.org'),
        isTrue,
      );
      expect(
        container
            .read(spaceHierarchyCacheProvider)
            .containsKey('!b:example.org'),
        isFalse,
      );
      // ロード完了前は保存先を触らない（他スペースのキャッシュを消さない）。
      expect(store.saved, isEmpty);

      store.loadCompleter.complete({
        '!a:example.org': {
          '!old:example.org': const SpaceRoomInfo(
            id: '!old:example.org',
            name: 'old',
          ),
        },
        '!b:example.org': {
          '!b-room:example.org': const SpaceRoomInfo(
            id: '!b-room:example.org',
            name: 'b',
          ),
        },
        '!c:example.org': {
          '!c-room:example.org': const SpaceRoomInfo(
            id: '!c-room:example.org',
            name: 'c',
          ),
        },
      });
      await pumpEventQueue();

      final state = container.read(spaceHierarchyCacheProvider);
      expect(state['!a:example.org']!.keys, ['!new:example.org']);
      expect(state.containsKey('!b:example.org'), isFalse);
      expect(state['!c:example.org']!.keys, ['!c-room:example.org']);

      expect(store.saved, hasLength(1));
      final saved = store.saved.single;
      expect(saved.keys.toSet(), {'!a:example.org', '!c:example.org'});
      expect(saved['!a:example.org']!.keys, ['!new:example.org']);
      expect(saved.containsKey('!b:example.org'), isFalse);
    });

    test('遅延ロード中に resetForLogout したら古い結果を反映しない', () async {
      final store = _DelayedCacheStore();
      final container = ProviderContainer(
        overrides: [spaceHierarchyCacheStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(spaceHierarchyCacheProvider.notifier);
      notifier.put('!a:example.org', {
        '!room:example.org': const SpaceRoomInfo(
          id: '!room:example.org',
          name: 'room',
        ),
      });
      await notifier.resetForLogout();
      expect(container.read(spaceHierarchyCacheProvider), isEmpty);
      expect(store.clearCalls, 1);

      store.loadCompleter.complete({
        '!a:example.org': {
          '!old:example.org': const SpaceRoomInfo(
            id: '!old:example.org',
            name: 'old',
          ),
        },
      });
      await pumpEventQueue();

      expect(container.read(spaceHierarchyCacheProvider), isEmpty);
    });

    test('put / remove がメモリ状態と保存先を更新する', () async {
      final store = _DelayedCacheStore();
      store.loadCompleter.complete({});
      final container = ProviderContainer(
        overrides: [spaceHierarchyCacheStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(spaceHierarchyCacheProvider.notifier);
      await pumpEventQueue();

      notifier.put('!a:example.org', {
        '!room:example.org': const SpaceRoomInfo(
          id: '!room:example.org',
          name: 'room',
        ),
      });
      expect(
        container
            .read(spaceHierarchyCacheProvider)['!a:example.org']!
            .containsKey('!room:example.org'),
        isTrue,
      );
      expect(store.saved.last['!a:example.org']!.keys, ['!room:example.org']);

      notifier.remove('!a:example.org');
      expect(container.read(spaceHierarchyCacheProvider), isEmpty);
      expect(store.saved.last, isEmpty);
    });

    test('dispose 後の put / remove / resetForLogout は例外を投げず何もしない', () async {
      final store = _DelayedCacheStore();
      store.loadCompleter.complete({});
      final container = ProviderContainer(
        overrides: [spaceHierarchyCacheStoreProvider.overrideWithValue(store)],
      );
      final notifier = container.read(spaceHierarchyCacheProvider.notifier);
      await pumpEventQueue();
      container.dispose();

      expect(
        () => notifier.put('!a:example.org', {
          '!room:example.org': const SpaceRoomInfo(
            id: '!room:example.org',
            name: 'room',
          ),
        }),
        returnsNormally,
      );
      expect(() => notifier.remove('!a:example.org'), returnsNormally);
      await expectLater(notifier.resetForLogout(), completes);
      expect(store.saved, isEmpty);
      expect(store.clearCalls, 0);
    });

    test('resetForLogout 後に古い世代の put / remove は無視する', () async {
      final store = _DelayedCacheStore();
      store.loadCompleter.complete({});
      final container = ProviderContainer(
        overrides: [spaceHierarchyCacheStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(spaceHierarchyCacheProvider.notifier);
      await pumpEventQueue();
      final oldGeneration = notifier.generation;
      await notifier.resetForLogout();
      expect(notifier.generation, isNot(oldGeneration));

      notifier.put('!a:example.org', {
        '!room:example.org': const SpaceRoomInfo(
          id: '!room:example.org',
          name: 'room',
        ),
      }, generation: oldGeneration);
      notifier.remove('!a:example.org', generation: oldGeneration);

      expect(container.read(spaceHierarchyCacheProvider), isEmpty);
      expect(store.saved, isEmpty);
      expect(store.clearCalls, 1);
    });

    test('load が失敗しても空として扱い、put で保存できる', () async {
      final store = _DelayedCacheStore();
      store.loadCompleter.completeError(Exception('load failed'));
      final container = ProviderContainer(
        overrides: [spaceHierarchyCacheStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(spaceHierarchyCacheProvider.notifier);
      await pumpEventQueue();
      expect(container.read(spaceHierarchyCacheProvider), isEmpty);

      notifier.put('!a:example.org', {
        '!room:example.org': const SpaceRoomInfo(
          id: '!room:example.org',
          name: 'room',
        ),
      });
      expect(store.saved.last['!a:example.org']!.keys, ['!room:example.org']);
    });

    test('resetForLogout を await するとディスクからも消えている', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final store = container.read(spaceHierarchyCacheStoreProvider);
      final notifier = container.read(spaceHierarchyCacheProvider.notifier);
      await pumpEventQueue();

      notifier.put('!a:example.org', {
        '!room:example.org': const SpaceRoomInfo(
          id: '!room:example.org',
          name: 'room',
        ),
      });
      await store.idle;
      expect(await store.load(), isNotEmpty);

      await notifier.resetForLogout();
      expect(container.read(spaceHierarchyCacheProvider), isEmpty);
      expect(await store.load(), isEmpty);
    });
  });

  group('hasAllKnownChildrenJoined', () {
    const spaceId = '!space:example.org';
    const roomA = '!room-a:example.org';
    const roomB = '!room-b:example.org';
    const childSpaceId = '!child-space:example.org';

    test('全ルームが参加済みなら true', () {
      final space = _room(
        spaceId,
        isSpace: true,
        children: [_spaceChild(roomA), _spaceChild(roomB)],
      );
      final client = _clientWith({
        spaceId: space,
        roomA: _room(roomA),
        roomB: _room(roomB),
      });

      expect(hasAllKnownChildrenJoined(space, client), isTrue);
    });

    test('子が無いスペースは true', () {
      final space = _room(spaceId, isSpace: true);
      final client = _clientWith({spaceId: space});

      expect(hasAllKnownChildrenJoined(space, client), isTrue);
    });

    test('未参加ルームがあると false', () {
      final space = _room(
        spaceId,
        isSpace: true,
        children: [_spaceChild(roomA), _spaceChild(roomB)],
      );
      final client = _clientWith({
        spaceId: space,
        roomA: _room(roomA),
        roomB: _room(roomB, membership: Membership.invite),
      });

      expect(hasAllKnownChildrenJoined(space, client), isFalse);
    });

    test('ローカル SDK に存在しない子ルームがあると false', () {
      final space = _room(
        spaceId,
        isSpace: true,
        children: [_spaceChild(roomA), _spaceChild(roomB)],
      );
      final client = _clientWith({spaceId: space, roomA: _room(roomA)});

      expect(hasAllKnownChildrenJoined(space, client), isFalse);
    });

    test('未参加の子スペースがあると false', () {
      final space = _room(
        spaceId,
        isSpace: true,
        children: [_spaceChild(childSpaceId)],
      );
      final client = _clientWith({
        spaceId: space,
        childSpaceId: _room(
          childSpaceId,
          isSpace: true,
          membership: Membership.invite,
        ),
      });

      expect(hasAllKnownChildrenJoined(space, client), isFalse);
    });

    test('参加済み子スペース配下に未参加ルームがあると false', () {
      final space = _room(
        spaceId,
        isSpace: true,
        children: [_spaceChild(childSpaceId)],
      );
      final client = _clientWith({
        spaceId: space,
        childSpaceId: _room(
          childSpaceId,
          isSpace: true,
          children: [_spaceChild(roomA), _spaceChild(roomB)],
        ),
        roomA: _room(roomA),
      });

      expect(hasAllKnownChildrenJoined(space, client), isFalse);
    });

    test('参加済み子スペース配下も全ルーム参加済みなら true', () {
      final space = _room(
        spaceId,
        isSpace: true,
        children: [_spaceChild(childSpaceId)],
      );
      final client = _clientWith({
        spaceId: space,
        childSpaceId: _room(
          childSpaceId,
          isSpace: true,
          children: [_spaceChild(roomA), _spaceChild(roomB)],
        ),
        roomA: _room(roomA),
        roomB: _room(roomB),
      });

      expect(hasAllKnownChildrenJoined(space, client), isTrue);
    });

    test('自己参照の子スペースは無視する', () {
      final space = _room(
        spaceId,
        isSpace: true,
        children: [_spaceChild(spaceId), _spaceChild(roomA)],
      );
      final client = _clientWith({spaceId: space, roomA: _room(roomA)});

      expect(hasAllKnownChildrenJoined(space, client), isTrue);
    });
  });
}
