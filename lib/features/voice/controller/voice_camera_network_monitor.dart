// カメラ配信に使う回線種別の取得・監視。

import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../core/logging.dart';
import '../camera_quality.dart';

/// カメラ配信に使う回線種別の取得・監視（テスト差し替え用）。
abstract interface class CameraNetworkMonitor {
  /// 現在の回線種別を取得する。
  Future<CameraNetworkType> currentNetwork();

  /// 回線種別の変化を通知するストリーム。
  Stream<CameraNetworkType> get onNetworkChanged;
}

/// 既定の回線監視（モバイル環境では `connectivity_plus` を使い、それ以外は常に Wi-Fi）。
class DefaultCameraNetworkMonitor implements CameraNetworkMonitor {
  Connectivity? _connectivity;

  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Connectivity get _client => _connectivity ??= Connectivity();

  @override
  Future<CameraNetworkType> currentNetwork() async {
    if (!_isMobile) return CameraNetworkType.wifi;
    try {
      return classifyCameraNetwork(await _client.checkConnectivity());
    } on Object catch (e) {
      log('voice').fine('回線種別の取得に失敗したため Wi-Fi 扱いとします', e);
      return CameraNetworkType.wifi;
    }
  }

  @override
  Stream<CameraNetworkType> get onNetworkChanged {
    if (!_isMobile) return const Stream.empty();
    // 一時的な切断（none 等）では現在の回線種別を維持するため、判別できた変化だけ流す。
    return _client.onConnectivityChanged
        .map(tryClassifyCameraNetwork)
        .where((network) => network != null)
        .cast<CameraNetworkType>();
  }
}
