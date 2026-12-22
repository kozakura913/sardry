// MatrixRTC のメンバーシップで共有する JSON 比較・ID 計算のヘルパ。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2023-2026 The Matrix.org Foundation C.I.C.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// JSON 値の深い比較。
bool deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !deepEquals(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// MSC4195 の `/get_token` が割り当てるハッシュ化参加者 ID を計算する。
///
/// `unpaddedBase64(sha256(utf8(jsonEncode([userId, memberId]))))`
String computeHashedBackendIdentity(String userId, String memberId) {
  final digest = sha256.convert(utf8.encode(jsonEncode([userId, memberId])));
  return base64.encode(digest.bytes).replaceAll('=', '');
}

String trimTrailingSlash(String url) {
  var s = url.trim();
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}
