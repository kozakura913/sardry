// カスタム絵文字のインライン表示。
//
// Markdown の inline syntax で `:shortcode:` / `:pack~shortcode:` を独自要素に変換し、
// MarkdownElementBuilder が WidgetSpan を返す。返した Text.rich は前後のテキストと
// 1 つの RichText にマージされるので、インラインで自然に折り返される。

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show ThumbnailMethod;

import '../../app/theme.dart';
import '../../app/widgets/mxc_image.dart';
import 'custom_emoji_cache.dart';
import 'emoji_packs.dart';

/// 本文中のインライン表示に使うカスタム絵文字の大きさ。
const kCustomEmoteInlineSize = 20.0;

/// 絵文字だけのメッセージ（ジャンボ表示）に使う大きさ。
const kCustomEmoteJumboSize = 36.0;

/// カスタム絵文字の Markdown 要素のタグ。
const kCustomEmoteTag = 'x-custom-emote';

/// `:shortcode:` / `:pack~shortcode:` を独自要素へ置き換える inline syntax。
///
/// 未知の shortcode は元の文字列のまま残す。コードスパン内は Markdown パーサーが
/// 先に処理するため置換されない。
class CustomEmoteSyntax extends md.InlineSyntax {
  CustomEmoteSyntax(this.catalog, {SenderEmoteSet? senderEmotes})
    : _senderCursor = senderEmotes?.cursor(),
      super(customEmotePattern.pattern, startCharacter: 0x3a);

  final EmojiCatalog catalog;

  /// 送信者が `formatted_body` で指定した画像。あればカタログより優先する。
  final SenderEmoteCursor? _senderCursor;

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final raw = match[0]!;
    final pack = match[1];
    final shortcode = match[2]!;
    final image =
        _senderCursor?.take(shortcode) ??
        catalog.resolve(shortcode, pack: pack);
    if (image == null) {
      // 未知の shortcode はテキストとしてそのまま残す。
      parser.addNode(md.Text(raw));
      return true;
    }

    final element = md.Element.text(kCustomEmoteTag, raw)
      ..attributes['shortcode'] = image.shortcode
      ..attributes['mxc'] = image.mxc.toString();
    final body = image.body;
    if (body != null) element.attributes['body'] = body;
    if (image.width != null) element.attributes['w'] = '${image.width}';
    if (image.height != null) element.attributes['h'] = '${image.height}';
    if (image.animated) element.attributes['animated'] = 'true';
    parser.addNode(element);
    return true;
  }
}

/// 独自要素を WidgetSpan に変換する。
class CustomEmoteBuilder extends MarkdownElementBuilder {
  CustomEmoteBuilder({
    required this.catalog,
    this.size = kCustomEmoteInlineSize,
    @visibleForTesting this.imageBuilder,
  });

  final EmojiCatalog catalog;
  final double size;
  final MxcImageBuilder? imageBuilder;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final mxc = Uri.tryParse(element.attributes['mxc'] ?? '');
    if (mxc == null || mxc.scheme != 'mxc') return null;
    final known = catalog.resolveByMxc(mxc);
    final shortcode =
        element.attributes['shortcode'] ??
        known?.shortcode ??
        element.textContent;
    final image = CustomEmoteImage(
      mxc: mxc,
      shortcode: shortcode,
      body: element.attributes['body'] ?? known?.body,
      width: int.tryParse(element.attributes['w'] ?? '') ?? known?.width,
      height: int.tryParse(element.attributes['h'] ?? '') ?? known?.height,
      animated:
          element.attributes['animated'] == 'true' ||
          (known?.animated ?? false),
      size: size,
      imageBuilder: imageBuilder,
    );
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(alignment: PlaceholderAlignment.middle, child: image),
        ],
      ),
    );
  }
}

/// mxc のカスタム絵文字 1 個。読み込み中・失敗時は `:shortcode:` を出す。
class CustomEmoteImage extends StatelessWidget {
  const CustomEmoteImage({
    super.key,
    required this.mxc,
    required this.shortcode,
    this.body,
    this.width,
    this.height,
    this.animated = false,
    required this.size,
    this.tooltip = true,
    @visibleForTesting this.imageBuilder,
  });

