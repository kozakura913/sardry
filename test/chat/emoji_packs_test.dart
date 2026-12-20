// 画像パック（stable / legacy）の解釈と、ルームごとの収集のテスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/app_config.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

const _roomId = RoomId('!room:example.org');

Map<String, Object?> _image(
  String url, {
  String? body,
  List<String>? usage,
  Map<String, Object?>? info,
}) => {'url': url, 'body': ?body, 'usage': ?usage, 'info': ?info};

void main() {
  group('parseEmojiPack', () {
    test('stable の images を読む', () {
      final pack = parseEmojiPack(
        {
          'pack': {
            'display_name': 'My Pack',
            'avatar_url': 'mxc://example.org/pack',
          },
          'images': {
            'wave': _image(
              'mxc://example.org/wave',
              body: 'waving hand',
              info: {'w': 64, 'h': 32, 'mimetype': 'image/webp'},
            ),
            'smile': _image('mxc://example.org/smile'),
          },
        },
        id: 'room|',
        slug: 'room',
      )!;

      expect(pack.displayName, 'My Pack');
      expect(pack.slug, 'room');
      expect(pack.avatar, Uri.parse('mxc://example.org/pack'));
      expect(pack.images, hasLength(2));

      final wave = pack.images.first;
      expect(wave.shortcode, 'wave');
      expect(wave.body, 'waving hand');
      expect(wave.width, 64);
      expect(wave.height, 32);
      expect(wave.animated, isFalse, reason: '静的な WebP はアニメーション扱いしない');
      expect(wave.aspectRatio, 2);
      expect(wave.semanticsLabel, 'waving hand');
    });

    test('legacy の emoticons はキーの前後の : を除く', () {
      final pack = parseEmojiPack(
        {
          'emoticons': {
            ':wave:': _image('mxc://example.org/wave'),
            'no-colon': _image('mxc://example.org/no'),
          },
        },
        id: 'legacy',
        slug: 'room',
        fallbackDisplayName: 'Legacy Room',
      )!;

      expect(pack.displayName, 'Legacy Room');
      expect(pack.images.map((e) => e.shortcode), ['wave', 'no-colon']);
    });

    test('legacy の short（shortcode -> url）を読む', () {
      final pack = parseEmojiPack(
        {
          'short': {
            ':cat:': 'mxc://example.org/cat',
            'dog': 'mxc://example.org/dog',
          },
        },
        id: 'legacy-short',
        slug: 'room',
      )!;

      expect(pack.images.map((e) => e.shortcode), ['cat', 'dog']);
      expect(pack.images.first.mxc, Uri.parse('mxc://example.org/cat'));
    });

    test('usage はパック側・画像側の両方を見て emoticon だけ残す', () {
      final pack = parseEmojiPack(
        {
          'pack': {
            'usage': ['sticker'],
          },
          'images': {
            'sticker-only': _image('mxc://example.org/a'),
            'both': _image('mxc://example.org/b', usage: ['emoticon']),
          },
        },
        id: 'usage',
        slug: 'room',
      )!;

      expect(pack.images.map((e) => e.shortcode), ['both']);

      final emoticonPack = parseEmojiPack(
        {
          'pack': {
            'usage': ['emoticon'],
          },
          'images': {
            'inherits': _image('mxc://example.org/c'),
            'empty-is-both': _image('mxc://example.org/d', usage: []),
            'sticker-image': _image('mxc://example.org/e', usage: ['sticker']),
          },
        },
        id: 'usage2',
        slug: 'room',
      )!;

      expect(emoticonPack.images.map((e) => e.shortcode), [
        'inherits',
        'empty-is-both',
      ]);
    });

    test('usage 未指定は両方扱う', () {
      final pack = parseEmojiPack(
        {
          'images': {'a': _image('mxc://example.org/a')},
        },
        id: 'none',
        slug: 'room',
      )!;
      expect(pack.images, hasLength(1));
    });

    test('不正な URL・shortcode・壊れたエントリは 1 件ずつスキップする', () {
      final pack = parseEmojiPack(
        {
          'images': {
            'ok': _image('mxc://example.org/ok'),
            'https': _image('https://example.org/evil.png'),
            'empty-scheme': _image('example.org/no-scheme'),
            'bad shortcode!': _image('mxc://example.org/bad'),
            'broken': 'not-a-map',
            'missing-url': {'body': 'no url'},
          },
        },
        id: 'invalid',
        slug: 'room',
      )!;

      expect(pack.images.map((e) => e.shortcode), ['ok']);
    });

    test('壊れた JSON（Map でない）は null', () {
      expect(parseEmojiPack(null, id: 'x', slug: 'room'), isNull);
      expect(
        parseEmojiPack(['not', 'a', 'map'], id: 'x', slug: 'room'),
        isNull,
      );
      expect(
        parseEmojiPack({'images': 'nope'}, id: 'x', slug: 'room')!.images,
        isEmpty,
      );
    });

    test('animated は is_animated と gif/apng の mimetype で判定する', () {
      EmojiImage parse(String code, Map<String, Object?> info) =>
          parseEmojiPack(
            {
              'images': {code: _image('mxc://example.org/$code', info: info)},
            },
            id: code,
            slug: 'room',
          )!.images.single;

      expect(parse('a', {'is_animated': true}).animated, isTrue);
      expect(
        parse('a2', {'org.matrix.msc4230.is_animated': true}).animated,
        isTrue,
      );
      expect(parse('b', {'mimetype': 'image/gif'}).animated, isTrue);
      expect(
        parse('c', {'mimetype': 'image/APNG; charset=binary'}).animated,
        isTrue,
      );
      expect(parse('d', {'mimetype': 'image/png'}).animated, isFalse);
      expect(parse('e', {'mimetype': 'image/webp'}).animated, isFalse);
      expect(parse('f', {'w': 0, 'h': -1}).width, isNull);
    });
  });

  group('parseSenderEmotes', () {
    test('formatted_body の img[data-mx-emoticon] を読む', () {
      final emotes = parseSenderEmotes(
        '<p>hello <img data-mx-emoticon src="mxc://example.org/cat" '
        'alt="a cat" title="cat"> world</p>',
      );

      expect(emotes.isNotEmpty, isTrue);
      expect(emotes.has('cat'), isTrue);
      final cursor = emotes.cursor();
      final image = cursor.take('cat')!;
      expect(image.mxc, Uri.parse('mxc://example.org/cat'));
      expect(image.body, 'a cat');
      expect(cursor.take('cat'), isNull);
    });

    test('title がなければ alt の shortcode を使う', () {
      final emotes = parseSenderEmotes(
        '<img data-mx-emoticon src="mxc://example.org/dog" alt=":dog:">',
      );
      expect(emotes.has('dog'), isTrue);
    });

    test('data-mx-emoticon なし・mxc 以外・shortcode なしは無視する', () {
      final emotes = parseSenderEmotes(
        '<img src="mxc://example.org/a" title="a">'
        '<img data-mx-emoticon src="https://example.org/b" title="b">'
        '<img data-mx-emoticon src="mxc://example.org/c" alt="a cat">',
      );
      expect(emotes.isNotEmpty, isFalse);
    });

    test('空の formatted_body は空のセット', () {
      expect(parseSenderEmotes(null).isNotEmpty, isFalse);
      expect(parseSenderEmotes('').isNotEmpty, isFalse);
      expect(parseSenderEmotes('<p>hello</p>').isNotEmpty, isFalse);
    });

    test('mx-reply の引用内の img[data-mx-emoticon] は無視し、本文側だけを採用する', () {
      final emotes = parseSenderEmotes(
        '<mx-reply><blockquote>'
        '<a href="https://matrix.to/#/!room:example.org/\$quoted">'
        'In reply to</a>'
        '<img data-mx-emoticon src="mxc://example.org/quoted" title="wave">'
        '</blockquote></mx-reply>'
        '<p>hello <img data-mx-emoticon '
        'src="mxc://example.org/body" title="wave"></p>',
      );

      expect(emotes.isNotEmpty, isTrue);
      final cursor = emotes.cursor();
      final image = cursor.take('wave')!;
      expect(image.mxc, Uri.parse('mxc://example.org/body'));
      expect(cursor.take('wave'), isNull);
    });
  });

  group('EmojiCatalog', () {
    EmojiPack pack(String slug, Map<String, String> images) => EmojiPack(
      id: slug,
      slug: slug,
      displayName: slug,
      images: [
        for (final entry in images.entries)
          EmojiImage(
            shortcode: entry.key,
            mxc: Uri.parse(entry.value),
            packId: slug,
            packDisplayName: slug,
          ),
      ],
    );

    test('重複 shortcode は収集順で先勝ち', () {
      final catalog = EmojiCatalog([
        pack('first', {'wave': 'mxc://example.org/first'}),
        pack('second', {'wave': 'mxc://example.org/second'}),
      ]);

      expect(
        catalog.resolve('wave')!.mxc,
        Uri.parse('mxc://example.org/first'),
      );
      expect(
        catalog.resolve('wave', pack: 'second')!.mxc,
        Uri.parse('mxc://example.org/second'),
      );
    });

    test(':pack~name: でパックを指定して解決できる', () {
      final catalog = EmojiCatalog([
        pack('my-pack', {'wave': 'mxc://example.org/my-wave'}),
        pack('other', {'wave': 'mxc://example.org/other-wave'}),
      ]);

      expect(
        catalog.resolve('wave', pack: 'my-pack')!.mxc,
        Uri.parse('mxc://example.org/my-wave'),
      );
      expect(catalog.resolve('wave', pack: 'missing'), isNull);
      expect(catalog.resolve('missing'), isNull);
    });

    test('mxc から逆引きでき、shortcodes を返す', () {
      final catalog = EmojiCatalog([
        pack('p', {'a': 'mxc://example.org/a'}),
      ]);
      expect(
        catalog.resolveByMxc(Uri.parse('mxc://example.org/a'))!.shortcode,
        'a',
      );
      expect(catalog.resolveByMxc(Uri.parse('mxc://example.org/b')), isNull);
      expect(catalog.shortcodes, {'a'});
      expect(EmojiCatalog.empty.isEmpty, isTrue);
      expect(EmojiCatalog.empty.signature, isEmpty);
    });

    test('signature は内容が同じなら同じで、画像が変わると変わる', () {
      final a = EmojiCatalog([
        pack('p', {'a': 'mxc://example.org/a'}),
      ]);
      final b = EmojiCatalog([
        pack('p', {'a': 'mxc://example.org/a'}),
      ]);
      final c = EmojiCatalog([
        pack('p', {'a': 'mxc://example.org/c'}),
      ]);
      expect(a.signature, b.signature);
      expect(c.signature, isNot(a.signature));
    });

    test('signature はパック指定側の画像変更も検出する', () {
      EmojiCatalog build(String second) => EmojiCatalog([
        pack('first', {'wave': 'mxc://example.org/first'}),
        pack('second', {'wave': second}),
      ]);

      expect(
        build('mxc://example.org/second-a').signature,
        isNot(build('mxc://example.org/second-b').signature),
      );
    });

    test('slugifyPackName は ASCII 以外を区切りにする', () {
      expect(slugifyPackName('My Pack!'), 'my_pack');
      expect(slugifyPackName('de.sorunome.discord'), 'de_sorunome_discord');
      expect(slugifyPackName('日本語'), isEmpty);
      expect(slugifyPackName('  --  '), isEmpty);
    });
  });

  group('touchesEmojiPacks', () {
    MatrixEvent event(
      String type, {
      String? stateKey,
      Map<String, Object?> content = const {},
    }) => MatrixEvent(
      type: type,
      content: content,
      senderId: const UserId('@alice:example.org'),
      stateKey: stateKey,
      eventId: const EventId(r'$event'),
      originServerTs: DateTime.utc(2026),
    );

    SyncUpdate syncWithTimeline(MatrixEvent timelineEvent) => SyncUpdate(
      nextBatch: 's',
      rooms: RoomsUpdate(
        join: {
          '!room:example.org': JoinedRoomUpdate(
            timeline: TimelineUpdate(events: [timelineEvent]),
          ),
        },
      ),
    );

    test('timeline の画像パック state 変更を検出する', () {
      expect(
        touchesEmojiPacks(
          syncWithTimeline(
            event(AppConfig.imagePackEventType, stateKey: 'cats'),
          ),
          userId: '@me:example.org',
        ),
        isTrue,
      );
    });

    test('timeline の m.space.child を検出する', () {
      expect(
        touchesEmojiPacks(
          syncWithTimeline(
            event(EventTypes.SpaceChild, stateKey: '!child:example.org'),
          ),
          userId: '@me:example.org',
        ),
        isTrue,
      );
    });

    test('ルーム退出の sync を検出する', () {
      expect(
        touchesEmojiPacks(
          SyncUpdate(
            nextBatch: 's',
            rooms: RoomsUpdate(leave: {'!pack:example.org': LeftRoomUpdate()}),
          ),
          userId: '@me:example.org',
        ),
        isTrue,
      );
    });

    test('画像パック account data の変更を検出する', () {
      expect(
        touchesEmojiPacks(
          SyncUpdate(
            nextBatch: 's',
            accountData: [
              BasicEvent(
                type: AppConfig.imagePackRoomsAccountDataType,
                content: const {},
              ),
            ],
          ),
          userId: '@me:example.org',
        ),
        isTrue,
      );
    });

    test('無関係なメッセージだけなら false', () {
      expect(
        touchesEmojiPacks(
          syncWithTimeline(event('m.room.message')),
          userId: '@me:example.org',
        ),
        isFalse,
      );
    });
  });

  group('emojiCatalogProvider', () {
    late _MockClient client;
    late _MockRoom room;

    setUp(() {
      client = _MockClient();
      room = _MockRoom();
      when(() => client.getRoomById(any())).thenReturn(null);
      when(() => client.getRoomById(_roomId)).thenReturn(room);
      when(() => client.rooms).thenReturn([]);
      when(() => client.accountData).thenReturn({});
      when(() => room.id).thenReturn(_roomId);
      when(() => room.membership).thenReturn(Membership.join);
      when(() => room.spaceParents).thenReturn([]);
      when(() => room.states).thenReturn({});
      when(() => room.getLocalizedDisplayname()).thenReturn('Room');
      when(() => room.avatar).thenReturn(null);
    });

    ProviderContainer container() {
      final c = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          emojiPackRevisionProvider.overrideWith((ref) => Stream.value(0)),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('参照先のルームが無い m.image_pack.rooms はスキップする', () {
      when(() => client.accountData).thenReturn({
        AppConfig.imagePackRoomsAccountDataType: BasicEvent(
          type: AppConfig.imagePackRoomsAccountDataType,
          content: {
            'rooms': {
              '!missing:example.org': {'': <String, Object?>{}},
            },
          },
        ),
      });

      final catalog = container().read(emojiCatalogProvider(_roomId));
      expect(catalog.isEmpty, isTrue);
    });

    test('現在のルームの stable / legacy パックを集める', () {
      when(() => room.states).thenReturn({
        AppConfig.imagePackEventType: {
          '': StrippedStateEvent(
            type: AppConfig.imagePackEventType,
            stateKey: '',
            senderId: const UserId('@alice:example.org'),
            content: {
              'pack': {'display_name': 'Stable Pack'},
              'images': {'wave': _image('mxc://example.org/stable-wave')},
            },
          ),
        },
        AppConfig.legacyRoomEmotesEventType: {
          'extra': StrippedStateEvent(
            type: AppConfig.legacyRoomEmotesEventType,
            stateKey: 'extra',
            senderId: const UserId('@alice:example.org'),
            content: {
              'emoticons': {':legacy:': _image('mxc://example.org/legacy')},
            },
          ),
        },
      });

      final catalog = container().read(emojiCatalogProvider(_roomId));
      expect(
        catalog.resolve('wave')!.mxc,
        Uri.parse('mxc://example.org/stable-wave'),
      );
      expect(
        catalog.resolve('legacy')!.mxc,
        Uri.parse('mxc://example.org/legacy'),
      );
      expect(catalog.resolve('wave', pack: 'stable_pack'), isNotNull);
      expect(catalog.resolve('legacy', pack: 'extra'), isNotNull);
    });

    test('stable の個人パック m.image_pack を読む', () {
      when(() => client.accountData).thenReturn({
        AppConfig.imagePackAccountDataType: BasicEvent(
          type: AppConfig.imagePackAccountDataType,
          content: {
            'pack': {'display_name': 'My Emoji'},
            'images': {'mine': _image('mxc://example.org/mine')},
          },
        ),
      });

      final catalog = container().read(emojiCatalogProvider(_roomId));
      expect(catalog.resolve('mine')!.mxc, Uri.parse('mxc://example.org/mine'));
    });

    test('個人パックはルームのパックより優先される', () {
      when(() => client.accountData).thenReturn({
        AppConfig.legacyUserEmotesAccountDataType: BasicEvent(
          type: AppConfig.legacyUserEmotesAccountDataType,
          content: {
            'pack': {'display_name': 'Mine'},
            'images': {'wave': _image('mxc://example.org/user-wave')},
          },
        ),
      });
      when(() => room.states).thenReturn({
        AppConfig.imagePackEventType: {
          '': StrippedStateEvent(
            type: AppConfig.imagePackEventType,
            stateKey: '',
            senderId: const UserId('@alice:example.org'),
            content: {
              'pack': {'display_name': 'Room Pack'},
              'images': {'wave': _image('mxc://example.org/room-wave')},
            },
          ),
        },
      });

      final catalog = container().read(emojiCatalogProvider(_roomId));
      expect(
        catalog.resolve('wave')!.mxc,
        Uri.parse('mxc://example.org/user-wave'),
      );
    });

    test('m.image_pack.rooms の参照先パックを集める', () {
      const packRoomId = RoomId('!pack:example.org');
      final packRoom = _MockRoom();
      when(() => client.accountData).thenReturn({
        AppConfig.imagePackRoomsAccountDataType: BasicEvent(
          type: AppConfig.imagePackRoomsAccountDataType,
          content: {
            'rooms': {
              packRoomId: {'': <String, Object?>{}},
            },
          },
        ),
      });
      when(() => client.getRoomById(packRoomId)).thenReturn(packRoom);
      when(() => packRoom.id).thenReturn(packRoomId);
      when(() => packRoom.membership).thenReturn(Membership.join);
      when(() => packRoom.getLocalizedDisplayname()).thenReturn('Pack Room');
      when(() => packRoom.avatar).thenReturn(null);
      when(() => packRoom.states).thenReturn({
        AppConfig.imagePackEventType: {
          '': StrippedStateEvent(
            type: AppConfig.imagePackEventType,
            stateKey: '',
            senderId: const UserId('@alice:example.org'),
            content: {
              'pack': {'display_name': 'References'},
              'images': {'ref': _image('mxc://example.org/referenced')},
            },
          ),
        },
      });

      final catalog = container().read(emojiCatalogProvider(_roomId));
      expect(
        catalog.resolve('ref')!.mxc,
        Uri.parse('mxc://example.org/referenced'),
      );
    });

    test('canonical space のパックを読む', () {
      const spaceId = RoomId('!space:example.org');
      final space = _MockRoom();
      when(() => space.id).thenReturn(spaceId);
      when(() => space.isSpace).thenReturn(true);
      when(() => space.membership).thenReturn(Membership.join);
      when(() => space.spaceParents).thenReturn([]);
      when(() => space.getLocalizedDisplayname()).thenReturn('Space');
      when(() => space.avatar).thenReturn(null);
      when(() => space.states).thenReturn({
        EventTypes.SpaceChild: {
          _roomId: StrippedStateEvent(
            type: EventTypes.SpaceChild,
            stateKey: _roomId,
            senderId: const UserId('@alice:example.org'),
            content: {
              'via': ['example.org'],
            },
          ),
        },
        AppConfig.imagePackEventType: {
          '': StrippedStateEvent(
            type: AppConfig.imagePackEventType,
            stateKey: '',
            senderId: const UserId('@alice:example.org'),
            content: {
              'pack': {'display_name': 'Space Pack'},
              'images': {'space_wave': _image('mxc://example.org/space')},
            },
          ),
        },
      });
      when(() => client.rooms).thenReturn([space]);
      when(() => client.getRoomById(spaceId)).thenReturn(space);

      final catalog = container().read(emojiCatalogProvider(_roomId));
      expect(
        catalog.resolve('space_wave')!.mxc,
        Uri.parse('mxc://example.org/space'),
      );
    });

    test('同じ名前のパックでも slug は重複しない', () {
      const spaceId = RoomId('!space:example.org');
      final space = _MockRoom();
      when(() => space.id).thenReturn(spaceId);
      when(() => space.isSpace).thenReturn(true);
      when(() => space.membership).thenReturn(Membership.join);
      when(() => space.spaceParents).thenReturn([]);
      when(() => space.getLocalizedDisplayname()).thenReturn('Space');
      when(() => space.avatar).thenReturn(null);
      when(() => space.states).thenReturn({
        EventTypes.SpaceChild: {
          _roomId: StrippedStateEvent(
            type: EventTypes.SpaceChild,
            stateKey: _roomId,
            senderId: const UserId('@alice:example.org'),
            content: {
              'via': ['example.org'],
            },
          ),
        },
        AppConfig.imagePackEventType: {
          '': StrippedStateEvent(
            type: AppConfig.imagePackEventType,
            stateKey: '',
            senderId: const UserId('@alice:example.org'),
            content: {
              'pack': {'display_name': 'Same'},
              'images': {'space_one': _image('mxc://example.org/space-one')},
            },
          ),
        },
      });
      when(() => client.rooms).thenReturn([space]);
      when(() => client.getRoomById(spaceId)).thenReturn(space);
      when(() => room.states).thenReturn({
        AppConfig.imagePackEventType: {
          '': StrippedStateEvent(
            type: AppConfig.imagePackEventType,
            stateKey: '',
            senderId: const UserId('@alice:example.org'),
            content: {
              'pack': {'display_name': 'Same'},
              'images': {'room_one': _image('mxc://example.org/room-one')},
            },
          ),
        },
      });

      final catalog = container().read(emojiCatalogProvider(_roomId));
      expect(catalog.resolve('room_one', pack: 'same'), isNotNull);
      expect(catalog.resolve('space_one', pack: 'same-2'), isNotNull);
    });

    test('state_key にドットがあるパックも slug で参照できる', () {
      when(() => room.states).thenReturn({
        AppConfig.imagePackEventType: {
          'de.sorunome.mx-puppet-bridge.discord': StrippedStateEvent(
            type: AppConfig.imagePackEventType,
            stateKey: 'de.sorunome.mx-puppet-bridge.discord',
            senderId: const UserId('@alice:example.org'),
            content: {
              'images': {'bridge': _image('mxc://example.org/bridge')},
            },
          ),
        },
      });

      final catalog = container().read(emojiCatalogProvider(_roomId));
      expect(
        catalog.resolve('bridge', pack: 'de_sorunome_mx_puppet_bridge_discord'),
        isNotNull,
      );
    });
  });
}
