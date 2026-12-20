import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/chat/emoji_only.dart';
import 'package:sardry/features/chat/emoji_packs.dart';

EmojiImage _image(String shortcode, String packId) => EmojiImage(
  shortcode: shortcode,
  mxc: Uri.parse('mxc://example.org/$packId-$shortcode'),
  packId: packId,
  packDisplayName: packId,
);

void main() {
  group('emojiOnlyCount', () {
    test('ひらがな・カタカナ・全角記号は絵文字ではない（#86）', () {
      for (final s in [
        'あ',
        'てす',
        'てすと',
        'テスト',
        'ー',
        '〜',
        '、。',
        '「」',
        '亜',
        'tes',
      ]) {
        expect(emojiOnlyCount(s), isNull, reason: s);
        expect(isJumboEmoji(s), isFalse, reason: s);
      }
    });

    test('絵文字だけなら書記素クラスタ単位で数える', () {
      expect(emojiOnlyCount('😀'), 1);
      expect(emojiOnlyCount('😀 😀'), 2);
      expect(emojiOnlyCount('👍🏽'), 1); // 肌の色の修飾
      expect(emojiOnlyCount('👨‍👩‍👧'), 1); // ZWJ シーケンス
      expect(emojiOnlyCount('🇯🇵'), 1); // 国旗
      expect(emojiOnlyCount('1️⃣'), 1); // キーキャップ
      expect(emojiOnlyCount('❤️'), 1);
      expect(emojiOnlyCount('❤'), 1);
      expect(emojiOnlyCount(' 🎉\n'), 1);
    });

    test('テキスト用の記号は絵文字ではない', () {
      for (final s in ['★', '☆', '♪', '♫', '※', '→', '○', '■']) {
        expect(emojiOnlyCount(s), isNull, reason: s);
      }
    });

    test('絵文字としても使う記号は異体字セレクタの有無によらず 1 個', () {
      for (final s in ['©', '©️', '™', '™️', '❤', '❤️', '#️⃣']) {
        expect(emojiOnlyCount(s), 1, reason: s);
      }
    });

    test('文字が混ざっていれば null', () {
      expect(emojiOnlyCount('あ😀'), isNull);
      expect(emojiOnlyCount('ok 👍'), isNull);
      expect(emojiOnlyCount('1'), isNull);
    });

    test('空や空白だけは null', () {
      expect(emojiOnlyCount(''), isNull);
      expect(emojiOnlyCount('  \n'), isNull);
    });
  });

  test('isJumboEmoji は 3 個まで', () {
    expect(isJumboEmoji('😀😀😀'), isTrue);
    expect(isJumboEmoji('😀😀😀😀'), isFalse);
  });

  group('カスタム絵文字', () {
    EmojiCatalog catalog() => EmojiCatalog([
      EmojiPack(
        id: 'my-pack',
        slug: 'my-pack',
        displayName: 'My Pack',
        images: [_image('wave', 'my-pack'), _image('party', 'my-pack')],
      ),
      EmojiPack(
        id: 'other',
        slug: 'other',
        displayName: 'Other',
        images: [_image('wave', 'other')],
      ),
    ]);

    test('既知の shortcode を 1 個として数える', () {
      final c = catalog();
      expect(emojiOnlyCount(':wave:', catalog: c), 1);
      expect(emojiOnlyCount(':wave: :party:', catalog: c), 2);
      expect(emojiOnlyCount(':wave: 😀 :party:', catalog: c), 3);
    });

    test('パック指定つき shortcode も数える', () {
      final c = catalog();
      expect(emojiOnlyCount(':my-pack~wave:', catalog: c), 1);
      expect(emojiOnlyCount(':other~wave:', catalog: c), 1);
      // 解決できないパック指定が混ざると、絵文字だけのメッセージではない。
      expect(
        emojiOnlyCount(':my-pack~wave: :other~party:', catalog: c),
        isNull,
      );
    });

    test('パック指定が解決できない shortcode はテキスト扱い', () {
      final c = catalog();
      expect(emojiOnlyCount(':nope~wave:', catalog: c), isNull);
      expect(emojiOnlyCount(':my-pack~unknown:', catalog: c), isNull);
    });

    test('未知の shortcode はテキスト扱い', () {
      final c = catalog();
      expect(emojiOnlyCount(':unknown:', catalog: c), isNull);
      expect(emojiOnlyCount('😀 :unknown:', catalog: c), isNull);
      expect(emojiOnlyCount(':wave:', catalog: EmojiCatalog.empty), isNull);
    });

    test('テキストが混ざっていれば null', () {
      final c = catalog();
      expect(emojiOnlyCount('hello :wave:', catalog: c), isNull);
      expect(emojiOnlyCount(':wave: あ', catalog: c), isNull);
    });

    test('カスタム絵文字も 3 個までジャンボ、4 個以上は通常表示', () {
      final c = catalog();
      expect(isJumboEmoji(':wave: :party: :wave:', catalog: c), isTrue);
      expect(
        isJumboEmoji(':wave: :party: :wave: :party:', catalog: c),
        isFalse,
      );
    });

    test('catalog がなくても senderEmotes だけで shortcode を数える', () {
      final sender = parseSenderEmotes(
        '<img data-mx-emoticon src="mxc://example.org/sender-wave" '
        'title="wave">'
        '<img data-mx-emoticon src="mxc://example.org/sender-party" '
        'title="party">',
      );
      expect(emojiOnlyCount(':wave:', senderEmotes: sender), 1);
      expect(emojiOnlyCount(':wave: :party:', senderEmotes: sender), 2);
      expect(emojiOnlyCount(':unknown:', senderEmotes: sender), isNull);
      expect(
        emojiOnlyCount(':wave:', senderEmotes: SenderEmoteSet.empty),
        isNull,
      );
    });

    test('senderEmotes の重複 shortcode は出現ごとに消費し、尽きたら catalog へフォールバックする', () {
      final c = catalog();
      final sender = parseSenderEmotes(
        '<img data-mx-emoticon src="mxc://example.org/sender-1" '
        'title="wave">'
        '<img data-mx-emoticon src="mxc://example.org/sender-2" '
        'title="wave">',
      );
      expect(emojiOnlyCount(':wave:', senderEmotes: sender), 1);
      expect(emojiOnlyCount(':wave: :wave:', senderEmotes: sender), 2);
      expect(
        emojiOnlyCount(
          ':wave: :wave: :wave:',
          catalog: c,
          senderEmotes: sender,
        ),
        3,
      );
      expect(
        emojiOnlyCount(':wave: :wave: :wave:', senderEmotes: sender),
        isNull,
      );
      expect(
        isJumboEmoji(':wave: :wave: :wave:', catalog: c, senderEmotes: sender),
        isTrue,
      );
    });
  });
}