  factory CustomEmoteImage.of(
    EmojiImage image, {
    Key? key,
    required double size,
    bool tooltip = true,
    MxcImageBuilder? imageBuilder,
  }) => CustomEmoteImage(
    key: key,
    mxc: image.mxc,
    shortcode: image.shortcode,
    body: image.body,
    width: image.width,
    height: image.height,
    animated: image.animated,
    size: size,
    tooltip: tooltip,
    imageBuilder: imageBuilder,
  );

  final Uri mxc;
  final String shortcode;
  final String? body;
  final int? width;
  final int? height;
  final bool animated;
  final double size;
  final bool tooltip;
  final MxcImageBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    // 本文の文字サイズ設定に合わせる。
    final scaledSize = MediaQuery.textScalerOf(context).scale(size);
    final ratio = emoteAspectRatio(width, height).clamp(0.25, 4.0);
    final w = ratio >= 1 ? scaledSize : scaledSize * ratio;
    final h = ratio >= 1 ? scaledSize / ratio : scaledSize;
    final fallback = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          ':$shortcode:',
          style: TextStyle(
            fontSize: scaledSize * 0.5,
            color: MvColors.textMuted,
          ),
        ),
      ),
    );
    final image = SizedBox(
      width: w,
      height: h,
      child: MxcImage(
        uri: mxc,
        size: scaledSize,
        fit: BoxFit.contain,
        thumbnailMethod: ThumbnailMethod.scale,
        animated: animated,
        cacheManager: CustomEmojiCache.instance.manager,
        placeholder: fallback,
        // テストで画像リクエストを差し替えるためのフック。
        // ignore: invalid_use_of_visible_for_testing_member
        imageBuilder: imageBuilder,
      ),
    );
    final labeled = Semantics(
      image: true,
      label: emoteSemanticsLabel(shortcode, body),
      child: image,
    );
    if (!tooltip) return labeled;
    // モバイルの長押しはメッセージのアクションシートに譲る。
    return Tooltip(
      message: ':$shortcode:',
      triggerMode: TooltipTriggerMode.manual,
      child: labeled,
    );
  }
}

/// 絵文字だけのメッセージを大きく表示する（Markdown を通さない）。
///
/// `#️⃣` や `*️⃣` が見出し・強調として解釈されるのを避けるため、書記素クラスタと
/// カスタム絵文字の WidgetSpan を直接並べる。
class JumboEmoteText extends StatelessWidget {
  const JumboEmoteText({
    super.key,
    required this.body,
    required this.catalog,
    this.senderEmotes,
    this.size = kCustomEmoteJumboSize,
    @visibleForTesting this.imageBuilder,
  });

  final String body;
  final EmojiCatalog catalog;
  final SenderEmoteSet? senderEmotes;
  final double size;
  final MxcImageBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: _spans()),
      style: TextStyle(fontSize: size),
    );
  }

  List<InlineSpan> _spans() {
    final spans = <InlineSpan>[];
    final buffer = StringBuffer();
    final senderCursor = senderEmotes?.cursor();

    void flush() {
      if (buffer.isEmpty) return;
      spans.add(TextSpan(text: buffer.toString()));
      buffer.clear();
    }

    var skipUntil = 0;
    var offset = 0;
    for (final cluster in body.characters) {
      final start = offset;
      offset += cluster.length;
      if (start < skipUntil) continue;

      if (cluster == ':') {
        final match = customEmotePattern.matchAsPrefix(body, start);
        if (match != null) {
          final pack = match[1];
          final shortcode = match[2]!;
          final emote =
              senderCursor?.take(shortcode) ??
              catalog.resolve(shortcode, pack: pack);
          if (emote != null) {
            flush();
            spans.add(
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: CustomEmoteImage.of(
                  emote,
                  size: size,
                  imageBuilder: imageBuilder,
                ),
              ),
            );
            skipUntil = start + match[0]!.length;
            continue;
          }
        }
      }
      buffer.write(cluster);
    }
    flush();
    return spans;
  }
}
