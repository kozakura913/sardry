// パレットから生成する文字スタイル（旧テキスト定義）。

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart' show MvFonts;
import 'app_palette.dart';

part 'app_typography.freezed.dart';

/// パレットから生成する文字スタイル（旧テキスト定義）。
@freezed
class AppTypography with _$AppTypography {
  const AppTypography({
    required this.header,
    required this.category,
    required this.room,
    required this.user,
    required this.message,
    required this.time,
    required this.dim,
    required this.section,
    required this.handle,
    required this.code,
  });

  factory AppTypography.fromPalette(AppPalette p) => AppTypography(
    header: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: p.textStrong,
    ),
    category: TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      color: p.textDim,
      letterSpacing: 0.5,
    ),
    room: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: p.textMuted,
    ),
    user: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: p.textStrong,
    ),
    message: TextStyle(fontSize: 14, color: p.text, height: 1.5),
    time: TextStyle(fontSize: 10.5, color: p.textDim),
    dim: TextStyle(fontSize: 11, color: p.textMuted),
    section: TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w700,
      color: p.textStrong,
    ),
    handle: MvFonts.monoStyle.copyWith(fontSize: 10.5, color: p.textDim),
    code: MvFonts.monoStyle.copyWith(fontSize: 11, color: p.accentCode),
  );

  final TextStyle header;
  final TextStyle category;
  final TextStyle room;
  final TextStyle user;
  final TextStyle message;
  final TextStyle time;
  final TextStyle dim;
  final TextStyle section;
  final TextStyle handle;
  final TextStyle code;

  static AppTypography lerp(AppTypography a, AppTypography b, double t) =>
      AppTypography(
        header: TextStyle.lerp(a.header, b.header, t) ?? b.header,
        category: TextStyle.lerp(a.category, b.category, t) ?? b.category,
        room: TextStyle.lerp(a.room, b.room, t) ?? b.room,
        user: TextStyle.lerp(a.user, b.user, t) ?? b.user,
        message: TextStyle.lerp(a.message, b.message, t) ?? b.message,
        time: TextStyle.lerp(a.time, b.time, t) ?? b.time,
        dim: TextStyle.lerp(a.dim, b.dim, t) ?? b.dim,
        section: TextStyle.lerp(a.section, b.section, t) ?? b.section,
        handle: TextStyle.lerp(a.handle, b.handle, t) ?? b.handle,
        code: TextStyle.lerp(a.code, b.code, t) ?? b.code,
      );
}
