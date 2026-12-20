import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

/// roomToInfo / isVoiceRoom が読むプロパティだけを持つ Room のモック。
_MockRoom _mockRoom(
  String id, {
  Membership membership = Membership.join,
  bool isSpace = false,
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.getLocalizedDisplayname()).thenReturn(id);
  when(() => room.isSpace).thenReturn(isSpace);
  when(() => room.membership).thenReturn(membership);
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  when(() => room.spaceChildren).thenReturn(const []);
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  return room;
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  SpaceRoomInfo room(
    String id,
    String name, {
    bool voice = false,
    bool joined = true,
  }) => SpaceRoomInfo(id: id, name: name, isVoice: voice, joined: joined);

  group('buildChannelTree', () {
    test('直下のルームをテキスト / ボイスの既定カテゴリに分ける', () {
      final rooms = {
        '!a': room('!a', '一般'),
        '!b': room('!b', '作業通話', voice: true),
        '!c': room('!c', '雑談'),
      };
      final space = const SpaceRoomInfo(
        id: '!s',
        name: '開発チーム',
        isSpace: true,
        children: [
          SpaceChildRef('!a'),
          SpaceChildRef('!b'),
          SpaceChildRef('!c'),
        ],
      );
      final tree = buildChannelTree(space, (id) => rooms[id], l10n: l10n);
      expect(tree.map((c) => c.id), ['default:text', 'default:voice']);
      expect(tree.map((c) => c.name), ['テキストチャンネル', 'ボイスチャンネル']);
      expect(tree[0].channels.map((c) => c.name), ['一般', '雑談']);
      expect(tree[1].channels.single.kind, ChannelKind.voice);
    });

    test('order があるものを先に辞書順、残りは名前順に並べる', () {
      final rooms = {
        for (final (id, name) in [
          ('!1', 'zeta'),
          ('!2', 'alpha'),
          ('!3', 'Beta'),
          ('!4', 'gamma'),
        ])
          id: room(id, name),
      };
      final space = const SpaceRoomInfo(
        id: '!s',
        name: 's',
        isSpace: true,
        children: [
          SpaceChildRef('!1', order: 'b'),
          SpaceChildRef('!2'),
          SpaceChildRef('!3'),
          SpaceChildRef('!4', order: 'a'),
        ],
      );
      final names = buildChannelTree(
        space,
        (id) => rooms[id],
        l10n: l10n,
      )[0].channels.map((c) => c.name);
      expect(names, ['gamma', 'zeta', 'alpha', 'Beta']);
    });

    test('不正な order（制御文字・51 文字以上）は order なしとして扱う', () {
      final rooms = {'!1': room('!1', 'b'), '!2': room('!2', 'a')};
      final space = SpaceRoomInfo(
        id: '!s',
        name: 's',
        isSpace: true,
        children: [
          SpaceChildRef('!1', order: 'x' * 51),
          const SpaceChildRef('!2', order: '\n'),
        ],
      );
      final names = buildChannelTree(
        space,
        (id) => rooms[id],
        l10n: l10n,
      )[0].channels.map((c) => c.name);
      expect(names, ['a', 'b']);
    });

    test('子スペースはカテゴリになり、孫スペースは展開しない', () {
      final rooms = <String, SpaceRoomInfo>{
        '!sub': const SpaceRoomInfo(
          id: '!sub',
          name: 'バックエンド',
          isSpace: true,
          children: [SpaceChildRef('!api'), SpaceChildRef('!grand')],
        ),
        '!api': room('!api', 'api'),
        '!grand': const SpaceRoomInfo(
          id: '!grand',
          name: '孫',
          isSpace: true,
          children: [SpaceChildRef('!deep')],
        ),
        '!deep': room('!deep', 'deep'),
      };
      const space = SpaceRoomInfo(
        id: '!s',
        name: 's',
        isSpace: true,
        children: [SpaceChildRef('!sub')],
      );
      final tree = buildChannelTree(space, (id) => rooms[id], l10n: l10n);
      final sub = tree.firstWhere((c) => c.id == '!sub');
      expect(sub.name, 'バックエンド');
      expect(sub.channels.map((c) => c.name), ['api']);
      expect(
        tree.expand((c) => c.channels).any((c) => c.name == 'deep'),
        isFalse,
      );
    });

    test('知らないルーム・重複・自分自身は無視し、未参加ルームは設定で除外できる', () {
      final rooms = {
        '!a': room('!a', 'a'),
        '!u': room('!u', 'unjoined', joined: false),
      };
      const space = SpaceRoomInfo(
        id: '!s',
        name: 's',
        isSpace: true,
        children: [
          SpaceChildRef('!a'),
          SpaceChildRef('!a'),
          SpaceChildRef('!missing'),
          SpaceChildRef('!u'),
        ],
      );
      expect(
        buildChannelTree(
          space,
          (id) => rooms[id],
          l10n: l10n,
        )[0].channels.map((c) => c.roomId),
        ['!a', '!u'],
      );
      expect(
        buildChannelTree(
          space,
          (id) => rooms[id],
          includeUnjoined: false,
          l10n: l10n,
        )[0].channels.map((c) => c.roomId),
        ['!a'],
      );
    });
  });

  group('via と親スペース情報', () {
    test('直下チャンネルは m.space.child の via を引き継ぐ', () {
      final rooms = {'!a:example.org': room('!a:example.org', 'a')};
      const space = SpaceRoomInfo(
        id: '!s:example.org',
        name: 's',
        isSpace: true,
        children: [
          SpaceChildRef(
            '!a:example.org',
            via: ['hs.example.org', '', 'hs.example.org'],
          ),
        ],
      );
      final ch = buildChannelTree(
        space,
        (id) => rooms[id],
        l10n: l10n,
      )[0].channels.single;
      expect(ch.via, ['hs.example.org']);
      expect(ch.parentSpaceId, isNull);
      expect(ch.parentSpaceJoined, isTrue);
      expect(ch.parentSpaceVia, isEmpty);
    });

    test('未参加の子スペース配下チャンネルは親の情報も引き継ぐ', () {
      final rooms = <String, SpaceRoomInfo>{
        '!sub:example.org': const SpaceRoomInfo(
          id: '!sub:example.org',
          name: 'sub',
          isSpace: true,
          joined: false,
          children: [
            SpaceChildRef('!ch:example.org', via: ['child.example.org']),
          ],
        ),
        '!ch:example.org': room('!ch:example.org', 'ch', joined: false),
      };
      const space = SpaceRoomInfo(
        id: '!s:example.org',
        name: 's',
        isSpace: true,
        children: [
          SpaceChildRef('!sub:example.org', via: ['sub.example.org']),
        ],
      );
      final ch = buildChannelTree(
        space,
        (id) => rooms[id],
        l10n: l10n,
      ).firstWhere((c) => c.id == '!sub:example.org').channels.single;
      expect(ch.via, ['child.example.org']);
      expect(ch.parentSpaceId, '!sub:example.org');
      expect(ch.parentSpaceJoined, isFalse);
      expect(ch.parentSpaceVia, ['sub.example.org']);
    });

    test('参加済みの子スペース配下なら parentSpaceJoined は true', () {
      final rooms = <String, SpaceRoomInfo>{
        '!sub:example.org': const SpaceRoomInfo(
          id: '!sub:example.org',
          name: 'sub',
          isSpace: true,
          children: [SpaceChildRef('!ch:example.org')],
        ),
        '!ch:example.org': room('!ch:example.org', 'ch'),
      };
      const space = SpaceRoomInfo(
        id: '!s:example.org',
        name: 's',
        isSpace: true,
        children: [SpaceChildRef('!sub:example.org')],
      );
      final ch = buildChannelTree(
        space,
        (id) => rooms[id],
        l10n: l10n,
      ).firstWhere((c) => c.id == '!sub:example.org').channels.single;
      expect(ch.parentSpaceJoined, isTrue);
    });
  });

  group('spaceRoomInfo', () {
    test('招待済み（invite）のルームは joined: false で拾う', () {
      final invited = _mockRoom(
        '!invited:example.org',
        membership: Membership.invite,
      );
      final client = _MockClient();
      when(() => client.getRoomById(const RoomId('!invited:example.org')))
          .thenReturn(invited);

      final info = spaceRoomInfo(client, const {}, '!invited:example.org');
      expect(info, isNotNull);
      expect(info!.id, '!invited:example.org');
      expect(info.joined, isFalse);
    });

    test('招待中の子スペースでも階層 API があれば配下のチャンネルを出す', () {
      final invited = _mockRoom(
        '!sub:example.org',
        membership: Membership.invite,
        isSpace: true,
      );
      final client = _MockClient();
      when(() => client.getRoomById(any())).thenReturn(invited);
      // invite_state には m.space.child が含まれない想定（spaceChildren は空）。
      const hierarchy = {
        '!sub:example.org': SpaceRoomInfo(
          id: '!sub:example.org',
          name: 'sub',
          isSpace: true,
          joined: false,
          children: [
            SpaceChildRef('!ch:example.org', via: ['hs.example.org']),
          ],
        ),
        '!ch:example.org': SpaceRoomInfo(
          id: '!ch:example.org',
          name: 'ch',
          joined: false,
        ),
      };

      final info = spaceRoomInfo(client, hierarchy, '!sub:example.org');
      expect(info?.isSpace, isTrue);
      expect(info?.children, isNotEmpty);

      const space = SpaceRoomInfo(
        id: '!s:example.org',
        name: 's',
        isSpace: true,
        children: [
          SpaceChildRef('!sub:example.org', via: ['hs.example.org']),
        ],
      );
      final tree = buildChannelTree(
        space,
        (id) => spaceRoomInfo(client, hierarchy, id),
        l10n: l10n,
      );
      final sub = tree.firstWhere((c) => c.id == '!sub:example.org');
      expect(sub.channels.map((c) => c.roomId), ['!ch:example.org']);
    });

    test('SDK に知らないルームは階層 API の結果にフォールバックする', () {
      final client = _MockClient();
      when(() => client.getRoomById(any())).thenReturn(null);
      const hierarchy = {
        '!unknown:example.org': SpaceRoomInfo(
          id: '!unknown:example.org',
          name: 'unknown',
          joined: false,
        ),
      };

      final info = spaceRoomInfo(client, hierarchy, '!unknown:example.org');
      expect(info?.name, 'unknown');
      expect(info?.joined, isFalse);
    });
  });

  group('hierarchyChunkToInfo', () {
    test('childrenState の via を SpaceChildRef に引き継ぐ', () {
      final chunk = SpaceRoomsChunk$2(
        guestCanJoin: false,
        numJoinedMembers: 1,
        roomId: const RoomId('!sub:example.org'),
        roomType: 'm.space',
        worldReadable: false,
        childrenState: [
          ChildrenState(
            type: EventTypes.SpaceChild,
            content: {
              'via': ['hs.example.org'],
            },
            senderId: const UserId('@a:example.org'),
            stateKey: '!ch:example.org',
            originServerTs: DateTime.fromMillisecondsSinceEpoch(0),
          ),
        ],
      );

      final info = hierarchyChunkToInfo(chunk);
      expect(info.joined, isFalse);
      expect(info.children.single.roomId, '!ch:example.org');
      expect(info.children.single.via, ['hs.example.org']);
    });
  });
}
