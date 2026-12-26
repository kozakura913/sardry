// ルームリンク（Matrix ルーム ID・エイリアス・matrix.to URL）の
// インラインピル表示。タップ遷移・参加処理は room_link_actions.dart。
//
// `formatted_body` の `matrix.to` ルームリンク（`<mx-reply>` 除く）、本文中の
// 直接 URL、プレーンテキストの `#alias:server` を Markdown の inline syntax で
// 独自要素へ変換し、WidgetSpan ピルとして描画する。

import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../core/client_manager.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';
import 'mention_view.dart' show codePointAt, codePointBefore;
import 'room_link_actions.dart' show openRoomLink;

export 'room_link_actions.dart' show openRoomLink;

/// ルームリンクの Markdown 要素タグ。
const kRoomLinkTag = 'x-room-link';
const _urlPatternSource = r"https?://[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+";
const _plainAliasPattern =
    r'#[A-Za-z0-9._=\-+%~]+:[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*(?::[0-9]+)?';
const _urlTrailingPunctuation = '.,!?;:)]}\'"';

final _whitespace = RegExp(r'\s');
final _asciiWord = RegExp(r'[A-Za-z0-9_]');
final _urlPattern = RegExp(_urlPatternSource, caseSensitive: false);
final _labelPrefix = RegExp(r'[\p{L}\p{M}\p{N}_.%+@-]', unicode: true);
final _labelSuffix = RegExp(r'[\p{L}\p{M}\p{N}@_+%]', unicode: true);
final _contChar = RegExp(r'[.\-:]');
final _idPrefix = RegExp(r'[A-Za-z0-9._%+@/?#&=:-]');
final _idSuffix = RegExp(r'[A-Za-z0-9@_+%/?#&=]');
final _urlPrefix = RegExp(r'[A-Za-z0-9._%+@/:-]');
final _urlLike = RegExp(r'^https?://', caseSensitive: false);

bool _isValidRoomId(String value) {
  if (!value.startsWith('!') ||
      value.length < 2 ||
      _whitespace.hasMatch(value)) {
    return false;
  }
  final colon = value.indexOf(':');
  return colon < 0 || (colon > 1 && colon < value.length - 1);
}

bool _isValidRoomAlias(String value) {
  if (!value.startsWith('#') ||
      value.length < 2 ||
      _whitespace.hasMatch(value)) {
    return false;
  }
  final colon = value.indexOf(':');
  return colon > 1 && colon < value.length - 1;
}

List<String> _parseViaParameters(String query) {
  if (query.isEmpty) return const [];
  try {
    return Uri.tryParse('https://x?$query')?.queryParametersAll['via'] ??
        const [];
  } on FormatException {
    return const [];
  }
}

/// `matrix.to` のルームリンク先（ルーム ID またはエイリアス）と `via`。
class MatrixRoomLink {
  const MatrixRoomLink({required this.target, List<String> via = const []})
    // ignore: prefer_initializing_formals
    : _via = via;

  final String target;
  final List<String> _via;

  /// 正規化（空文字・重複除去）済みの `via` ホームサーバー一覧。
  List<String> get via => List<String>.unmodifiable(normalizeSpaceVia(_via));
  bool get isRoomId => target.startsWith('!');
  bool get isAlias => target.startsWith('#');

  static const _viaEquality = ListEquality<String>();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MatrixRoomLink &&
          other.target == target &&
          _viaEquality.equals(other.via, via);

  @override
  int get hashCode => Object.hash(target, _viaEquality.hash(via));

  @override
  String toString() => 'MatrixRoomLink(target: $target, via: $via)';
}

/// `https://matrix.to/#/...` 形式の URL からルーム ID / エイリアスを抽出する。
MatrixRoomLink? parseMatrixToRoomLink(String? href) {
  if (href == null || href.isEmpty) return null;
  final uri = Uri.tryParse(href);
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return null;
  if (uri.host.toLowerCase() != 'matrix.to') return null;

  var fragment = uri.fragment;
  if (fragment.startsWith('/')) fragment = fragment.substring(1);
  if (fragment.isEmpty) return null;

  final queryIndex = fragment.indexOf('?');
  final path = queryIndex >= 0 ? fragment.substring(0, queryIndex) : fragment;
  final query = queryIndex >= 0 ? fragment.substring(queryIndex + 1) : '';
  if (path.isEmpty || path.contains('/')) return null;

  final String decoded;
  try {
    decoded = Uri.decodeComponent(path);
  } on ArgumentError {
    return null;
  }
  if (decoded.contains('/')) return null;
  if (!_isValidRoomId(decoded) && !_isValidRoomAlias(decoded)) return null;
  return MatrixRoomLink(target: decoded, via: _parseViaParameters(query));
}

