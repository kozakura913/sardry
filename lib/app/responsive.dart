// 画面幅によるレイアウトの切り替え。

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 幅 1000px 未満はモバイル（ドロワー）レイアウト。
bool isCompactLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width < MvSize.desktopBreakpoint;

/// デスクトップ（Linux / Windows）で動作しているか。
///
/// ウィジェット内で `Platform` を直接見るとテストできないため、
/// このプロバイダー経由で判定する（テストでは override する）。
final isDesktopPlatformProvider = Provider<bool>(
  (_) => !kIsWeb && (Platform.isLinux || Platform.isWindows),
);

/// モバイル（Android / iOS）で動作しているか。
///
/// ウィジェット内で `Platform` を直接見るとテストできないため、
/// このプロバイダー経由で判定する（テストでは override する）。
final isMobilePlatformProvider = Provider<bool>(
  (_) => !kIsWeb && (Platform.isAndroid || Platform.isIOS),
);
