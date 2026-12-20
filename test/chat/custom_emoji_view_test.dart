// カスタム絵文字の Markdown インライン描画のテスト。

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/widgets/mxc_image.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/custom_emoji_cache.dart';
import 'package:sardry/features/chat/custom_emoji_view.dart';
import 'package:sardry/features/chat/emoji_packs.dart';

import 'attachment_cache_test_helpers.dart';

class _MockClient extends Mock implements Client {}

EmojiCatalog _catalog() => EmojiCatalog([
  EmojiPack(
    id: 'pack',
    slug: 'my-pack',
    displayName: 'My Pack',
    images: [
      EmojiImage(
        shortcode: 'wave',
        mxc: Uri(scheme: 'mxc', host: 'example.org', path: '/wave'),
        packId: 'pack',
        packDisplayName: 'My Pack',
        body: 'waving hand',
        width: 64,
        height: 32,
      ),
    ],
  ),
]);

List<md.Node> _parseInline(
  String text,
  EmojiCatalog catalog, {
  SenderEmoteSet? senderEmotes,
}) => md.Document(
  inlineSyntaxes: [CustomEmoteSyntax(catalog, senderEmotes: senderEmotes)],
).parseInline(text);

Iterable<md.Element> _elements(md.Node node) sync* {
  if (node is! md.Element) return;
  yield node;
  for (final child in node.children ?? const <md.Node>[]) {
    yield* _elements(child);
  }
}

void main() {
  test('既知の shortcode はカスタム要素になる', () {
    final nodes = _parseInline('hello :wave:', _catalog());
    final elements = nodes.whereType<md.Element>().toList();
    expect(elements, hasLength(1));
    expect(elements.single.tag, kCustomEmoteTag);
    expect(elements.single.attributes['mxc'], 'mxc://example.org/wave');
    expect(elements.single.textContent, ':wave:');
  });

  test(':pack~shortcode: もカスタム要素になる', () {
    final nodes = _parseInline(':my-pack~wave:', _catalog());
    final element = nodes.whereType<md.Element>().single;
    expect(element.tag, kCustomEmoteTag);
    expect(element.attributes['shortcode'], 'wave');
  });

  test('未知の shortcode は文字のまま残る', () {
    final nodes = _parseInline('hello :unknown:', _catalog());
    expect(nodes.whereType<md.Element>(), isEmpty);
    expect(nodes.map((n) => n.textContent).join(), 'hello :unknown:');
  });

  test('パック指定が解決できない shortcode は文字のまま残る', () {
    final nodes = _parseInline(':nope~wave:', _catalog());
    expect(nodes.whereType<md.Element>(), isEmpty);
    expect(nodes.map((n) => n.textContent).join(), ':nope~wave:');
  });

  test('送信者が formatted_body で指定した画像をカタログより優先する', () {
    final sender = parseSenderEmotes(
      '<img data-mx-emoticon src="mxc://example.org/sender-wave" '
      'title="wave">',
    );
    final nodes = _parseInline(':wave:', _catalog(), senderEmotes: sender);
    final element = nodes.whereType<md.Element>().single;
    expect(element.tag, kCustomEmoteTag);
    expect(element.attributes['mxc'], 'mxc://example.org/sender-wave');
  });

  test('インラインコード内は置換しない', () {
    final nodes = _parseInline('`:wave:`', _catalog());
    final elements = _elements(md.Element('p', nodes)).toList();
    expect(elements.any((e) => e.tag == kCustomEmoteTag), isFalse);
    expect(elements.any((e) => e.tag == 'code'), isTrue);
  });

  test('フェンスコード内は置換しない', () {
    final doc = md.Document(inlineSyntaxes: [CustomEmoteSyntax(_catalog())]);
    final nodes = doc.parse('```\n:wave:\n```\n');
    expect(
      nodes.any((n) => _elements(n).any((e) => e.tag == kCustomEmoteTag)),
      isFalse,
    );
    expect(nodes.any((n) => _elements(n).any((e) => e.tag == 'code')), isTrue);
  });

  group('ウィジェット', () {
    late _MockClient client;

    setUp(() {
      useFakeCustomEmojiCache();
      client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('token');
      when(() => client.authenticatedMediaSupported())
          .thenAnswer((_) async => false);
    });

    Widget wrap(Widget child) => ProviderScope(
      overrides: [clientProvider.overrideWithValue(client)],
      child: MaterialApp(home: Scaffold(body: child)),
    );

    Widget image(double size) => const SizedBox();

    testWidgets('MarkdownBody が CustomEmoteImage を描画する', (tester) async {
      final catalog = _catalog();
      await tester.pumpWidget(
        wrap(
          MarkdownBody(
            data: 'hello :wave:!',
            inlineSyntaxes: [CustomEmoteSyntax(catalog)],
            builders: {
              kCustomEmoteTag: CustomEmoteBuilder(
                catalog: catalog,
                imageBuilder: (_, _, _, _, _, _) =>
                    image(kCustomEmoteInlineSize),
              ),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomEmoteImage), findsOneWidget);
      expect(
        tester.widget<MxcImage>(find.byType(MxcImage)).cacheManager,
        same(CustomEmojiCache.instance.manager),
      );
    });

    testWidgets('ジャンボ表示も CustomEmoteImage を並べる', (tester) async {
      await tester.pumpWidget(
        wrap(
          JumboEmoteText(
            body: ':wave:',
            catalog: _catalog(),
            imageBuilder: (_, _, _, _, _, _) => image(kCustomEmoteJumboSize),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomEmoteImage), findsOneWidget);
    });

    testWidgets('ジャンボ表示で Unicode とカスタム絵文字を混在できる', (tester) async {
      await tester.pumpWidget(
        wrap(
          JumboEmoteText(
            body: '😀 :wave:',
            catalog: _catalog(),
            imageBuilder: (_, _, _, _, _, _) => image(kCustomEmoteJumboSize),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomEmoteImage), findsOneWidget);
      expect(find.textContaining('😀'), findsOneWidget);
    });

    testWidgets('画像を表示できないときは :shortcode: を出す', (tester) async {
      await tester.pumpWidget(
        wrap(
          CustomEmoteImage(
            mxc: Uri(scheme: 'mxc', host: 'example.org', path: '/wave'),
            shortcode: 'wave',
            size: kCustomEmoteInlineSize,
            imageBuilder: (_, _, _, _, fallback, _) => fallback,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(':wave:'), findsOneWidget);
    });
  });
}