/// 1 件のメッセージイベントから抽出したルームリンク情報。
class EventRoomLinkSet {
  EventRoomLinkSet._({
    required this.linksByTarget,
    required this.formattedLabels,
  }) : signature = _buildSignature(linksByTarget, formattedLabels);

  static final empty = EventRoomLinkSet._(
    linksByTarget: const {},
    formattedLabels: const {},
  );

  final Map<String, MatrixRoomLink> linksByTarget;
  final Map<String, String> formattedLabels;
  final String signature;

  bool get isEmpty => linksByTarget.isEmpty && formattedLabels.isEmpty;
  bool get isNotEmpty => !isEmpty;

  static String _buildSignature(
    Map<String, MatrixRoomLink> linksByTarget,
    Map<String, String> formattedLabels,
  ) {
    if (linksByTarget.isEmpty && formattedLabels.isEmpty) return '';
    final targets = linksByTarget.keys.toList()..sort();
    final labels = formattedLabels.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return '${targets.map((t) => '$t|${linksByTarget[t]!.via.join(',')};').join()}#'
        '${labels.map((e) => '${e.key}=${e.value};').join()}';
  }
}

/// `formatted_body`（`<mx-reply>` 除外）からルームリンク情報を抽出する。
EventRoomLinkSet parseEventRoomLinks({String? formattedBody}) {
  final linksByTarget = <String, MatrixRoomLink>{};
  final formattedLabels = <String, String>{};
  if (formattedBody != null &&
      formattedBody.toLowerCase().contains('matrix.to')) {
    final fragment = html_parser.parseFragment(formattedBody);
    for (final reply in fragment.querySelectorAll('mx-reply')) {
      reply.remove();
    }
    for (final anchor in fragment.querySelectorAll('a')) {
      final link = parseMatrixToRoomLink(anchor.attributes['href']);
      if (link == null) continue;
      linksByTarget.putIfAbsent(link.target, () => link);
      final label = anchor.text.trim();
      if (label.isNotEmpty) {
        formattedLabels.putIfAbsent(label, () => link.target);
      }
    }
  }
  if (linksByTarget.isEmpty && formattedLabels.isEmpty) {
    return EventRoomLinkSet.empty;
  }
  return EventRoomLinkSet._(
    linksByTarget: Map.unmodifiable(linksByTarget),
    formattedLabels: Map.unmodifiable(formattedLabels),
  );
}

bool _matchesBoundary(
  String input,
  int start,
  int end, {
  required RegExp prefixBlocked,
  required RegExp suffixBlocked,
  bool blockColonIdSuffix = false,
}) {
  if (start > 0) {
    final prev = codePointBefore(input, start);
    if (prev != null && prefixBlocked.hasMatch(prev)) return false;
  }
  if (end >= input.length) return true;
  final next = codePointAt(input, end);
  if (next == null) return true;
  if (suffixBlocked.hasMatch(next.char)) return false;
  if (!_contChar.hasMatch(next.char)) return true;
  final after = codePointAt(input, next.end);
  if (after == null) return true;
  return !(_asciiWord.hasMatch(after.char) ||
      (blockColonIdSuffix &&
          next.char == ':' &&
          suffixBlocked.hasMatch(after.char)));
}

bool _matchesIdBoundary(String input, int start, int end) => _matchesBoundary(
  input,
  start,
  end,
  prefixBlocked: _idPrefix,
  suffixBlocked: _idSuffix,
  blockColonIdSuffix: true,
);

bool _matchesUrlPrefix(String input, int start) {
  if (start <= 0) return true;
  final prev = codePointBefore(input, start);
  return prev == null || !_urlPrefix.hasMatch(prev);
}

