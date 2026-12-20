// カスタム絵文字（画像パック）のモデルとパーサー。
//
// matrix SDK の `Room.getImagePacks()` は legacy の `im.ponies.*` しか読まないため、
// stable（MSC2545 / Matrix v1.19）と legacy の両方をここで読む。Matrix SDK に依存しない
// 純粋なロジックにして、JSON の解釈だけをテストできるようにしている。

import 'package:html/parser.dart' as html_parser;

/// shortcode として受け付ける文字（1〜100 文字）。
final _shortcodePattern = RegExp(r'^[A-Za-z0-9_-]{1,100}$');

/// 本文中のカスタム絵文字（`:shortcode:` / `:pack~shortcode:`）。
///
/// 1 つ目のグループがパック（`~` の前、任意）、2 つ目が shortcode。
/// パック部分は state_key 由来の `.` なども許すが、shortcode は MSC2545 の
/// 文法（英数字・`-`・`_`）に限定する。
final customEmotePattern = RegExp(
  r':(?:([A-Za-z0-9_.-]{1,100})~)?([A-Za-z0-9_-]{1,100}):',
);

/// animated として扱う mimetype。
///
/// WebP は静止画のことが多いため、mimetype だけでは animated と判定しない。
/// アニメーション WebP は `is_animated` で判定する。
const _animatedMimeTypes = {'image/gif', 'image/apng'};

/// 幅 / 高さからアスペクト比を求める。分からなければ 1（正方形）。
double emoteAspectRatio(int? width, int? height) {
  if (width == null || height == null || width <= 0 || height <= 0) return 1;
  return width / height;
}

/// 読み上げ用のラベル。body が空なら shortcode を使う。
String emoteSemanticsLabel(String shortcode, String? body) {
  final b = body;
  return b != null && b.trim().isNotEmpty ? b : ':$shortcode:';
}

/// 画像パック 1 枚分のカスタム絵文字。
class EmojiImage {
  const EmojiImage({
    required this.shortcode,
    required this.mxc,
    required this.packId,
    required this.packDisplayName,
    this.body,
    this.width,
    this.height,
    this.animated = false,
  });

  /// `:shortcode:` の shortcode（前後の `:` は含まない）。
  final String shortcode;

  /// 画像の `mxc://` URI。`mxc://` 以外はパーサーが捨てる。
  final Uri mxc;

  /// パックを識別する ID（ルーム ID と state_key など）。
  final String packId;

  /// パックの表示名。
  final String packDisplayName;

  /// 画像の説明（`body`）。読み上げに使う。
  final String? body;

  /// 元画像の幅（`info.w`）。
  final int? width;

  /// 元画像の高さ（`info.h`）。
  final int? height;

  /// アニメーション画像か（`info.is_animated` または mimetype）。
  final bool animated;

  /// 幅 / 高さ。分からなければ 1（正方形）を返す。
  double get aspectRatio => emoteAspectRatio(width, height);

  /// 読み上げ用のラベル。
  String get semanticsLabel => emoteSemanticsLabel(shortcode, body);
}

/// 送信者が `formatted_body` の `<img data-mx-emoticon>` で指定した絵文字。
///
/// 受信側のパックで同じ shortcode が別の画像を指していても、送信者が
/// 意図した mxc を優先して表示するために使う。
class SenderEmoteSet {
  SenderEmoteSet._(this._byShortcode);

  /// 何もないセット。
  static final empty = SenderEmoteSet._(const {});

  final Map<String, List<EmojiImage>> _byShortcode;

  bool get isNotEmpty => _byShortcode.isNotEmpty;

  bool has(String shortcode) => _byShortcode[shortcode]?.isNotEmpty ?? false;

  /// 内容の指紋。Markdown の再パースが必要かを判定するために使う。
  late final String signature = _computeSignature();

