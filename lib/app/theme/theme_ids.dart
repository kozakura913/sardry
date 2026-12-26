// テーマ ID の自動採番・一意化。

import 'dart:math';

import 'app_palette.dart';

/// テーマ ID の最大長。
const appThemeIdMaxLength = 64;

String _slugify(String name) {
  final lower = name.toLowerCase();
  final buffer = StringBuffer();
  var lastDash = false;
  for (final rune in lower.runes) {
    final isDigit = rune >= 0x30 && rune <= 0x39;
    final isLower = rune >= 0x61 && rune <= 0x7a;
    if (isDigit || isLower) {
      buffer.writeCharCode(rune);
      lastDash = false;
    } else if (!lastDash && buffer.isNotEmpty) {
      buffer.write('-');
      lastDash = true;
    }
  }
  var slug = buffer.toString();
  while (slug.endsWith('-')) {
    slug = slug.substring(0, slug.length - 1);
  }
  if (slug.length > 24) {
    slug = slug.substring(0, 24);
    while (slug.endsWith('-')) {
      slug = slug.substring(0, slug.length - 1);
    }
  }
  return slug;
}

/// 新規カスタムテーマ用の ID を採番する。
///
/// `custom-<slug>-<6桁hex>`（slug が空なら `custom-<6桁hex>`）を基本とし、
/// 既存 ID と衝突する場合は別の乱数で再試行する。
String generateCustomThemeId({
  required String name,
  Iterable<String> existingIds = const [],
  Random? random,
}) {
  final rng = random ?? Random();
  final existing = existingIds.toSet();
  final slug = _slugify(name);
  for (var attempt = 0; attempt < 100; attempt++) {
    final suffix = rng.nextInt(0x1000000).toRadixString(16).padLeft(6, '0');
    final base = slug.isEmpty ? 'custom-$suffix' : 'custom-$slug-$suffix';
    final id = base.length > appThemeIdMaxLength
        ? base.substring(0, appThemeIdMaxLength)
        : base;
    if (appThemeIdPattern.hasMatch(id) && !existing.contains(id)) return id;
  }
  final fallback =
      'custom-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
  return ensureUniqueThemeId(fallback, existing);
}

String _sanitizeId(String raw) {
  var s = raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]+'), '-');
  while (s.isNotEmpty && (s[0] == '-' || s[0] == '.' || s[0] == '_')) {
    s = s.substring(1);
  }
  while (s.isNotEmpty && s.endsWith('-')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.length > appThemeIdMaxLength) {
    s = s.substring(0, appThemeIdMaxLength);
  }
  if (s.isEmpty || !appThemeIdPattern.hasMatch(s)) return 'custom-theme';
  return s;
}

/// [baseId] が既存 ID と重複しないよう、必要なら `-2`, `-3` ... を付ける。
String ensureUniqueThemeId(String baseId, Iterable<String> existingIds) {
  final existing = existingIds.toSet();
  final base = _sanitizeId(baseId);
  if (!existing.contains(base)) return base;
  var index = 2;
  while (true) {
    final suffix = '-$index';
    var prefix = base;
    if (prefix.length + suffix.length > appThemeIdMaxLength) {
      prefix = prefix.substring(0, appThemeIdMaxLength - suffix.length);
      while (prefix.endsWith('-') || prefix.endsWith('.')) {
        prefix = prefix.substring(0, prefix.length - 1);
      }
    }
    final candidate = '$prefix$suffix';
    if (appThemeIdPattern.hasMatch(candidate) &&
        !existing.contains(candidate)) {
      return candidate;
    }
    index++;
  }
}

/// 読み込み時に使う ID を解決する。衝突時・組み込み ID は新しいカスタム ID にする。
String resolveImportedThemeId(String id, Iterable<String> existingIds) {
  final existing = existingIds.toSet();
  if (!existing.contains(id) && !id.startsWith('builtin.')) return id;
  final base = id.startsWith('builtin.')
      ? 'custom-${id.substring('builtin.'.length)}'
      : id;
  return ensureUniqueThemeId(base, existing);
}
