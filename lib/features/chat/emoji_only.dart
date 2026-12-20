// 絵文字だけのメッセージを大きく表示するための判定。
//
// matrix SDK の `Event.onlyEmotes` / `numberEmotes` は U+2000〜U+3300 を丸ごと絵文字として
// 扱うため、ひらがな・カタカナ・全角記号（「てす」「あ」「〜」など）まで絵文字と判定してしまう
// （issue #86）。ここでは書記素クラスタ単位で、Unicode の絵文字プロパティを持つものだけを数える。

import 'package:flutter/widgets.dart' show StringCharacters;

import 'emoji_packs.dart';

/// 大きく表示する絵文字の最大個数。
const kJumboEmojiMax = 3;

/// 絵文字を表す書記素クラスタか。
///
/// 絵文字の基底文字（Extended_Pictographic のうち Emoji プロパティを持つもの）、既定で
/// 絵文字表示の文字（Emoji_Presentation、国旗の地域指示子を含む）、キーキャップ（1️⃣ など）を
/// 含むクラスタを絵文字とみなす。Extended_Pictographic は将来の絵文字用の予約も含む広い集合なので、
/// Emoji との積集合にして、絵文字ではないテキスト用の記号を拾わないようにする。
/// （\p{Emoji} 単体だと数字・#・* も入るため、Extended_Pictographic で絞る。）
final _emojiCluster = RegExp(
  // valid_regexps は `unicode: true` の \p{…} を解釈できず誤検知する（実行時は正しく動く）。
  // ignore: valid_regexps
  r'(?=\p{Extended_Pictographic})\p{Emoji}|\p{Emoji_Presentation}|\u{20E3}',
  unicode: true,
);

/// 本文が絵文字（と空白）だけなら絵文字の個数を、そうでなければ null を返す。
///
/// [catalog] または [senderEmotes] で解決できる
/// `:shortcode:` / `:pack~shortcode:` も 1 個として数える。
/// 解決できない shortcode はただのテキストとして扱う。
int? emojiOnlyCount(
  String body, {
  EmojiCatalog? catalog,
  SenderEmoteSet? senderEmotes,
}) {
  var count = 0;
  final senderCursor = senderEmotes?.cursor();
  // カスタム絵文字のトークンを 1 つ読んだら、その範囲の書記素クラスタを飛ばす。
  var skipUntil = 0;
  var offset = 0;
  for (final cluster in body.characters) {
    final start = offset;
    offset += cluster.length;
    if (start < skipUntil) continue;

    if ((catalog != null || senderCursor != null) && cluster == ':') {
      final custom = customEmotePattern.matchAsPrefix(body, start);
      if (custom != null) {
        final pack = custom[1];
        final shortcode = custom[2]!;
        final image =
            senderCursor?.take(shortcode) ??
            catalog?.resolve(shortcode, pack: pack);
        if (image != null) {
          count++;
          skipUntil = start + custom[0]!.length;
          continue;
        }
      }
    }

    if (cluster.trim().isEmpty) continue;
    if (!_emojiCluster.hasMatch(cluster)) return null;
    count++;
  }
  return count == 0 ? null : count;
}

/// 絵文字だけで、かつ [kJumboEmojiMax] 個以下なら大きく表示する。
bool isJumboEmoji(
  String body, {
  EmojiCatalog? catalog,
  SenderEmoteSet? senderEmotes,
}) {
  final count = emojiOnlyCount(
    body,
    catalog: catalog,
    senderEmotes: senderEmotes,
  );
  return count != null && count <= kJumboEmojiMax;
}
