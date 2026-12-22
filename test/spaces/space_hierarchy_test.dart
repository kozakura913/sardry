// スペース階層 API のページング（Issue #22）のテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/spaces/space_actions.dart';

class _MockClient extends Mock implements Client {}

const _spaceId = '!space:example.org';

SpaceRoomsChunk$2 _room(String id, {String? name}) => SpaceRoomsChunk$2(
  roomId: RoomId(id),
  name: name ?? id,
  guestCanJoin: false,
  numJoinedMembers: 1,
  worldReadable: false,
  childrenState: const [],
);

void main() {
  late _MockClient client;
  late CachedStreamController<({String roomId, StrippedStateEvent state})>
  roomStateController;

  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue('');
  });

  setUp(() {
    client = _MockClient();
    roomStateController = CachedStreamController();
    when(() => client.onRoomState).thenReturn(roomStateController);
    when(() => client.getRoomById(any())).thenReturn(null);
  });

  tearDown(() async {
    await roomStateController.close();
  });

  void stubPages(Map<String?, GetSpaceHierarchyResponse> pages) {
    when(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((inv) async {
      final from = inv.namedArguments[#from] as String?;
      final page = pages[from];
      if (page == null) throw StateError('unexpected from token: $from');
      return page;
    });
  }

  test('next_batch をたどって全ページのルームを取得する', () async {
    stubPages({
      null: GetSpaceHierarchyResponse(
        nextBatch: 'page2',
        rooms: [_room('!a:example.org'), _room('!b:example.org')],
      ),
      'page2': GetSpaceHierarchyResponse(rooms: [_room('!c:example.org')]),
    });

    final result = await fetchSpaceHierarchy(client, _spaceId);

    expect(result.keys, {'!a:example.org', '!b:example.org', '!c:example.org'});
    final captured = verify(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: captureAny(named: 'maxDepth'),
        limit: captureAny(named: 'limit'),
        from: captureAny(named: 'from'),
      ),
    ).captured;
    expect(captured, [2, 200, null, 2, 200, 'page2']);
  });

  test('複数ページに重複するルームは 1 件にまとめる', () async {
    stubPages({
      null: GetSpaceHierarchyResponse(
        nextBatch: 'page2',
        rooms: [_room('!a:example.org', name: 'first')],
      ),
      'page2': GetSpaceHierarchyResponse(
        rooms: [
          _room('!a:example.org', name: 'second'),
          _room('!b:example.org'),
        ],
      ),
    });

    final result = await fetchSpaceHierarchy(client, _spaceId);

    expect(result.keys, {'!a:example.org', '!b:example.org'});
    expect(result['!a:example.org']!.name, 'first');
  });

  test('同じ next_batch が返っても無限ループせず取得済み結果を返す', () async {
    stubPages({
      null: GetSpaceHierarchyResponse(
        nextBatch: 'loop',
        rooms: [_room('!a:example.org')],
      ),
      'loop': GetSpaceHierarchyResponse(
        nextBatch: 'loop',
        rooms: [_room('!b:example.org')],
      ),
    });

    final result = await fetchSpaceHierarchy(client, _spaceId);

    expect(result.keys, {'!a:example.org', '!b:example.org'});
    verify(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).called(2);
  });

  test('ページ数が上限に達したら打ち切る', () async {
    var pageCount = 0;
    when(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((inv) async {
      pageCount++;
      return GetSpaceHierarchyResponse(
        nextBatch: 'page$pageCount',
        rooms: [_room('!room$pageCount:example.org')],
      );
    });

    final result = await fetchSpaceHierarchy(client, _spaceId, maxPages: 3);

    expect(result.length, 3);
    expect(pageCount, 3);
  });

  test('途中ページのエラーで取得済みの結果を返す', () async {
    when(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((inv) async {
      final from = inv.namedArguments[#from] as String?;
      if (from == null) {
        return GetSpaceHierarchyResponse(
          nextBatch: 'page2',
          rooms: [_room('!a:example.org')],
        );
      }
      throw Exception('server error');
    });

    final result = await fetchSpaceHierarchy(client, _spaceId);

    expect(result.keys, {'!a:example.org'});
  });

  test('shouldContinue が false を返したら次のページを取得しない', () async {
    var requests = 0;
    when(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((inv) async {
      requests++;
      return GetSpaceHierarchyResponse(
        nextBatch: 'page${requests + 1}',
        rooms: [_room('!page$requests:example.org')],
      );
    });

    var checks = 0;
    final result = await fetchSpaceHierarchy(
      client,
      _spaceId,
      shouldContinue: () => checks++ == 0,
    );

    expect(requests, 1);
    expect(result.keys, {'!page1:example.org'});
  });

  test('1 ページ目から失敗した場合は例外を呼び出し側へ伝える', () async {
    when(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((_) async => throw Exception('server error'));

    await expectLater(fetchSpaceHierarchy(client, _spaceId), throwsException);
  });

  test('プロバイダーは途中ページのエラーでも取得済みの結果を返す', () async {
    when(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((inv) async {
      final from = inv.namedArguments[#from] as String?;
      if (from == null) {
        return GetSpaceHierarchyResponse(
          nextBatch: 'page2',
          rooms: [_room('!a:example.org')],
        );
      }
      throw Exception('server error');
    });
    final container = ProviderContainer(
      overrides: [clientProvider.overrideWithValue(client)],
    );
    addTearDown(container.dispose);

    final result = await container.read(
      spaceHierarchyProvider(_spaceId).future,
    );

    expect(result.keys, {'!a:example.org'});
  });

  test('プロバイダーが破棄されたら次のページを取得しない', () async {
    final firstPage = Completer<GetSpaceHierarchyResponse>();
    var requests = 0;
    when(
      () => client.getSpaceHierarchy(
        any(),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((inv) async {
      requests++;
      final from = inv.namedArguments[#from] as String?;
      if (from == null) return firstPage.future;
      return GetSpaceHierarchyResponse(rooms: [_room('!b:example.org')]);
    });
    final container = ProviderContainer(
      overrides: [clientProvider.overrideWithValue(client)],
    );
    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(requests, 1);

    sub.close();
    container.dispose();
    firstPage.complete(
      GetSpaceHierarchyResponse(
        nextBatch: 'page2',
        rooms: [_room('!a:example.org')],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(requests, 1);
  });
}
