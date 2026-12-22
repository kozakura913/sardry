// MatrixRTC の通話メンバーシップ（Element Call 互換）の解析・生成。
//
// Portions of this file are derived from matrix-js-sdk
// (https://github.com/matrix-org/matrix-js-sdk), licensed under the
// Apache License, Version 2.0 (see LICENSES/Apache-2.0.txt).
// Copyright 2023-2026 The Matrix.org Foundation C.I.C.
// Copyright 2025 New Vector Ltd.
// Modified for Sardry: ported from TypeScript to Dart and adapted.
// See NOTICE for full third-party attribution.
//
// 移植元（Apache-2.0）:
// - matrix-js-sdk src/matrixrtc/CallMembership.ts
// - matrix-js-sdk src/matrixrtc/membershipData/{session,rtc,common}.ts
// - matrix-js-sdk src/matrixrtc/LivekitTransport.ts
// - matrix-js-sdk src/matrixrtc/MembershipManager.ts（makeMyMembership / makeMembershipStateKey）
// - 旧形式（`memberships: [...]` 配列）は matrix-js-sdk v34.0.0 の
//   CallMembership.ts（CallMembershipDataLegacy）を参照。
//
// matrix SDK（famedly）の `CallMembership` と名前が衝突するので、
// このファイルの型には `Rtc` の接頭辞を付ける。
//
// このファイルは Flutter にも matrix SDK にも依存しない純粋な Dart。

export 'call_membership_codec.dart';
export 'call_membership_models.dart';
export 'call_membership_parser.dart';
export 'call_membership_subscriber.dart';
