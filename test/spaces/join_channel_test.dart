// サイドバーからのチャンネル参加（Issue #99）のテスト。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart' as lg;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_tree.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _FakeDb extends Fake implements DatabaseApi {}

const _roomId = '!ch:example.org';

/// join として扱う同期イベント。
SyncUpdate joinedSync(String roomId) => SyncUpdate(
  nextBatch: 'x',
  rooms: RoomsUpdate(join: {roomId: JoinedRoomUpdate()}),
);

void main() {
  late _MockClient client;
  late Client syncClient;

  setUpAll(() {
    registerFallbackValue(<String>[]);
    registerFallbackValue(const RoomId('!fallback:example.org'));
  });

  setUp(() {
    client = _MockClient();
    // onSync は本物のブロードキャストストリームを使う。
    syncClient = Client('join-channel-test', database: _FakeDb());
    when(() => client.onSync).thenReturn(syncClient.onSync);
    when(() => client.getRoomById(any())).thenReturn(null);
  });

  /// joinRoom の呼び出しを記録し、参加後に同期イベントを流す。
  List<({String id, List<String>? via})> recordJoins() {
    final calls = <({String id, List<String>? via})>[];
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((inv) async {
          final id = inv.positionalArguments.first as String;
          calls.add((id: id, via: inv.namedArguments[#via] as List<String>?));
          syncClient.onSync.add(joinedSync(id));
          return RoomId(id);
        });
    return calls;
  }

  test('未参加チャンネルへの参加時に m.space.child の via を渡す', () async {
    recordJoins();
    const ch = ChannelEntry(
      roomId: _roomId,
      name: 'ch',
      kind: ChannelKind.text,
      joined: false,
      via: ['hs.example.org', 'hs.example.org'],
    );

    await joinChannel(client, ch);

    final via =
        verify(() => client.joinRoom(_roomId, via: captureAny(named: 'via')))
                .captured
                .single
            as List<String>?;
    expect(via, ['hs.example.org']);
  });

  test('via が空なら `!id:server` のドメイン部を via に使う', () async {
    recordJoins();
    const ch = ChannelEntry(
      roomId: _roomId,
      name: 'ch',
      kind: ChannelKind.text,
      joined: false,
    );

    await joinChannel(client, ch);

    final via =
        verify(() => client.joinRoom(_roomId, via: captureAny(named: 'via')))
                .captured
                .single
            as List<String>?;
    expect(via, ['example.org']);
  });

  test('Room v12 形式（`:` なし）の ID では via を渡さない', () async {
    recordJoins();
    const id = '!opaqueRoomId';
    const ch = ChannelEntry(
      roomId: id,
      name: 'ch',
      kind: ChannelKind.text,
      joined: false,
    );

    await joinChannel(client, ch);

    final via =
        verify(() => client.joinRoom(id, via: captureAny(named: 'via')))
                .captured
                .single
            as List<String>?;
    expect(via, isNull);
  });

  test('未参加の子スペース配下では親スペース → チャンネルの順に参加する', () async {
    final calls = recordJoins();
    const ch = ChannelEntry(
      roomId: _roomId,
      name: 'ch',
      kind: ChannelKind.text,
      joined: false,
      via: ['child.example.org'],
      parentSpaceId: '!sub:example.org',
      parentSpaceJoined: false,
      parentSpaceVia: ['sub.example.org'],
    );

    await joinChannel(client, ch);

    expect(calls.map((c) => c.id), ['!sub:example.org', _roomId]);
    expect(calls.map((c) => c.via), [
      ['sub.example.org'],
      ['child.example.org'],
    ]);
  });

  test('親スペースの参加が失敗しても子チャンネルの参加は試みる', () async {
    recordJoins();
    when(() => client.joinRoom('!sub:example.org', via: any(named: 'via')))
        .thenThrow(Exception('forbidden'));
    const ch = ChannelEntry(
      roomId: _roomId,
      name: 'ch',
      kind: ChannelKind.text,
      joined: false,
      via: ['child.example.org'],
      parentSpaceId: '!sub:example.org',
      parentSpaceJoined: false,
      parentSpaceVia: ['sub.example.org'],
    );

    await joinChannel(client, ch);

    verify(() => client.joinRoom(_roomId, via: any(named: 'via'))).called(1);
  });

  test('join 後にローカルで参加済みなら同期を待たずに完了する', () async {
    final room = _MockRoom();
    when(() => room.membership).thenReturn(Membership.join);
    var joined = false;
    when(() => client.getRoomById(any()))
        .thenAnswer((_) => joined ? room : null);
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((inv) async {
          joined = true;
          return RoomId(inv.positionalArguments.first as String);
        });
    // 同期は流さない。参加済みならこれを待ってはいけない。
    const ch = ChannelEntry(
      roomId: _roomId,
      name: 'ch',
      kind: ChannelKind.text,
      joined: false,
      via: ['example.org'],
    );

    await expectLater(
      joinChannel(client, ch).timeout(const Duration(seconds: 2)),
      completes,
    );
  });

  test('同期の購読は joinRoom より前に行われる', () async {
    final startedAt = DateTime.now();
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((inv) async {
          final id = inv.positionalArguments.first as String;
          // join の応答より先に sync が届いた状況を再現する。
          syncClient.onSync.add(joinedSync(id));
          return RoomId(id);
        });

    await joinRoomAndWait(
      client,
      _roomId,
      // 購読が join 後だとこのイベントを取りこぼし、タイムアウトまで待つ。
      syncTimeout: const Duration(seconds: 10),
    );

    expect(
      DateTime.now().difference(startedAt),
      lessThan(const Duration(seconds: 2)),
    );
  });

  test('同期が来なくてもタイムアウトしてハングしない', () async {
    when(() => client.joinRoom(any(), via: any(named: 'via'))).thenAnswer(
      (inv) async => RoomId(inv.positionalArguments.first as String),
    );

    await expectLater(
      joinRoomAndWait(
        client,
        _roomId,
        syncTimeout: const Duration(milliseconds: 20),
      ).timeout(const Duration(seconds: 2)),
      completes,
    );
  });

  test('join 中に onSync がエラーになっても未処理例外を出さず完了する', () async {
    final joinCompleter = Completer<RoomId>();
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((_) => joinCompleter.future);
    final records = <lg.LogRecord>[];
    final logSub = lg.Logger.root.onRecord.listen(records.add);
    addTearDown(logSub.cancel);

    final errors = <Object>[];
    await runZonedGuarded(() async {
      final future = joinRoomAndWait(
        client,
        _roomId,
        syncTimeout: const Duration(seconds: 2),
      );
      // join の応答前に onSync をエラーにする（クライアント破棄などを想定）。
      syncClient.onSync.addError(StateError('sync failed'));
      await Future<void>.delayed(Duration.zero);
      joinCompleter.complete(const RoomId(_roomId));
      expect(await future, const RoomId(_roomId));
    }, (e, _) => errors.add(e));

    expect(errors, isEmpty);
    expect(
      records.any(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('ルーム $_roomId の参加を確認できませんでした'),
      ),
      isTrue,
    );
  });

  test('join 中に onSync が閉じられても未処理例外を出さず完了する', () async {
    final joinCompleter = Completer<RoomId>();
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((_) => joinCompleter.future);
    final records = <lg.LogRecord>[];
    final logSub = lg.Logger.root.onRecord.listen(records.add);
    addTearDown(logSub.cancel);

    final errors = <Object>[];
    await runZonedGuarded(() async {
      final future = joinRoomAndWait(
        client,
        _roomId,
        syncTimeout: const Duration(seconds: 2),
      );
      // join の応答前に onSync を閉じる。
      final closed = syncClient.onSync.close();
      await Future<void>.delayed(Duration.zero);
      joinCompleter.complete(const RoomId(_roomId));
      expect(await future, const RoomId(_roomId));
      await closed;
    }, (e, _) => errors.add(e));

    expect(errors, isEmpty);
    expect(
      records.any(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('ルーム $_roomId の参加を確認できませんでした'),
      ),
      isTrue,
    );
  });

  test('子チャンネルの参加失敗は例外として伝播する', () async {
    when(() => client.joinRoom(_roomId, via: any(named: 'via')))
        .thenThrow(Exception('forbidden'));
    const ch = ChannelEntry(
      roomId: _roomId,
      name: 'ch',
      kind: ChannelKind.text,
      joined: false,
    );

    await expectLater(joinChannel(client, ch), throwsA(isA<Exception>()));
  });

  group('resolveJoinVia', () {
    test('via の空文字・重複を落とす', () {
      expect(
        resolveJoinVia(_roomId, const ['', 'hs.example.org', 'hs.example.org']),
        ['hs.example.org'],
      );
    });

    test('ポート付きサーバー名は : 以降をそのまま使う', () {
      expect(resolveJoinVia('!id:example.org:8448', const []), [
        'example.org:8448',
      ]);
    });

    test('ドメイン部が空・エイリアス・Room v12 形式では null', () {
      expect(resolveJoinVia('!id:', const []), isNull);
      expect(resolveJoinVia('#alias:example.org', const []), isNull);
      expect(resolveJoinVia('!opaqueRoomId', const []), isNull);
    });
  });
}
