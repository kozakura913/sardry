// Android / iOS 以外のデスクトップ向け connectivity_plus 固定実装。
//
// デスクトップでは Wi-Fi / モバイルの区別が不要で、OS のネットワーク管理
// （Linux の NetworkManager など）に依存しない方が安全なため、
// 常にオンライン扱い（[ConnectivityResult.other]）を返す固定実装へ差し替える。

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:meta/meta.dart';

const _onlineConnectivity = <ConnectivityResult>[ConnectivityResult.other];

/// OS のネットワーク管理にアクセスせず、常にオンライン扱いを返す [ConnectivityPlatform]。
class DesktopConnectivityPlatform extends ConnectivityPlatform {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      _onlineConnectivity;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();
}

/// Android / iOS 以外では [ConnectivityPlatform.instance] を固定実装へ差し替える。
///
/// Android / iOS では OS のネットワーク種別（Wi-Fi / モバイル等）が必要なため
/// 既存の実装を上書きしない。
void installDesktopConnectivityPlatform({@visibleForTesting bool? isMobile}) {
  final mobile = isMobile ?? (Platform.isAndroid || Platform.isIOS);
  if (mobile) return;
  ConnectivityPlatform.instance = DesktopConnectivityPlatform();
}
