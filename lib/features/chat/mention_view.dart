// メンションのインラインピル表示とハイライト判定。
//
// `formatted_body` の `matrix.to` ユーザーリンク（`<mx-reply>` 除く）および
// `m.mentions` からメンション対象を抽出し、Markdown の inline syntax で
// 独自要素へ変換して WidgetSpan ピルとして描画する。

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/theme.dart';

/// メンションの Markdown 要素タグ。
const kMentionTag = 'x-mention';

final _asciiWordChar = RegExp(r'[A-Za-z0-9_]');
final _asciiTokenPrefixBlockedChar = RegExp(r'[A-Za-z0-9._%+@-]');
final _labelPrefixBlockedChar = RegExp(
  r'[\p{L}\p{M}\p{N}_.%+@-]',
  unicode: true,
);
final _labelSuffixBlockedChar = RegExp(r'[\p{L}\p{M}\p{N}@_+%]', unicode: true);
final _suffixContinuationChar = RegExp(r'[.\-:]');
final _whitespace = RegExp(r'\s');

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;
bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// [index] の直前にある 1 コードポイントを返す（サロゲートペア対応）。
String? codePointBefore(String input, int index) {
  if (index <= 0 || index > input.length) return null;
  var start = index - 1;
  if (_isLowSurrogate(input.codeUnitAt(start)) &&
      start > 0 &&
      _isHighSurrogate(input.codeUnitAt(start - 1))) {
    start--;
  }
  return input.substring(start, index);
}

/// [index] にある 1 コードポイントと、その次の位置を返す（サロゲートペア対応）。
({String char, int end})? codePointAt(String input, int index) {
  if (index < 0 || index >= input.length) return null;
  final unit = input.codeUnitAt(index);
  if (_isHighSurrogate(unit) &&
      index + 1 < input.length &&
      _isLowSurrogate(input.codeUnitAt(index + 1))) {
    return (char: input.substring(index, index + 2), end: index + 2);
  }
  return (char: input.substring(index, index + 1), end: index + 1);
}

bool _isValidMxid(String value) {
  if (!value.startsWith('@') || _whitespace.hasMatch(value)) return false;
  final colon = value.indexOf(':');
  return colon > 1 && colon < value.length - 1;
}

/// 1 件のメッセージイベントから抽出したメンション情報。
class EventMentionSet {
  EventMentionSet._({
    required this.userIds,
    required this.roomMention,
    required this.formattedLabels,
  }) : signature = _buildSignature(userIds, roomMention, formattedLabels);

  static final empty = EventMentionSet._(
    userIds: const {},
    roomMention: false,
    formattedLabels: const {},
  );

  /// メンションされたユーザー ID 群（`m.mentions.user_ids` + `formatted_body`）。
  final Set<String> userIds;

  /// `@room` メンションが有効か（`m.mentions.room == true`）。
  final bool roomMention;

  /// `formatted_body` の `matrix.to` ユーザーリンクから得た `表示ラベル -> userId`。
  final Map<String, String> formattedLabels;

  /// `MarkdownBody` のキャッシュキー用シグネチャ。
  final String signature;

  bool get isEmpty =>
      userIds.isEmpty && !roomMention && formattedLabels.isEmpty;
  bool get isNotEmpty => !isEmpty;

  static String _buildSignature(
    Set<String> userIds,
    bool roomMention,
    Map<String, String> formattedLabels,
  ) {
    if (userIds.isEmpty && !roomMention && formattedLabels.isEmpty) return '';
    final sortedUsers = userIds.toList()..sort();
    final sortedLabels = formattedLabels.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final buf = StringBuffer()
      ..write(roomMention ? '1' : '0')
      ..write('|')
      ..write(sortedUsers.join(','))
      ..write('|');
    for (final entry in sortedLabels) {
      buf
        ..write(entry.key)
        ..write('=')
        ..write(entry.value)
        ..write(';');
    }
    return buf.toString();
  }
}