bool _matchesTokenBoundary(String input, int start, int end, String raw) {
  if (_urlLike.hasMatch(raw)) return _matchesUrlPrefix(input, start);
  if (raw.startsWith('!') || raw.startsWith('#')) {
    return _matchesIdBoundary(input, start, end);
  }
  return _matchesBoundary(
    input,
    start,
    end,
    prefixBlocked: _labelPrefix,
    suffixBlocked: _labelSuffix,
  );
}

String _trimUrlTrailingPunctuation(String raw) {
  var end = raw.length;
  while (end > 0 && _urlTrailingPunctuation.contains(raw[end - 1])) {
    end--;
  }
  return raw.substring(0, end);
}

md.Element _roomLinkElement(MatrixRoomLink link, String label) =>
    md.Element.text(kRoomLinkTag, label)
      ..attributes['target'] = link.target
      ..attributes['via'] = link.via.join(',')
      ..attributes['label'] = label;

/// 本文中のルームリンクを独自 Markdown 要素へ変換する inline syntax。
class RoomLinkInlineSyntax extends md.InlineSyntax {
  RoomLinkInlineSyntax(this.links) : super(_buildPattern(links));

  final EventRoomLinkSet links;

  static String _buildPattern(EventRoomLinkSet links) {
    final tokens = {...links.formattedLabels.keys, ...links.linksByTarget.keys}
      ..removeWhere((t) => t.isEmpty);
    final sorted = tokens.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return [
      if (sorted.isNotEmpty) sorted.map(RegExp.escape).join('|'),
      _urlPatternSource,
      _plainAliasPattern,
    ].join('|');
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

    // 1. formatted_body 由来の表示ラベル・リンク先トークン。
    final formattedTarget = links.formattedLabels[raw];
    final hasLinkToken = links.linksByTarget.containsKey(raw);
    if (formattedTarget != null || hasLinkToken) {
      if (!_matchesTokenBoundary(input, start, end, raw)) return emitPlain();
      // ラベルが URL の先頭部分と一致する場合に URL を分断しない。
      if (!_urlLike.hasMatch(raw)) {
        final url = _urlPattern.matchAsPrefix(input, start);
        if (url != null && url.end > end) return emitPlain();
      }
      final target = formattedTarget ?? raw;
      final link =
          links.linksByTarget[target] ?? MatrixRoomLink(target: target);
      parser.addNode(_roomLinkElement(link, raw));
      return true;
    }
    // 2. 本文中の直接 URL。
    if (_urlLike.hasMatch(raw)) {
      if (!_matchesUrlPrefix(input, start)) return emitPlain();
      final trimmed = _trimUrlTrailingPunctuation(raw);
      if (trimmed.isEmpty) return emitPlain();
      final link = parseMatrixToRoomLink(trimmed);
      if (link == null) return emitPlain();
      parser.addNode(_roomLinkElement(link, trimmed));
      if (trimmed.length < raw.length) {
        parser.addNode(md.Text(raw.substring(trimmed.length)));
      }
      return true;
    }
    // 3. プレーンテキストの `#alias:server`。
    if (raw.startsWith('#') && _isValidRoomAlias(raw)) {
      if (!_matchesIdBoundary(input, start, end)) return emitPlain();
      parser.addNode(_roomLinkElement(MatrixRoomLink(target: raw), raw));
      return true;
    }
    return emitPlain();
  }
}

/// ルームリンクの種別。
enum RoomLinkKind { text, voice, space }

/// ルームリンクの表示名・種別・参加状態の解決結果。
class RoomLinkDisplay {
  const RoomLinkDisplay({
    required this.target,
    required this.resolvedId,
    required this.name,
    required this.kind,
    this.membership,
  });

  final String target;
  final String resolvedId;
  final String name;
  final RoomLinkKind kind;
  final Membership? membership;

  bool get isSpace => kind == RoomLinkKind.space;
  bool get isVoice => kind == RoomLinkKind.voice;
  bool get joined => membership == Membership.join;
}

SpaceRoomInfo? _findHierarchyInfo(
  Map<String, SpaceRoomInfo> hierarchy,
  MatrixRoomLink link,
) =>
    hierarchy[link.target] ??
    (link.isAlias
        ? hierarchy.values.firstWhereOrNull(
            (i) => i.canonicalAlias == link.target,
          )
        : null);

