// メンション解析・ピル描画・ハイライト判定の単体 / Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/mention_view.dart';
import 'package:sardry/features/chat/message_tile.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockTimeline extends Mock implements Timeline {}

class _MockEvent extends Mock implements Event {}

class _MockUser extends Mock implements User {}

class _FakeMatrixLocalizations extends Fake implements MatrixLocalizations {}

_MockUser _mockUser(
  String id,
  String calcName, {
  String? explicitDisplayName,
  bool hasExplicitDisplayName = true,
}) {
  final u = _MockUser();
  when(() => u.id).thenReturn(UserId(id));
  when(() => u.displayName).thenReturn(
    hasExplicitDisplayName ? (explicitDisplayName ?? calcName) : null,
  );
  when(() => u.calcDisplayname()).thenReturn(calcName);
  when(() => u.avatarUrl).thenReturn(null);
  return u;
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeMatrixLocalizations());
  });

  group('parseMatrixToUserId', () {
    test('matrix.to のユーザーリンクから MXID を抽出する', () {
      expect(
        parseMatrixToUserId('https://matrix.to/#/@alice:example.org'),
        '@alice:example.org',
      );
      expect(
        parseMatrixToUserId('https://matrix.to/#/%40alice%3Aexample.org'),
        '@alice:example.org',
      );
      expect(
        parseMatrixToUserId(
          'https://matrix.to/#/@alice:example.org?via=example.org',
        ),
        '@alice:example.org',
      );
    });

    test('ルーム・イベントリンクや別ドメインは除外する', () {
      expect(
        parseMatrixToUserId('https://matrix.to/#/!room:example.org/\$ev1'),
        isNull,
      );
      expect(
        parseMatrixToUserId('https://matrix.to/#/!room:example.org'),
        isNull,
      );
      expect(
        parseMatrixToUserId('https://example.org/#/@alice:example.org'),
        isNull,
      );
      expect(parseMatrixToUserId('https://matrix.to/#/@:example.org'), isNull);
      expect(parseMatrixToUserId('https://matrix.to/#/@alice:'), isNull);
      expect(parseMatrixToUserId('https://matrix.to/#/%ZZ'), isNull);
      expect(parseMatrixToUserId('not-a-url'), isNull);
    });
  });

  group('parseEventMentions', () {
    test('formatted_body の matrix.to リンクを抽出し mx-reply 内は無視する', () {
      const html =
          '<mx-reply><blockquote>'
          '<a href="https://matrix.to/#/!room:example.org/\$1">In reply to</a> '
          '<a href="https://matrix.to/#/@quoted:example.org">@quoted:example.org</a>'
          '<br>元の発言</blockquote></mx-reply>'
          '<a href="https://matrix.to/#/@bob:example.org">Bob</a>: こんにちは';

      final mentions = parseEventMentions(formattedBody: html);
      expect(mentions.userIds, {'@bob:example.org'});
      expect(mentions.formattedLabels, {'Bob': '@bob:example.org'});
      expect(mentions.roomMention, isFalse);
    });
  });

  group('isHighlightedForUser', () {
    _MockEvent makeEvent({
      required String senderId,
      List<String> userIds = const [],
      bool room = false,
      bool redacted = false,
      String formattedText = '',
    }) {
      final e = _MockEvent();
      when(() => e.senderId).thenReturn(UserId(senderId));
      when(() => e.redacted).thenReturn(redacted);
      when(() => e.formattedText).thenReturn(formattedText);
      when(() => e.mentions).thenReturn((userIds: userIds, room: room));
      return e;
    }

    test('他者からの自分宛メンション・@room・レガシー formatted_body メンションはハイライト対象', () {
      expect(
        isHighlightedForUser(
          makeEvent(
            senderId: '@alice:example.org',
            userIds: ['@bob:example.org'],
          ),
          '@bob:example.org',
        ),
        isTrue,
      );
      expect(
        isHighlightedForUser(
          makeEvent(senderId: '@alice:example.org', room: true),
          '@bob:example.org',
        ),
        isTrue,
      );
      expect(
        isHighlightedForUser(
          makeEvent(
            senderId: '@alice:example.org',
            formattedText:
                '<a href="https://matrix.to/#/@bob:example.org">Bob</a> こんにちは',
          ),
          '@bob:example.org',
        ),
        isTrue,
      );
    });

    test('自己送信・無関係なメンション・削除済みイベントはハイライトしない', () {
      expect(
        isHighlightedForUser(
          makeEvent(
            senderId: '@bob:example.org',
            userIds: ['@bob:example.org'],
          ),
          '@bob:example.org',
        ),
        isFalse,
      );
      expect(
        isHighlightedForUser(
          makeEvent(senderId: '@bob:example.org', room: true),
          '@bob:example.org',
        ),
        isFalse,
      );
      expect(
        isHighlightedForUser(
          makeEvent(
            senderId: '@alice:example.org',
            userIds: ['@carol:example.org'],
          ),
          '@bob:example.org',
        ),
        isFalse,
      );
      expect(
        isHighlightedForUser(
          makeEvent(
            senderId: '@alice:example.org',
            userIds: ['@bob:example.org'],
            redacted: true,
          ),
          '@bob:example.org',
        ),
        isFalse,
      );
    });
  });

  group('MentionInlineSyntax', () {
    Iterable<md.Element> mentionElements(md.Node node) sync* {
      if (node is! md.Element) return;
      if (node.tag == kMentionTag) yield node;
      for (final child in node.children ?? const <md.Node>[]) {
        yield* mentionElements(child);
      }
    }

    List<md.Element> parseMentions(String body, EventMentionSet mentions) {
      final doc = md.Document(inlineSyntaxes: [MentionInlineSyntax(mentions)]);
      return doc
          .parseInline(body)
          .expand(mentionElements)
          .toList(growable: false);
    }

    List<md.Element> parseDocumentMentions(
      String markdown,
      EventMentionSet mentions,
    ) {
      final doc = md.Document(inlineSyntaxes: [MentionInlineSyntax(mentions)]);
      return doc
          .parse(markdown)
          .expand(mentionElements)
          .toList(growable: false);
    }

    EventMentionSet labelMention(String label, String userId) =>
        parseEventMentions(
          formattedBody: '<a href="https://matrix.to/#/$userId">$label</a>',
        );

    test('表示名ラベルは単語境界外（メール・MXID・複合語・サロゲート・結合文字）ではピル化しない', () {
      final bob = labelMention('Bob', '@bob:example.org');
      for (final body in [
        'Bobby',
        'Bob@example.com',
        'Bob𠮷',
        '𠮷Bob',
        'Bob\u0301',
        'e\u0301Bob',
      ]) {
        expect(parseMentions(body, bob), isEmpty, reason: body);
      }

      final alice = labelMention('alice', '@alice:example.org');
      expect(parseMentions('@alice:other.org', alice), isEmpty);

      final taro = labelMention('太郎', '@taro:example.org');
      expect(parseMentions('山田太郎', taro), isEmpty);
    });

    test('表示名ラベルは単語境界・句読点・日本語隣接ではピル化し、ASCII 識別子の一部ではピル化しない', () {
      final bob = labelMention('Bob', '@bob:example.org');
      for (final body in [
        'Bob: こんにちは',
        'Bob. こんにちは',
        'Bob:こんにちは',
        'Bob.こんにちは',
      ]) {
        final elements = parseMentions(body, bob);
        expect(elements, hasLength(1), reason: body);
        expect(elements.single.attributes['label'], 'Bob', reason: body);
      }
      for (final body in ['Bob:example.org', 'Bob.example', 'Bob-2']) {
        expect(parseMentions(body, bob), isEmpty, reason: body);
      }

      final taro = labelMention('太郎', '@taro:example.org');
      for (final body in ['太郎 こんにちは', '太郎:こんにちは']) {
        final elements = parseMentions(body, taro);
        expect(elements, hasLength(1), reason: body);
        expect(elements.single.attributes['label'], '太郎', reason: body);
      }
    });

    test('@ 始まりトークンは日本語に隣接してもピル化し、ASCII 識別子の一部ではピル化しない', () {
      final mentions = parseEventMentions(
        mentionedUserIds: const ['@bob:example.org'],
        roomMention: true,
      );

      final expected = {
        'よろしく@bob:example.org': ['@bob:example.org'],
        '@bob:example.orgさん': ['@bob:example.org'],
        '@roomです': ['@room'],
        '@room. こんにちは': ['@room'],
        '@room: こんにちは': ['@room'],
        '@rooms': <String>[],
      };
      for (final entry in expected.entries) {
        expect(
          parseMentions(
            entry.key,
            mentions,
          ).map((e) => e.attributes['label'] ?? e.textContent).toList(),
          entry.value,
          reason: entry.key,
        );
      }

      final atAlice = labelMention('@alice', '@alice:example.org');
      expect(parseMentions('@alice:other.org', atAlice), isEmpty);
    });

    test('単語の途中・メール・コードスパン・コードブロック・無効な @room / @rooms はピル化しない', () {
      final mentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@bob:example.org">Bob</a>',
        mentionedUserIds: const ['@bob:example.org'],
        roomMention: true,
      );

      const inlineMarkdown =
          'Bobby と foo@bob:example.org と `@bob:example.org` と @rooms';
      expect(parseDocumentMentions(inlineMarkdown, mentions), isEmpty);

      const fenced = '```\n@bob:example.org @room\n```\n';
      expect(parseDocumentMentions(fenced, mentions), isEmpty);
    });
  });

  group('MarkdownText メンションピル描画', () {
    late _MockRoom room;

    setUp(() {
      room = _MockRoom();
      final bob = _mockUser('@bob:example.org', 'Bob');
      final alice = _mockUser('@alice:example.org', 'Alice');
      when(
        () => room.unsafeGetUserFromMemoryOrFallback(
          const UserId('@bob:example.org'),
        ),
      ).thenReturn(bob);
      when(
        () => room.unsafeGetUserFromMemoryOrFallback(
          const UserId('@alice:example.org'),
        ),
      ).thenReturn(alice);
    });

    Widget wrap(Widget child) => MaterialApp(
      theme: buildAppTheme(AppBuiltinThemes.green.dark),
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

    testWidgets('MXID と @room をインラインピルとして描画する', (tester) async {
      final mentions = parseEventMentions(
        mentionedUserIds: const ['@bob:example.org'],
        roomMention: true,
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            '@bob:example.org 確認お願いします @room',
            mentions: mentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );

      final pills = tester
          .widgetList<MentionPill>(find.byType(MentionPill))
          .toList();
      expect(pills, hasLength(2));
      expect(pills[0].label, '@Bob');
      expect(pills[0].highlight, isTrue);
      expect(pills[1].label, '@room');
      expect(pills[1].highlight, isTrue);
    });

    testWidgets('Element 形式の表示名メンションを自分宛・他者宛で出し分ける', (tester) async {
      final mentions = parseEventMentions(
        formattedBody:
            '<a href="https://matrix.to/#/@bob:example.org">Bob</a>: '
            '共有です（<a href="https://matrix.to/#/@alice:example.org">Alice</a> にも）',
        mentionedUserIds: const ['@bob:example.org', '@alice:example.org'],
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            'Bob: 共有です（Alice にも）',
            mentions: mentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );

      final pills = tester
          .widgetList<MentionPill>(find.byType(MentionPill))
          .toList();
      expect(pills, hasLength(2));
      expect(pills[0].label, '@Bob');
      expect(pills[0].highlight, isTrue);
      expect(pills[1].label, '@Alice');
      expect(pills[1].highlight, isFalse);
    });

    testWidgets('未ロードユーザーではフォールバック名より formatted_body のラベルを優先する', (
      tester,
    ) async {
      final unloaded = _mockUser(
        '@u12345:example.org',
        'U12345',
        hasExplicitDisplayName: false,
      );
      when(
        () => room.unsafeGetUserFromMemoryOrFallback(
          const UserId('@u12345:example.org'),
        ),
      ).thenReturn(unloaded);

      final mentions = parseEventMentions(
        formattedBody:
            '<a href="https://matrix.to/#/@u12345:example.org">山田太郎</a> こんにちは',
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            '山田太郎 こんにちは',
            mentions: mentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );

      final pill = tester.widget<MentionPill>(find.byType(MentionPill));
      expect(pill.label, '@山田太郎');
      expect(pill.highlight, isFalse);
    });
  });

  group('MessageTile メンション行ハイライト', () {
    late _MockClient client;
    late _MockRoom room;
    late _MockTimeline timeline;

    setUp(() {
      client = _MockClient();
      room = _MockRoom();
      timeline = _MockTimeline();
      when(() => client.userID).thenReturn(const UserId('@bob:example.org'));
      when(() => room.id).thenReturn(const RoomId('!room:example.org'));
      when(() => room.client).thenReturn(client);
      when(() => room.canSendDefaultMessages).thenReturn(true);
      when(() => room.canSendEvent(any())).thenReturn(true);
      final bob = _mockUser('@bob:example.org', 'Bob');
      when(() => room.getPowerLevelByUserId(any()))
          .thenReturn(PowerLevel(PowerLevel.defaultUserLevel));
      when(
        () => room.unsafeGetUserFromMemoryOrFallback(
          const UserId('@bob:example.org'),
        ),
      ).thenReturn(bob);
      when(() => timeline.events).thenReturn(const []);
      when(() => timeline.aggregatedEvents).thenReturn(const {});
    });

    _MockEvent buildMessageEvent({
      required String senderId,
      required String body,
      List<String> mentionedUserIds = const [],
      bool roomMention = false,
    }) {
      final e = _MockEvent();
      final sender = _mockUser(senderId, 'Alice');
      when(() => e.eventId).thenReturn(const EventId(r'$ev1'));
      when(() => e.room).thenReturn(room);
      when(() => e.senderId).thenReturn(UserId(senderId));
      when(() => e.senderFromMemoryOrFallback).thenReturn(sender);
      when(() => e.type).thenReturn(EventTypes.Message);
      when(() => e.messageType).thenReturn(MessageTypes.Text);
      when(() => e.body).thenReturn(body);
      when(() => e.formattedText).thenReturn('');
      when(() => e.content).thenReturn({'body': body});
      when(() => e.redacted).thenReturn(false);
      when(() => e.isUnableToDecrypt).thenReturn(false);
      when(() => e.hasAttachment).thenReturn(false);
      when(() => e.status).thenReturn(EventStatus.sent);
      when(() => e.originServerTs).thenReturn(DateTime(2026, 12, 20, 14, 10));
      when(() => e.canRedact).thenReturn(false);
      when(() => e.unsigned).thenReturn(null);
      when(() => e.inReplyToEventId()).thenReturn(null);
      when(() => e.getDisplayEvent(timeline)).thenReturn(e);
      when(() => e.hasAggregatedEvents(timeline, any())).thenReturn(false);
      when(() => e.aggregatedEvents(timeline, any())).thenReturn(const {});
      when(() => e.mentions)
          .thenReturn((userIds: mentionedUserIds, room: roomMention));
      when(
        () => e.calcLocalizedBody(
          any(),
          hideReply: any(named: 'hideReply'),
          hideEdit: any(named: 'hideEdit'),
        ),
      ).thenReturn(body);
      return e;
    }

    Widget wrapTile(Event event) => ProviderScope(
      overrides: [
        emojiCatalogProvider(room.id).overrideWithValue(EmojiCatalog.empty),
      ],
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MessageTile(
            event: event,
            timeline: timeline,
            isGroupStart: true,
          ),
        ),
      ),
    );

    bool hasAccentLeftBorder(WidgetTester tester) {
      for (final container in tester.widgetList<AnimatedContainer>(
        find.byType(AnimatedContainer),
      )) {
        final fg = container.foregroundDecoration;
        if (fg is BoxDecoration) {
          final border = fg.border;
          if (border is Border &&
              border.left.color == AppBuiltinThemes.green.dark.accentBright) {
            return true;
          }
        }
      }
      return false;
    }

    testWidgets('自分宛メンションのあるメッセージ行に左アクセントバーが付く', (tester) async {
      final event = buildMessageEvent(
        senderId: '@alice:example.org',
        body: '@bob:example.org お願いします',
        mentionedUserIds: const ['@bob:example.org'],
      );
      await tester.pumpWidget(wrapTile(event));
      expect(hasAccentLeftBorder(tester), isTrue);
      expect(find.byType(MentionPill), findsOneWidget);
    });

    testWidgets('自分が送信したメッセージはハイライトされない', (tester) async {
      final event = buildMessageEvent(
        senderId: '@bob:example.org',
        body: '@room お知らせ',
        roomMention: true,
      );
      await tester.pumpWidget(wrapTile(event));
      expect(hasAccentLeftBorder(tester), isFalse);
    });
  });
}
