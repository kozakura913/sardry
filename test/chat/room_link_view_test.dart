// ルームリンク（ルーム ID・エイリアス・matrix.to URL）の
// パース・インライン表示・タップ遷移のテスト。

import 'dart:ui' show SemanticsAction;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// `SpaceChild` は SDK の公開 API から export されていないが、
// `Room.spaceChildren` の要素型として組み立てる必要がある。
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/app_config.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/mention_view.dart';
import 'package:sardry/features/chat/message_body.dart';
import 'package:sardry/features/chat/room_link_view.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

class _FakeDb extends Fake implements DatabaseApi {}

const _spaceId = '!space:example.org';
const _textId = '!text:example.org';
const _voiceId = '!voice:example.org';
const _childSpaceId = '!subspace:example.org';
const _targetId = '!target:example.org';
const _otherSpaceId = '!other-space:example.org';

_MockStrippedStateEvent _stateEvent(Map<String, Object?> content) {
  final event = _MockStrippedStateEvent();
  when(() => event.content).thenReturn(content);
  return event;
}

_MockRoom _room({
  required String id,
  String? name,
  bool isSpace = false,
  bool voice = false,
  Membership membership = Membership.join,
  String canonicalAlias = '',
  List<SpaceChild> spaceChildren = const [],
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.getLocalizedDisplayname()).thenReturn(name ?? id);
  when(() => room.isSpace).thenReturn(isSpace);
  when(() => room.membership).thenReturn(membership);
  when(() => room.canonicalAlias).thenReturn(RoomAlias(canonicalAlias));
  when(() => room.spaceChildren).thenReturn(spaceChildren);
  when(() => room.spaceParents).thenReturn(const []);
  final createEvent = voice
      ? _stateEvent({'type': AppConfig.voiceRoomType})
      : null;
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(createEvent);
  return room;
}

SpaceChild _spaceChild(String roomId, {List<String> via = const []}) {
  final event = _stateEvent({'via': via});
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  return SpaceChild.fromState(event);
}

_MockClient _mockClient({
  Map<String, Room> byId = const {},
  Map<String, Room> byAlias = const {},
  List<Room> rooms = const [],
}) {
  final client = _MockClient();
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    return byId[id.value];
  });
  when(() => client.getRoomByAlias(any())).thenAnswer((invocation) {
    final alias = invocation.positionalArguments.first as RoomAlias;
    return byAlias[alias.value];
  });
  when(() => client.rooms).thenReturn(rooms);
  when(() => client.userID).thenReturn(const UserId('@me:example.org'));
  return client;
}

Map<String, SpaceRoomInfo> _spaceHierarchy({
  List<SpaceChildRef> children = const [
    SpaceChildRef(_textId),
    SpaceChildRef(_voiceId),
    SpaceChildRef(_childSpaceId),
  ],
}) => {
  _spaceId: SpaceRoomInfo(
    id: _spaceId,
    name: '開発チーム',
    isSpace: true,
    joined: true,
    children: children,
  ),
  _textId: const SpaceRoomInfo(
    id: _textId,
    name: 'お知らせ',
    joined: false,
    canonicalAlias: '#news:example.org',
  ),
  _voiceId: const SpaceRoomInfo(
    id: _voiceId,
    name: '雑談通話',
    isVoice: true,
    joined: false,
  ),
  _childSpaceId: const SpaceRoomInfo(
    id: _childSpaceId,
    name: 'サブスペース',
    isSpace: true,
    joined: false,
  ),
};