/// `https://matrix.to/#/@user:server` 形式の URL からユーザー ID を取り出す。
String? parseMatrixToUserId(String? href) {
  if (href == null || href.isEmpty) return null;
  final uri = Uri.tryParse(href);
  if (uri == null) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  if (uri.host != 'matrix.to') return null;
  var fragment = uri.fragment;
  if (fragment.startsWith('/')) fragment = fragment.substring(1);
  if (fragment.isEmpty) return null;
  // クエリパラメータ（?via=... など）が付いていれば落とす。
  final queryIndex = fragment.indexOf('?');
  if (queryIndex >= 0) fragment = fragment.substring(0, queryIndex);
  // ルーム／イベントリンク（!room/$event 等）は除外する。
  if (fragment.contains('/')) return null;
  final String decoded;
  try {
    decoded = Uri.decodeComponent(fragment);
  } on ArgumentError {
    return null;
  }
  if (!_isValidMxid(decoded)) return null;
  return decoded;
}

/// `formatted_body`（`<mx-reply>` 除外）と `m.mentions` からメンション情報を抽出する。
EventMentionSet parseEventMentions({
  String? formattedBody,
  Iterable<String> mentionedUserIds = const [],
  bool roomMention = false,
}) {
  final userIds = <String>{
    for (final id in mentionedUserIds)
      if (_isValidMxid(id)) id,
  };
  final formattedLabels = <String, String>{};

  if (formattedBody != null &&
      formattedBody.isNotEmpty &&
      formattedBody.toLowerCase().contains('matrix.to')) {
    final fragment = html_parser.parseFragment(formattedBody);
    for (final reply in fragment.querySelectorAll('mx-reply')) {
      reply.remove();
    }
    for (final anchor in fragment.querySelectorAll('a')) {
      final userId = parseMatrixToUserId(anchor.attributes['href']);
      if (userId == null) continue;
      userIds.add(userId);
      final label = anchor.text.trim();
      if (label.isNotEmpty) {
        formattedLabels.putIfAbsent(label, () => userId);
      }
    }
  }

  if (userIds.isEmpty && !roomMention && formattedLabels.isEmpty) {
    return EventMentionSet.empty;
  }
  return EventMentionSet._(
    userIds: Set.unmodifiable(userIds),
    roomMention: roomMention,
    formattedLabels: Map.unmodifiable(formattedLabels),
  );
}

/// [Event] からメンション情報を抽出する便利関数。
EventMentionSet parseMentionsOfEvent(Event display) {
  final mentions = display.mentions;
  return parseEventMentions(
    formattedBody: display.formattedText,
    mentionedUserIds: mentions.userIds,
    roomMention: mentions.room,
  );
}

/// 自分宛のメンションまたは `@room` メンションで、メッセージ行をハイライトすべきか。
///
/// 自分の送信イベントはハイライトしない（自己リプライ等で SDK が自ユーザー ID を
/// `m.mentions` に入れた場合も含む）。`m.mentions` に加え、レガシークライアントの
/// `formatted_body` 経由メンションとも一貫させるため [mentions] を参照する。
bool isHighlightedForUser(
  Event event,
  String? myUserId, {
  EventMentionSet? mentions,
}) {
  if (myUserId == null || event.redacted) return false;
  if (event.senderId == myUserId) return false;
  final resolved = mentions ?? parseMentionsOfEvent(event);
  return resolved.roomMention || resolved.userIds.contains(myUserId);
}

/// 本文中のメンション文字列を独自 Markdown 要素へ変換する inline syntax。
class MentionInlineSyntax extends md.InlineSyntax {
  MentionInlineSyntax(this.mentions) : super(_buildPattern(mentions));

  final EventMentionSet mentions;