  String _computeSignature() {
    final buffer = StringBuffer();
    for (final entry in _byShortcode.entries) {
      buffer
        ..write(entry.key)
        ..write('\u0000');
      for (final image in entry.value) {
        buffer
          ..write(image.mxc)
          ..write('\u0000')
          ..write(image.body ?? '')
          ..write('\u0001');
      }
    }
    return buffer.toString();
  }

  /// 1 回の描画で使うカーソルを作る。
  SenderEmoteCursor cursor() => SenderEmoteCursor._(this);
}

/// 本文に現れた順に送信者の画像を取り出すカーソル。
///
/// 同じメッセージを再描画しても画像が欠けないよう、カーソルは描画ごとに作る。
class SenderEmoteCursor {
  SenderEmoteCursor._(this._set);

  final SenderEmoteSet _set;
  final _cursors = <String, int>{};

  EmojiImage? take(String shortcode) {
    final images = _set._byShortcode[shortcode];
    if (images == null || images.isEmpty) return null;
    final index = _cursors[shortcode] ?? 0;
    if (index >= images.length) return null;
    _cursors[shortcode] = index + 1;
    return images[index];
  }
}

/// `formatted_body` から `img[data-mx-emoticon]` を取り出す。
SenderEmoteSet parseSenderEmotes(String? formattedBody) {
  if (formattedBody == null ||
      formattedBody.isEmpty ||
      !formattedBody.contains('data-mx-emoticon')) {
    return SenderEmoteSet.empty;
  }
  final fragment = html_parser.parseFragment(formattedBody);
  for (final reply in fragment.querySelectorAll('mx-reply')) {
    reply.remove();
  }
  final byShortcode = <String, List<EmojiImage>>{};
  for (final img in fragment.querySelectorAll('img')) {
    if (!img.attributes.containsKey('data-mx-emoticon')) continue;
    final mxc = _mxcUri(img.attributes['src']);
    if (mxc == null) continue;
    final title =
        _normalizeShortcode(img.attributes['title'] ?? '') ??
        _normalizeShortcode(img.attributes['alt'] ?? '');
    if (title == null) continue;
    byShortcode
        .putIfAbsent(title, () => [])
        .add(
          EmojiImage(
            shortcode: title,
            mxc: mxc,
            packId: 'event',
            packDisplayName: '',
            body: _nonEmptyString(img.attributes['alt']),
          ),
        );
  }
  if (byShortcode.isEmpty) return SenderEmoteSet.empty;
  return SenderEmoteSet._(byShortcode);
}

/// 画像パック 1 つ分。
class EmojiPack {
  EmojiPack({
    required this.id,
    required this.slug,
    required this.displayName,
    required this.images,
    this.avatar,
  });

  /// パックを識別する ID。
  final String id;

  /// `:pack~shortcode:` の `pack` 部分。
  final String slug;

  /// パックの表示名。
  final String displayName;

  /// パックのアバター（`mxc://` のみ）。
  final Uri? avatar;

  /// パックに含まれる絵文字（shortcode の重複は先勝ち）。
  final List<EmojiImage> images;
}

/// 収集済みの画像パックと、shortcode / mxc からの索引。
class EmojiCatalog {
  EmojiCatalog(Iterable<EmojiPack> packs) : packs = List.unmodifiable(packs) {
    for (final pack in this.packs) {
      // slug が重複した場合は、パック指定の解決先が曖昧にならないように
      // 先に現れたパックだけを `:pack~shortcode:` の対象にする。
      // （shortcode / mxc の索引には含める。）
      final isFirstPackWithSlug = !_byPack.containsKey(pack.slug);
      final packIndex = _byPack.putIfAbsent(pack.slug, () => {});
      for (final image in pack.images) {
        // 同じ shortcode が複数パックにある場合は収集順で先勝ち。
        _byShortcode.putIfAbsent(image.shortcode, () => image);
        if (isFirstPackWithSlug) {
          packIndex.putIfAbsent(image.shortcode, () => image);
        }
        _byMxc.putIfAbsent(image.mxc.toString(), () => image);
      }
    }
  }