RoomLinkKind _kindOf({required bool isSpace, required bool isVoice}) => isSpace
    ? RoomLinkKind.space
    : isVoice
    ? RoomLinkKind.voice
    : RoomLinkKind.text;

/// ルームリンクの表示名・種別・参加状態を解決する純粋関数。
///
/// 優先順位はローカル `Room` → 現在スペースの階層 API → `rawLabel` / `target`。
RoomLinkDisplay resolveRoomLinkDisplay({
  required MatrixRoomLink link,
  required Client client,
  Map<String, SpaceRoomInfo> hierarchy = const {},
  String? rawLabel,
}) {
  final room = link.isRoomId
      ? client.getRoomById(RoomId(link.target))
      : link.isAlias
      ? client.getRoomByAlias(RoomAlias(link.target))
      : null;
  final info = _findHierarchyInfo(hierarchy, link);
  final resolvedId = room?.id ?? info?.id ?? link.target;
  final String name;
  final RoomLinkKind kind;
  final Membership? membership;
  if (room != null) {
    final localizedName = room.getLocalizedDisplayname();
    name = localizedName.trim().isEmpty ? link.target : localizedName;
    kind = _kindOf(isSpace: room.isSpace, isVoice: isVoiceRoom(room));
    membership = room.membership;
  } else if (info != null) {
    name = info.name.trim().isEmpty ? link.target : info.name;
    kind = _kindOf(isSpace: info.isSpace, isVoice: info.isVoice);
    membership = info.joined ? Membership.join : null;
  } else {
    final label = rawLabel?.trim() ?? '';
    final useLabel =
        label.isNotEmpty && !label.startsWith('!') && !_urlLike.hasMatch(label);
    name = useLabel ? label : link.target;
    kind = RoomLinkKind.text;
    membership = null;
  }
  return RoomLinkDisplay(
    target: link.target,
    resolvedId: resolvedId,
    name: name,
    kind: kind,
    membership: membership,
  );
}

/// `kRoomLinkTag` 要素をインラインピルの WidgetSpan へ変換するビルダー。
class RoomLinkPillBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final target = element.attributes['target'];
    if (target == null || target.isEmpty) return null;
    final viaRaw = element.attributes['via'] ?? '';
    final via = viaRaw.isEmpty ? const <String>[] : viaRaw.split(',');
    final label = element.attributes['label'] ?? element.textContent;
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: RoomLinkPill(target: target, via: via, label: label),
          ),
        ],
      ),
    );
  }
}

/// 本文中にインライン表示するルームリンクのピル。
class RoomLinkPill extends ConsumerWidget {
  const RoomLinkPill({
    super.key,
    required this.target,
    this.via = const [],
    this.label = '',
  });

  final String target;
  final List<String> via;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final currentSpaceId = ref.watch(navProvider.select((s) => s.spaceId));
    final hierarchy = currentSpaceId == null || currentSpaceId.isEmpty
        ? const <String, SpaceRoomInfo>{}
        : ref.watch(spaceHierarchyProvider(currentSpaceId)).value ??
              const <String, SpaceRoomInfo>{};
    final link = MatrixRoomLink(target: target, via: via);
    final display = resolveRoomLinkDisplay(
      link: link,
      client: client,
      hierarchy: hierarchy,
      rawLabel: label,
    );
    final textLabel = display.kind == RoomLinkKind.text
        ? (display.name.startsWith('#') || display.name.startsWith('!')
              ? display.name
              : '#${display.name}')
        : display.name;
    final icon = switch (display.kind) {
      RoomLinkKind.voice => Icons.volume_up_outlined,
      RoomLinkKind.space => Icons.workspaces_outline,
      RoomLinkKind.text => null,
    };
    void handleTap() {
      unawaited(openRoomLink(context, link, displayName: display.name));
    }

    final pill = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: colors.cardRaised,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.info.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: colors.info),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                textLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.info,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      label: textLabel,
      onTap: handleTap,
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: handleTap,
            child: pill,
          ),
        ),
      ),
    );
  }
}