Future<ProviderContainer> _pumpMarkdown(
  WidgetTester tester, {
  required Client client,
  required String data,
  EventRoomLinkSet? roomLinks,
  EventMentionSet? mentions,
  Map<String, SpaceRoomInfo> hierarchy = const {},
  Future<Map<String, SpaceRoomInfo>> Function(String id)? loadHierarchy,
  String? spaceId,
  Room? room,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      spaceHierarchyProvider.overrideWith(
        (ref, id) => loadHierarchy?.call(id) ?? Future.value(hierarchy),
      ),
    ],
  );
  addTearDown(container.dispose);
  if (spaceId != null) {
    container.read(navProvider.notifier).selectSpace(spaceId);
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MarkdownText(
            data,
            roomLinks: roomLinks,
            mentions: mentions,
            room: room,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return container;
}

String _renderMarkdown(String data, EventRoomLinkSet links) {
  final document = md.Document(inlineSyntaxes: [RoomLinkInlineSyntax(links)]);
  final nodes = document.parseLines(data.split('\n'));
  return md.HtmlRenderer().render(nodes);
}

void main() {
  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue(const RoomAlias('#fallback:example.org'));
    registerFallbackValue(<String>[]);
  });

  group('parseMatrixToRoomLink', () {
    test('Room v12 の !hash と via を抽出し MatrixRoomLink として値比較できる', () {
      final link = parseMatrixToRoomLink(
        'https://matrix.to/#/!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde?via=example.org',
      );
      expect(link, isNotNull);
      expect(link!.target, '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde');
      expect(link.via, ['example.org']);
      expect(link.isRoomId, isTrue);
      expect(link.isAlias, isFalse);
      expect(
        link,
        const MatrixRoomLink(
          target: '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde',
          via: ['example.org'],
        ),
      );
    });

    test('従来の !id:server・#alias:server・パーセントエンコード・大文字ホストを扱う', () {
      final idLink = parseMatrixToRoomLink(
        'http://matrix.to/#/!room:example.org?via=example.org',
      );
      expect(idLink?.target, '!room:example.org');
      expect(idLink?.via, ['example.org']);

      final encodedAlias = parseMatrixToRoomLink(
        'https://matrix.to/#/%23general%3Aexample.org',
      );
      expect(encodedAlias?.target, '#general:example.org');
      expect(encodedAlias?.isAlias, isTrue);
      expect(encodedAlias?.isRoomId, isFalse);

      final upper = parseMatrixToRoomLink(
        'HTTPS://MATRIX.TO/#/!room:example.org',
      );
      expect(upper?.target, '!room:example.org');
    });

    test('via は空文字・重複を除去して正規化する', () {
      final link = parseMatrixToRoomLink(
        'https://matrix.to/#/#general:example.org'
        '?via=hs2.example.org&via=hs1.example.org&via=hs2.example.org&via=',
      );
      expect(link?.via, ['hs2.example.org', 'hs1.example.org']);
      expect(
        link,
        const MatrixRoomLink(
          target: '#general:example.org',
          via: ['hs2.example.org', 'hs1.example.org'],
        ),
      );
      expect(
        link,
        isNot(
          const MatrixRoomLink(
            target: '#general:example.org',
            via: ['hs1.example.org', 'hs2.example.org'],
          ),
        ),
      );
      expect(
        const MatrixRoomLink(
          target: '!room:example.org',
          via: ['a.example.org', '', 'a.example.org'],
        ),
        const MatrixRoomLink(
          target: '!room:example.org',
          via: ['a.example.org'],
        ),
      );
    });

    test('matrix.to 以外やイベント・ユーザーリンク・不正な ID を除外する', () {
      const invalidUrls = <String?>[
        null,
        '',
        'not-a-url',
        'ftp://matrix.to/#/!room:example.org',
        'https://example.org/#/!room:example.org',
        'https://matrix.to/#/!room:example.org/\$event:example.org',
        'https://matrix.to/#/!room:example.org%2Fevent',
        'https://matrix.to/#/@alice:example.org',
        'https://matrix.to/#/',
        'https://matrix.to/#/?via=example.org',
        'https://matrix.to/#/%ZZ',
        'https://matrix.to/#/!',
        'https://matrix.to/#/!:example.org',
        'https://matrix.to/#/!room:',
        'https://matrix.to/#/!room%20x:example.org',
        'https://matrix.to/#/#general',
        'https://matrix.to/#/#:example.org',
        'https://matrix.to/#/#general:',
      ];
      for (final url in invalidUrls) {
        expect(parseMatrixToRoomLink(url), isNull, reason: '$url');
      }
    });
  });

  group('parseEventRoomLinks', () {
    test('mx-reply を除外し Cinny 形式のルームリンクを抽出する', () {
      const html =
          '<mx-reply><blockquote>'
          '<a href="https://matrix.to/#/!quoted:example.org">quoted</a>'
          '</blockquote></mx-reply>'
          '<a href="https://matrix.to/#/!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde?via=example.org">'
          '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde</a> 作っておいた '
          '<a href="https://matrix.to/#/%23general%3Aexample.org">#一般</a>';

      final links = parseEventRoomLinks(formattedBody: html);
      expect(links.isNotEmpty, isTrue);
      expect(links.isEmpty, isFalse);
      expect(
        links.linksByTarget.keys,
        containsAll([
          '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde',
          '#general:example.org',
        ]),
      );
      expect(links.linksByTarget.keys, isNot(contains('!quoted:example.org')));
      expect(
        links
            .linksByTarget['!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde']
            ?.via,
        ['example.org'],
      );
      expect(
        links.formattedLabels['!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde'],
        '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde',
      );
      expect(links.formattedLabels['#一般'], '#general:example.org');
      expect(links.signature, isNotEmpty);
    });

    test('対象リンクがなければ empty を返す', () {
      final links = parseEventRoomLinks(
        formattedBody: '<a href="https://example.org/">example</a>',
      );
      expect(links, same(EventRoomLinkSet.empty));
      expect(links.isEmpty, isTrue);
      expect(links.isNotEmpty, isFalse);
      expect(links.signature, isEmpty);
      expect(parseEventRoomLinks().isEmpty, isTrue);
    });
  });

  group('resolveRoomLinkDisplay', () {
    test('ローカル Room を ID / エイリアスから優先して解決する', () {
      final textRoom = _room(
        id: _textId,
        name: '#一般',
        canonicalAlias: '#general:example.org',
      );
      final voiceRoom = _room(id: _voiceId, name: '通話', voice: true);
      final spaceRoom = _room(id: _spaceId, name: '開発', isSpace: true);
      final client = _mockClient(
        byId: {_textId: textRoom, _voiceId: voiceRoom, _spaceId: spaceRoom},
        byAlias: {'#general:example.org': textRoom},
      );

      final text = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: _textId),
        client: client,
        rawLabel: '別名',
      );
      expect(text.name, '#一般');
      expect(text.kind, RoomLinkKind.text);
      expect(text.resolvedId, _textId);
      expect(text.joined, isTrue);

      final alias = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: '#general:example.org'),
        client: client,
      );
      expect(alias.name, '#一般');
      expect(alias.resolvedId, _textId);

      expect(
        resolveRoomLinkDisplay(
          link: const MatrixRoomLink(target: _voiceId),
          client: client,
        ).kind,
        RoomLinkKind.voice,
      );
      expect(
        resolveRoomLinkDisplay(
          link: const MatrixRoomLink(target: _spaceId),
          client: client,
        ).kind,
        RoomLinkKind.space,
      );
    });

    test('階層 API の ID / canonicalAlias から未参加ルームを解決する', () {
      final client = _mockClient();
      final hierarchy = _spaceHierarchy();

      final byId = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: _voiceId),
        client: client,
        hierarchy: hierarchy,
      );
      expect(byId.name, '雑談通話');
      expect(byId.kind, RoomLinkKind.voice);
      expect(byId.joined, isFalse);
      expect(byId.resolvedId, _voiceId);

      final byAlias = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: '#news:example.org'),
        client: client,
        hierarchy: hierarchy,
      );
      expect(byAlias.name, 'お知らせ');
      expect(byAlias.kind, RoomLinkKind.text);
      expect(byAlias.joined, isFalse);
      expect(byAlias.resolvedId, _textId);

      final space = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: _childSpaceId),
        client: client,
        hierarchy: hierarchy,
      );
      expect(space.kind, RoomLinkKind.space);
    });

    test('未解決時は rawLabel を優先し、! 始まりや URL は target にフォールバックする', () {
      final client = _mockClient();
      const link = MatrixRoomLink(target: _textId);
      expect(
        resolveRoomLinkDisplay(
          link: link,
          client: client,
          rawLabel: '未知の部屋',
        ).name,
        '未知の部屋',
      );
      expect(
        resolveRoomLinkDisplay(
          link: link,
          client: client,
          rawLabel: '!not-a-label',
        ).name,
        _textId,
      );
      expect(
        resolveRoomLinkDisplay(
          link: link,
          client: client,
          rawLabel: 'https://example.org',
        ).name,
        _textId,
      );
      expect(
        resolveRoomLinkDisplay(
          link: link,
          client: client,
          rawLabel: '   ',
        ).name,
        _textId,
      );
    });
  });

  group('RoomLinkInlineSyntax', () {
    test('formatted_body のラベルとリンク先トークンを独自要素に変換する', () {
      final links = parseEventRoomLinks(
        formattedBody:
            '<a href="https://matrix.to/#/!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde?via=example.org">'
            '作っておいた</a>',
      );

      final html = _renderMarkdown('作っておいた を確認', links);
      expect(html, contains('<x-room-link'));
      expect(
        html,
        contains('target="!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde"'),
      );
      expect(html, contains('via="example.org"'));
      expect(html, contains('label="作っておいた"'));

      final targetHtml = _renderMarkdown(
        _textId,
        parseEventRoomLinks(
          formattedBody: '<a href="https://matrix.to/#/$_textId">別ラベル</a>',
        ),
      );
      expect(targetHtml, contains('target="$_textId"'));
      expect(targetHtml, contains('label="$_textId"'));
    });

    test('直接 URL の末尾句読点を巻き込まず、プレーンテキストの #alias:server も変換する', () {
      final html = _renderMarkdown(
        '(https://matrix.to/#/$_textId). #general:example.orgを見て',
        EventRoomLinkSet.empty,
      );
      expect(html, contains('target="$_textId"'));
      expect(html, contains('</x-room-link>). '));
      expect(html, contains('target="#general:example.org"'));
    });

    test('コード・通常ハッシュタグ・他サイト URL・イベントリンクは誤変換しない', () {
      const eventUrl = 'https://matrix.to/#/$_textId/\$event:example.org';
      final html = _renderMarkdown(
        '`https://matrix.to/#/$_textId` '
        '`#general:example.org`\n'
        '```\nhttps://matrix.to/#/$_textId\n#general:example.org\n```\n'
        '#tag https://example.com#foo:bar '
        'https://matrix.to/#/@alice:example.org $eventUrl',
        EventRoomLinkSet.empty,
      );
      expect(html, isNot(contains('x-room-link')));
      expect(html, contains('#tag'));
      expect(html, contains('https://example.com#foo:bar'));
      expect(html, contains(eventUrl));
    });

    test('通常の Markdown リンク [label](matrix.to URL) を壊さない', () {
      final html = _renderMarkdown(
        '[開発](https://matrix.to/#/$_textId?via=example.org)',
        EventRoomLinkSet.empty,
      );
      expect(
        html,
        contains(
          '<a href="https://matrix.to/#/$_textId?via=example.org">開発</a>',
        ),
      );
      expect(html, isNot(contains('x-room-link')));
    });
  });

  group('MarkdownText ルームリンク描画', () {
    testWidgets('参加済みテキストルームをピル表示し semantics ボタンとしてタップ操作できる', (tester) async {
      final semantics = tester.ensureSemantics();
      final room = _room(id: _textId, name: '一般');
      final client = _mockClient(byId: {_textId: room});
      final container = await _pumpMarkdown(
        tester,
        client: client,
        data: 'https://matrix.to/#/$_textId を確認',
        room: room,
      );

      final pill = tester.widget<RoomLinkPill>(find.byType(RoomLinkPill));
      expect(pill.target, _textId);
      expect(find.text('#一般'), findsOneWidget);

      final node = tester.getSemantics(find.byType(RoomLinkPill));
      expect(node.label, '#一般');
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(find.bySemanticsLabel('#一般'), findsOneWidget);

      tester.semantics.tap(find.semantics.byLabel('#一般'));
      await tester.pumpAndSettle();

      final nav = container.read(navProvider);
      expect(nav.roomId, _textId);
      expect(nav.mainView, MainView.chat);
      semantics.dispose();
    });

    testWidgets('未参加のスペース階層から名前と種別（ボイス・スペース）を解決する', (tester) async {
      final client = _mockClient();
      await _pumpMarkdown(
        tester,
        client: client,
        spaceId: _spaceId,
        hierarchy: _spaceHierarchy(),
        data:
            '#news:example.org と '
            'https://matrix.to/#/$_voiceId と '
            'https://matrix.to/#/$_childSpaceId',
      );

      expect(find.byType(RoomLinkPill), findsNWidgets(3));
      expect(find.text('#お知らせ'), findsOneWidget);
      expect(find.text('雑談通話'), findsOneWidget);
      expect(find.text('サブスペース'), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
      expect(find.byIcon(Icons.workspaces_outline), findsOneWidget);
    });

    testWidgets('未知ルームは formatted_body のラベルを優先し、!roomId フォールバック時は # を付けない', (
      tester,
    ) async {
      const labeledId = '!labeled:example.org';
      const rawUrlId = '!raw-url:example.org';
      const rawLabelId = '!raw-label:example.org';
      final links = parseEventRoomLinks(
        formattedBody:
            '<a href="https://matrix.to/#/$labeledId">未知の部屋</a> '
            '<a href="https://matrix.to/#/$rawLabelId">$rawLabelId</a>',
      );
      await _pumpMarkdown(
        tester,
        client: _mockClient(),
        data: '未知の部屋 https://matrix.to/#/$rawUrlId $rawLabelId',
        roomLinks: links,
      );

      final pills = tester
          .widgetList<RoomLinkPill>(find.byType(RoomLinkPill))
          .map((p) => p.target)
          .toList();
      expect(pills, [labeledId, rawUrlId, rawLabelId]);
      expect(find.text('#未知の部屋'), findsOneWidget);
      expect(find.text(rawUrlId), findsOneWidget);
      expect(find.text('#$rawUrlId'), findsNothing);
      expect(find.text(rawLabelId), findsOneWidget);
      expect(find.text('#$rawLabelId'), findsNothing);
    });

    testWidgets('狭い画面幅でも unbounded 横制約でもピルが overflow・例外を出さない', (tester) async {
      tester.view.physicalSize = const Size(160, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final longName = 'とても長いルーム名' * 20;
      final room = _room(id: _textId, name: longName);
      final client = _mockClient(byId: {_textId: room});

      final container = await _pumpMarkdown(
        tester,
        client: client,
        data: 'https://matrix.to/#/$_textId',
        room: room,
      );
      expect(tester.takeException(), isNull);
      final text = tester.widget<Text>(
        find.descendant(
          of: find.byType(RoomLinkPill),
          matching: find.text('#$longName'),
        ),
      );
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildAppTheme(AppBuiltinThemes.green.dark),
            home: const Scaffold(
              body: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: RoomLinkPill(target: _textId),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('MentionInlineSyntax と併用しても両方のピルを描画する', (tester) async {
      final mentions = parseEventMentions(
        mentionedUserIds: const ['@bob:example.org'],
      );
      final room = _room(id: _textId, name: '一般');
      final client = _mockClient(byId: {_textId: room});
      await _pumpMarkdown(
        tester,
        client: client,
        data: '@bob:example.org https://matrix.to/#/$_textId',
        mentions: mentions,
      );

      expect(find.byType(MentionPill), findsOneWidget);
      expect(find.byType(RoomLinkPill), findsOneWidget);
      expect(find.text('#一般'), findsOneWidget);
    });

    testWidgets('コードスパン・#tag・他サイト URL・イベントリンクはピル化しない', (tester) async {
      final room = _room(id: _textId, name: '一般');
      final client = _mockClient(byId: {_textId: room});
      await _pumpMarkdown(
        tester,
        client: client,
        data:
            '`https://matrix.to/#/$_textId` '
            '`#general:example.org` #tag '
            'https://example.com#foo:bar '
            'https://matrix.to/#/$_textId/\$event:example.org',
        room: room,
      );

      expect(find.byType(RoomLinkPill), findsNothing);
    });
  });

  group('openRoomLink タップ遷移', () {
    testWidgets('参加済みテキスト・ボイスルームとスペースを種別に応じて開く', (tester) async {
      final space = _room(
        id: _spaceId,
        name: '開発チーム',
        isSpace: true,
        spaceChildren: [_spaceChild(_textId), _spaceChild(_voiceId)],
      );
      final textRoom = _room(id: _textId, name: '一般');
      final voiceRoom = _room(id: _voiceId, name: '通話', voice: true);
      final otherSpace = _room(id: _otherSpaceId, name: '別スペース', isSpace: true);
      final client = _mockClient(
        byId: {
          _spaceId: space,
          _textId: textRoom,
          _voiceId: voiceRoom,
          _otherSpaceId: otherSpace,
        },
        rooms: [space, textRoom, voiceRoom, otherSpace],
      );

      final container = await _pumpMarkdown(
        tester,
        client: client,
        spaceId: _spaceId,
        data:
            'https://matrix.to/#/$_textId '
            'https://matrix.to/#/$_voiceId '
            'https://matrix.to/#/$_otherSpaceId',
      );

      await tester.tap(find.text('#一般'));
      await tester.pumpAndSettle();
      expect(container.read(navProvider).spaceId, _spaceId);
      expect(container.read(navProvider).roomId, _textId);
      expect(container.read(navProvider).mainView, MainView.chat);

      await tester.tap(find.text('通話'));
      await tester.pumpAndSettle();
      expect(container.read(navProvider).spaceId, _spaceId);
      expect(container.read(navProvider).roomId, _voiceId);
      expect(container.read(navProvider).mainView, MainView.voice);

      await tester.tap(find.text('別スペース'));
      await tester.pumpAndSettle();
      expect(container.read(navProvider).spaceId, _otherSpaceId);
      expect(container.read(navProvider).roomId, isNull);
    });

    testWidgets('現在スペース外のルームは参加済み親スペースを探して開く', (tester) async {
      final currentSpace = _room(id: _spaceId, name: '現在のスペース', isSpace: true);
      final parentSpace = _room(
        id: _otherSpaceId,
        name: '親スペース',
        isSpace: true,
        spaceChildren: [_spaceChild(_textId)],
      );
      final room = _room(id: _textId, name: '一般');
      final client = _mockClient(
        byId: {
          _spaceId: currentSpace,
          _otherSpaceId: parentSpace,
          _textId: room,
        },
        rooms: [currentSpace, parentSpace, room],
      );
      final container = await _pumpMarkdown(
        tester,
        client: client,
        spaceId: _spaceId,
        data: 'https://matrix.to/#/$_textId',
        room: room,
      );

      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();

      final nav = container.read(navProvider);
      expect(nav.spaceId, _otherSpaceId);
      expect(nav.roomId, _textId);
      expect(nav.mainView, MainView.chat);
    });

    testWidgets('招待中ルームは参加せず openRoom で招待画面へ遷移する', (tester) async {
      final invited = _room(
        id: _textId,
        name: '招待ルーム',
        membership: Membership.invite,
      );
      final client = _mockClient(byId: {_textId: invited}, rooms: [invited]);
      when(() => client.joinRoom(any(), via: any(named: 'via'))).thenAnswer(
        (inv) async => RoomId(inv.positionalArguments.first as String),
      );
      final container = await _pumpMarkdown(
        tester,
        client: client,
        data: 'https://matrix.to/#/$_textId',
        room: invited,
      );

      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();

      final nav = container.read(navProvider);
      expect(nav.roomId, _textId);
      verifyNever(() => client.joinRoom(any(), via: any(named: 'via')));
    });

    testWidgets('未参加ルームは確認ダイアログでキャンセルすると参加しない', (tester) async {
      final client = _mockClient();
      when(() => client.joinRoom(any(), via: any(named: 'via'))).thenAnswer(
        (inv) async => RoomId(inv.positionalArguments.first as String),
      );
      final container = await _pumpMarkdown(
        tester,
        client: client,
        spaceId: _spaceId,
        hierarchy: _spaceHierarchy(),
        data: 'https://matrix.to/#/$_textId',
      );

      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();

      expect(find.text('ルームに参加しますか？'), findsOneWidget);
      expect(find.text('「お知らせ」に参加しますか？'), findsOneWidget);

      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();

      verifyNever(() => client.joinRoom(any(), via: any(named: 'via')));
      final nav = container.read(navProvider);
      expect(nav.spaceId, _spaceId);
      expect(nav.roomId, isNull);
    });

    testWidgets('未参加ルームは承認後に親スペースと本体へ via 付きで参加し階層を再取得して遷移する', (tester) async {
      final syncClient = Client('room-link-test', database: _FakeDb());
      final space = _room(
        id: _spaceId,
        name: '開発チーム',
        isSpace: true,
        spaceChildren: [
          _spaceChild(_childSpaceId, via: const ['subvia.example.org']),
        ],
      );
      var joined = false;
      final joinedRoom = _room(
        id: _targetId,
        name: '新ルーム',
        voice: true,
        membership: Membership.join,
      );
      final client = _mockClient();
      when(() => client.onSync).thenReturn(syncClient.onSync);
      when(() => client.getRoomById(any())).thenAnswer((invocation) {
        final id = (invocation.positionalArguments.first as RoomId).value;
        if (id == _spaceId) return space;
        if (id == _targetId && joined) return joinedRoom;
        return null;
      });
      final calls = <({String id, List<String>? via})>[];
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((invocation) async {
            final id = invocation.positionalArguments.first as String;
            final via = invocation.namedArguments[#via] as List<String>?;
            calls.add((id: id, via: via));
            if (id == _targetId) joined = true;
            return RoomId(id);
          });

      final hierarchy = {
        ..._spaceHierarchy(
          children: [
            const SpaceChildRef(_childSpaceId, via: ['subvia.example.org']),
          ],
        ),
        _childSpaceId: const SpaceRoomInfo(
          id: _childSpaceId,
          name: 'サブスペース',
          isSpace: true,
          joined: false,
          children: [
            SpaceChildRef(_targetId, via: ['targetvia.example.org']),
          ],
        ),
        _targetId: const SpaceRoomInfo(
          id: _targetId,
          name: '新ルーム',
          isVoice: true,
          joined: false,
          canonicalAlias: '#new:example.org',
        ),
      };
      var hierarchyCalls = 0;
      final container = await _pumpMarkdown(
        tester,
        client: client,
        spaceId: _spaceId,
        loadHierarchy: (id) async {
          hierarchyCalls++;
          return hierarchy;
        },
        data: 'https://matrix.to/#/#new:example.org?via=linkvia.example.org',
      );
      expect(hierarchyCalls, 1);

      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();
      expect(find.text('「新ルーム」に参加しますか？'), findsOneWidget);

      await tester.tap(find.text('参加'));
      await tester.pumpAndSettle();

      expect(calls.map((c) => c.id).toList(), [_childSpaceId, _targetId]);
      expect(calls.map((c) => c.via).toList(), [
        ['subvia.example.org'],
        ['linkvia.example.org', 'targetvia.example.org'],
      ]);
      expect(hierarchyCalls, greaterThanOrEqualTo(2));
      final nav = container.read(navProvider);
      expect(nav.spaceId, _spaceId);
      expect(nav.roomId, _targetId);
      expect(nav.mainView, MainView.voice);
    });

    testWidgets('Markdown リンク [label](matrix.to) と自動リンク <matrix.to> もルーム遷移する', (
      tester,
    ) async {
      final room = _room(id: _textId, name: '一般');
      final client = _mockClient(byId: {_textId: room}, rooms: [room]);

      final c1 = await _pumpMarkdown(
        tester,
        client: client,
        data: '[開発](https://matrix.to/#/$_textId)',
        room: room,
      );
      expect(find.byType(RoomLinkPill), findsNothing);
      await tester.tap(find.text('開発', findRichText: true));
      await tester.pumpAndSettle();
      expect(c1.read(navProvider).roomId, _textId);
      expect(c1.read(navProvider).mainView, MainView.chat);

      final c2 = await _pumpMarkdown(
        tester,
        client: client,
        data: '<https://matrix.to/#/$_textId>',
        room: room,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(RoomLinkPill), findsNothing);
      expect(find.text('<https://matrix.to/#/$_textId>'), findsNothing);
      final linkText = find.text(
        'https://matrix.to/#/$_textId',
        findRichText: true,
      );
      expect(linkText, findsOneWidget);
      await tester.tap(linkText);
      await tester.pumpAndSettle();
      expect(c2.read(navProvider).roomId, _textId);
      expect(c2.read(navProvider).mainView, MainView.chat);
    });
  });
}