  static String _buildPattern(EventMentionSet mentions) {
    final tokens = <String>{
      ...mentions.formattedLabels.keys,
      ...mentions.userIds,
      if (mentions.roomMention) '@room',
    };
    if (tokens.isEmpty) return r'(?!)';
    final sorted = tokens.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return sorted.map(RegExp.escape).join('|');
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final raw = match[0]!;
    final input = match.input;
    final start = match.start;
    final end = match.end;

    bool emitPlain() {
      parser.addNode(md.Text(raw));
      return true;
    }

    final startsWithAt = raw.startsWith('@');

    // 前方境界チェック:
    // - `@` 始まり: ASCII/MXID の識別子文字のみを除外し、日本語に隣接
    //   （よろしく@bob:example.org）してもピル化する。
    //   メールアドレスや MXID の一部（foo@bar / @@bob）は誤認しない。
    // - 表示名ラベル: Unicode 単語文字・`@`・MXID/メールローカル部文字の
    //   途中（Bobby の Bob、山田太郎 の 太郎、Bob@example.com）を誤認しない。
    if (start > 0) {
      final prev = codePointBefore(input, start);
      if (prev != null) {
        if (startsWithAt) {
          if (_asciiTokenPrefixBlockedChar.hasMatch(prev)) return emitPlain();
        } else {
          if (_labelPrefixBlockedChar.hasMatch(prev)) return emitPlain();
        }
      }
    }

    // 後方境界チェック:
    // - `@` 始まり: ASCII 単語文字（@rooms の @room）を除外。
    //   `.` `-` `:` の直後が ASCII 識別子文字ならドメイン/識別子の一部として除外する
    //   （@alice:other.org の @alice）。句読点（@room. / @room: こんにちは）は許可。
    // - 表示名ラベル: Unicode 単語文字・`@`・`_`・`+`・`%` が続く場合は除外。
    //   `.` `-` `:` の直後が ASCII 識別子文字なら除外し、日本語文字が続く場合は
    //   句読点として許可する（Bob:こんにちは / Bob:example.org）。
    if (end < input.length) {
      final next = codePointAt(input, end);
      if (next != null) {
        if (startsWithAt) {
          if (_asciiWordChar.hasMatch(next.char)) return emitPlain();
        } else {
          if (_labelSuffixBlockedChar.hasMatch(next.char)) return emitPlain();
        }
        if (_suffixContinuationChar.hasMatch(next.char)) {
          final after = codePointAt(input, next.end);
          if (after != null && _asciiWordChar.hasMatch(after.char)) {
            return emitPlain();
          }
        }
      }
    }

    if (mentions.roomMention && raw == '@room') {
      final element = md.Element.text(kMentionTag, raw)
        ..attributes['kind'] = 'room';
      parser.addNode(element);
      return true;
    }

    final userId =
        mentions.formattedLabels[raw] ??
        (mentions.userIds.contains(raw) ? raw : null);
    if (userId == null) return emitPlain();

    final element = md.Element.text(kMentionTag, raw)
      ..attributes['kind'] = 'user'
      ..attributes['userId'] = userId
      ..attributes['label'] = raw;
    parser.addNode(element);
    return true;
  }
}

/// `kMentionTag` 要素をインラインピルの WidgetSpan へ変換するビルダー。
class MentionPillBuilder extends MarkdownElementBuilder {
  MentionPillBuilder({this.room, this.myUserId});

  final Room? room;
  final String? myUserId;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final kind = element.attributes['kind'];
    if (kind == 'room') {
      return const Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: MentionPill(label: '@room', highlight: true),
            ),
          ],
        ),
      );
    }

    final userId = element.attributes['userId'];
    if (userId == null || userId.isEmpty) return null;
    final rawLabel = element.attributes['label'] ?? element.textContent;
    final displayName = _resolveDisplayName(userId, rawLabel);
    final pillLabel = displayName.startsWith('@')
        ? displayName
        : '@$displayName';
    final isMe = myUserId != null && userId == myUserId;

    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: MentionPill(label: pillLabel, highlight: isMe),
          ),
        ],
      ),
    );
  }

  String _resolveDisplayName(String userId, String rawLabel) {
    final currentRoom = room;
    User? user;
    if (currentRoom != null) {
      user = currentRoom.unsafeGetUserFromMemoryOrFallback(UserId(userId));
      final explicitName = user.displayName?.trim();
      if (explicitName != null && explicitName.isNotEmpty) return explicitName;
    }
    if (rawLabel.isNotEmpty && rawLabel != userId) return rawLabel;
    if (user != null) {
      final fallback = user.calcDisplayname();
      if (fallback.isNotEmpty) return fallback;
    }
    return userId;
  }
}

/// 本文中にインライン表示するメンションピル。
class MentionPill extends StatelessWidget {
  const MentionPill({super.key, required this.label, required this.highlight});

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: highlight ? colors.accentSurface : colors.cardRaised,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: highlight
                ? colors.accent.withValues(alpha: 0.8)
                : colors.info.withValues(alpha: 0.55),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
            color: highlight ? colors.accentText : colors.info,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}