  /// 空のカタログ。
  static final empty = EmojiCatalog(const []);

  final List<EmojiPack> packs;
  final _byShortcode = <String, EmojiImage>{};
  final _byPack = <String, Map<String, EmojiImage>>{};
  final _byMxc = <String, EmojiImage>{};

  /// 内容の指紋。Markdown の再パースが必要かを判定するために使う。
  ///
  /// `MarkdownBody` は inlineSyntaxes が変わっても再パースしないため、
  /// カタログが変わったら key を変えて作り直す。`:pack~shortcode:` は
  /// パックごとの写像を使うので、先勝ちの shortcode だけでなく全パックを
  /// 指紋に含める。
  late final String signature = _computeSignature();

  String _computeSignature() {
    final buffer = StringBuffer();
    for (final pack in packs) {
      buffer
        ..write(pack.slug)
        ..write('\u0000')
        ..write(pack.displayName)
        ..write('\u0002');
      for (final image in pack.images) {
        buffer
          ..write(image.shortcode)
          ..write('\u0000')
          ..write(image.mxc)
          ..write('\u0000')
          ..write(image.body ?? '')
          ..write('\u0000')
          ..write(image.width ?? '')
          ..write('\u0000')
          ..write(image.height ?? '')
          ..write('\u0000')
          ..write(image.animated)
          ..write('\u0001');
      }
    }
    return buffer.toString();
  }

  /// shortcode の一覧（パックを問わない）。
  late final Set<String> shortcodes = Set.unmodifiable(_byShortcode.keys);

  bool get isEmpty => _byShortcode.isEmpty;

  /// shortcode から絵文字を引く。[pack] を指定するとそのパックだけを探す。
  EmojiImage? resolve(String shortcode, {String? pack}) {
    if (pack == null) return _byShortcode[shortcode];
    return _byPack[pack]?[shortcode];
  }

  /// `mxc://` から絵文字を引く（リアクションの表示用）。
  EmojiImage? resolveByMxc(Uri mxc) => _byMxc[mxc.toString()];
}

/// パック名を `:pack~shortcode:` で使える slug にする。
///
/// ASCII の英小文字・数字以外は区切りにし、前後の区切りを落とす。
/// 日本語だけの名前などで空になった場合は、呼び出し側が state_key などへ
/// フォールバックする。
String slugifyPackName(String value) {
  final buffer = StringBuffer();
  var pendingSeparator = false;
  for (final rune in value.toLowerCase().runes) {
    final isAlphaNumeric =
        (rune >= 0x61 && rune <= 0x7a) || (rune >= 0x30 && rune <= 0x39);
    if (isAlphaNumeric) {
      if (pendingSeparator && buffer.isNotEmpty) buffer.write('_');
      buffer.writeCharCode(rune);
      pendingSeparator = false;
    } else if (buffer.isNotEmpty) {
      pendingSeparator = true;
    }
  }
  return buffer.toString();
}

/// 画像パックの JSON を [EmojiPack] にする。壊れたエントリは 1 件ずつ読み飛ばす。
///
/// [id] はパックの識別子、[slug] は `:pack~shortcode:` の `pack` 部分。
EmojiPack? parseEmojiPack(
  Object? json, {
  required String id,
  required String slug,
  String? fallbackDisplayName,
  Uri? fallbackAvatar,
}) {
  if (json is! Map) return null;

  final packJson = _asStringMap(json['pack']);
  final displayName =
      _nonEmptyString(packJson?['display_name']) ??
      _nonEmptyString(fallbackDisplayName) ??
      slug;
  final avatar = _mxcUri(packJson?['avatar_url']) ?? _validMxc(fallbackAvatar);
  final packUsage = _usageOf(packJson?['usage']);

  final entries = <String, Map<String, Object?>>{};
  final images = _asStringMap(json['images']);
  final emoticons = _asStringMap(json['emoticons']);
  final short = _asStringMap(json['short']);

  if (images != null) {
    entries.addAll(_entriesOf(images, legacyKey: false));
  } else if (emoticons != null) {
    entries.addAll(_entriesOf(emoticons, legacyKey: true));
  } else if (short != null) {
    for (final entry in short.entries) {
      final code = _normalizeShortcode(entry.key);
      final url = entry.value;
      if (code == null || url is! String) continue;
      entries.putIfAbsent(code, () => {'url': url});
    }
  }

  final result = <EmojiImage>[];
  final seen = <String>{};
  for (final entry in entries.entries) {
    final shortcode = entry.key;
    if (!seen.add(shortcode)) continue;
    final imageJson = entry.value;

    final image = _parseImage(
      imageJson,
      shortcode: shortcode,
      packId: id,
      packDisplayName: displayName,
      packUsage: packUsage,
    );
    if (image != null) result.add(image);
  }

  return EmojiPack(
    id: id,
    slug: slug,
    displayName: displayName,
    avatar: avatar,
    images: result,
  );
}

