// メンション解析・ピル描画・ハイライト判定の単体 / Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

    testWidgets('表示名ラベルがメールアドレス・MXID・複合語の途中に一致する場合はピル化しない', (tester) async {
      final unloaded = _mockUser(
        '@taro:example.org',
        'Taro',
        hasExplicitDisplayName: false,
      );
      when(
        () => room.unsafeGetUserFromMemoryOrFallback(
          const UserId('@taro:example.org'),
        ),
      ).thenReturn(unloaded);

      // Bob@example.com のローカル部 Bob。
      final bobMentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@bob:example.org">Bob</a>',
        mentionedUserIds: const ['@bob:example.org'],
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            'Bob@example.com',
            mentions: bobMentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );
      expect(find.byType(MentionPill), findsNothing);

      // @alice:other.org のローカル部 alice。
      final aliceMentions = parseEventMentions(
        formattedBody:
            '<a href="https://matrix.to/#/@alice:example.org">alice</a>',
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            '@alice:other.org',
            mentions: aliceMentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );
      expect(find.byType(MentionPill), findsNothing);

      // 山田太郎 の途中の 太郎。
      final taroMentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@taro:example.org">太郎</a>',
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            '山田太郎',
            mentions: taroMentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );
      expect(find.byType(MentionPill), findsNothing);
    });

    testWidgets('表示名ラベルが単語境界にある場合はピル化する', (tester) async {
      final unloaded = _mockUser(
        '@taro:example.org',
        'Taro',
        hasExplicitDisplayName: false,
      );
      when(
        () => room.unsafeGetUserFromMemoryOrFallback(
          const UserId('@taro:example.org'),
        ),
      ).thenReturn(unloaded);

      final bobMentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@bob:example.org">Bob</a>',
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            'Bob: こんにちは',
            mentions: bobMentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );
      var pills = tester
          .widgetList<MentionPill>(find.byType(MentionPill))
          .toList();
      expect(pills, hasLength(1));
      expect(pills[0].label, '@Bob');

      await tester.pumpWidget(
        wrap(
          MarkdownText(
            'Bob. こんにちは',
            mentions: bobMentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );
      pills = tester.widgetList<MentionPill>(find.byType(MentionPill)).toList();
      expect(pills, hasLength(1));
      expect(pills[0].label, '@Bob');

      final taroMentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@taro:example.org">太郎</a>',
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            '太郎 こんにちは',
            mentions: taroMentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );
      pills = tester.widgetList<MentionPill>(find.byType(MentionPill)).toList();
      expect(pills, hasLength(1));
      expect(pills[0].label, '@太郎');
    });

    testWidgets('@ 始まりトークンは日本語に隣接してもピル化し、ASCII 識別子の一部ではピル化しない', (tester) async {
      final mentions = parseEventMentions(
        mentionedUserIds: const ['@bob:example.org'],
        roomMention: true,
      );

      Future<List<MentionPill>> render(String body) async {
        await tester.pumpWidget(
          wrap(
            MarkdownText(
              body,
              mentions: mentions,
              room: room,
              myUserId: '@bob:example.org',
            ),
          ),
        );
        return tester
            .widgetList<MentionPill>(find.byType(MentionPill))
            .toList();
      }

      var pills = await render('よろしく@bob:example.org');
      expect(pills, hasLength(1));
      expect(pills[0].label, '@Bob');

      pills = await render('@bob:example.orgさん');
      expect(pills, hasLength(1));
      expect(pills[0].label, '@Bob');

      pills = await render('@roomです');
      expect(pills, hasLength(1));
      expect(pills[0].label, '@room');

      pills = await render('@room. こんにちは');
      expect(pills, hasLength(1));
      expect(pills[0].label, '@room');

      pills = await render('@room: こんにちは');
      expect(pills, hasLength(1));
      expect(pills[0].label, '@room');

      pills = await render('@rooms');
      expect(pills, isEmpty);
    });

    testWidgets('@ 始まりの表示名ラベルは MXID のローカル部だけをピル化しない', (tester) async {
      final aliceMentions = parseEventMentions(
        formattedBody:
            '<a href="https://matrix.to/#/@alice:example.org">@alice</a>',
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            '@alice:other.org',
            mentions: aliceMentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );
      expect(find.byType(MentionPill), findsNothing);
    });

    testWidgets('表示名ラベルの後ろが句読点や日本語ならピル化し、ASCII 識別子の一部ならピル化しない', (tester) async {
      final bobMentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@bob:example.org">Bob</a>',
      );

      Future<List<MentionPill>> render(
        String body,
        EventMentionSet mentions,
      ) async {
        await tester.pumpWidget(
          wrap(
            MarkdownText(
              body,
              mentions: mentions,
              room: room,
              myUserId: '@bob:example.org',
            ),
          ),
        );
        return tester
            .widgetList<MentionPill>(find.byType(MentionPill))
            .toList();
      }

      for (final body in ['Bob:こんにちは', 'Bob.こんにちは']) {
        final pills = await render(body, bobMentions);
        expect(pills, hasLength(1), reason: body);
        expect(pills[0].label, '@Bob');
      }
      for (final body in ['Bob:example.org', 'Bob.example', 'Bob-2']) {
        final pills = await render(body, bobMentions);
        expect(pills, isEmpty, reason: body);
      }

      final unloaded = _mockUser(
        '@taro:example.org',
        'Taro',
        hasExplicitDisplayName: false,
      );
      when(
        () => room.unsafeGetUserFromMemoryOrFallback(
          const UserId('@taro:example.org'),
        ),
      ).thenReturn(unloaded);
      final taroMentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@taro:example.org">太郎</a>',
      );
      final taroPills = await render('太郎:こんにちは', taroMentions);
      expect(taroPills, hasLength(1));
      expect(taroPills[0].label, '@太郎');
    });

    testWidgets('サロゲートペアや結合文字に隣接する表示名ラベルはピル化しない', (tester) async {
      final bobMentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@bob:example.org">Bob</a>',
      );
      for (final body in ['𠮷Bob', 'Bob𠮷', 'e\u0301Bob', 'Bob\u0301']) {
        await tester.pumpWidget(
          wrap(
            MarkdownText(
              body,
              mentions: bobMentions,
              room: room,
              myUserId: '@bob:example.org',
            ),
          ),
        );
        expect(find.byType(MentionPill), findsNothing, reason: body);
      }
    });

    testWidgets('単語の途中・メール・コードスパン・コードブロック・無効な @room / @rooms はピル化しない', (
      tester,
    ) async {
      final mentions = parseEventMentions(
        formattedBody: '<a href="https://matrix.to/#/@bob:example.org">Bob</a>',
        mentionedUserIds: const ['@bob:example.org'],
        roomMention: true,
      );
      await tester.pumpWidget(
        wrap(
          MarkdownText(
            'Bobby と foo@bob:example.org と `@bob:example.org` と @rooms\n\n'
            '```\n@bob:example.org @room\n```',
            mentions: mentions,
            room: room,
            myUserId: '@bob:example.org',
          ),
        ),
      );

      expect(find.byType(MentionPill), findsNothing);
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
          if (border is Border && border.left.color == MvColors.accentBright) {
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