EmojiImage? _parseImage(
  Map<String, Object?> json, {
  required String shortcode,
  required String packId,
  required String packDisplayName,
  required List<String>? packUsage,
}) {
  final mxc = _mxcUri(json['url']);
  if (mxc == null) return null;

  final usage = _usageOf(json['usage']) ?? packUsage;
  // usage は画像側を優先。emoticon を含むものだけを対象にし、未指定・空は両方扱う。
  if (usage != null && usage.isNotEmpty && !usage.contains('emoticon')) {
    return null;
  }

  final infoJson = _asStringMap(json['info']);
  final info = infoJson ?? const <String, Object?>{};
  final mimetype = info['mimetype'];
  final animated =
      info['is_animated'] == true ||
      info['org.matrix.msc4230.is_animated'] == true ||
      (mimetype is String &&
          _animatedMimeTypes.contains(
            mimetype.split(';').first.trim().toLowerCase(),
          ));

  return EmojiImage(
    shortcode: shortcode,
    mxc: mxc,
    packId: packId,
    packDisplayName: packDisplayName,
    body: _nonEmptyString(json['body']),
    width: _positiveInt(info['w']),
    height: _positiveInt(info['h']),
    animated: animated,
  );
}

Map<String, Map<String, Object?>> _entriesOf(
  Map<String, Object?> raw, {
  required bool legacyKey,
}) {
  final result = <String, Map<String, Object?>>{};
  for (final entry in raw.entries) {
    final code = legacyKey
        ? _normalizeShortcode(entry.key)
        : (_isShortcode(entry.key) ? entry.key : null);
    if (code == null) continue;
    final value = _asStringMap(entry.value);
    if (value == null) continue;
    result.putIfAbsent(code, () => value);
  }
  return result;
}

String? _normalizeShortcode(String raw) {
  var code = raw;
  if (code.length > 2 && code.startsWith(':') && code.endsWith(':')) {
    code = code.substring(1, code.length - 1);
  }
  return _isShortcode(code) ? code : null;
}

bool _isShortcode(String code) => _shortcodePattern.hasMatch(code);

Uri? _mxcUri(Object? raw) {
  if (raw is! String) return null;
  return _validMxc(Uri.tryParse(raw));
}

Uri? _validMxc(Uri? uri) {
  if (uri == null || uri.scheme != 'mxc' || uri.host.isEmpty) return null;
  return uri;
}

Map<String, Object?>? _asStringMap(Object? raw) {
  if (raw is! Map) return null;
  final result = <String, Object?>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    if (key is String) result[key] = entry.value;
  }
  return result;
}

String? _nonEmptyString(Object? raw) {
  if (raw is! String) return null;
  return raw.trim().isEmpty ? null : raw;
}

int? _positiveInt(Object? raw) {
  final value = raw is num ? raw.toInt() : null;
  return value != null && value > 0 ? value : null;
}

List<String>? _usageOf(Object? raw) {
  if (raw is! List) return null;
  return raw.whereType<String>().toList();
}
