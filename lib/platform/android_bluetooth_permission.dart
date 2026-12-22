// Android 12+（API 31+）の BLUETOOTH_CONNECT 実行時権限を要求する。
//
// AndroidManifest.xml で宣言していても、API 31+ では実行時にユーザーの許可が
// 必要。許可がないと Bluetooth ヘッドセットが音声デバイスとして列挙されず、
// SCO も開始できない。MainActivity.kt の MethodChannel で権限を確認・要求する。

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../core/logging.dart';

final _log = log('bluetooth-permission');

/// BLUETOOTH_CONNECT 権限を扱う MethodChannel。
///
/// テストでは [channel] と [isAndroid] を差し替える。
class AndroidBluetoothPermission {
  AndroidBluetoothPermission({
    this.channel = const MethodChannel('com.tomadoi.app.sardry/permissions'),
    bool Function()? isAndroid,
  }) : _isAndroid = isAndroid ?? _defaultIsAndroid;

  final MethodChannel channel;
  final bool Function() _isAndroid;

  Future<bool>? _inFlight;

  static bool _defaultIsAndroid() => !kIsWeb && Platform.isAndroid;

  /// Android 12+ で BLUETOOTH_CONNECT を要求する。
  ///
  /// Android 以外・Android 11 以下・既に許可済みの場合はダイアログを出さずに
  /// true を返す。拒否・失敗時は false を返し、例外は投げない。
  /// 同時に呼ばれた場合はネイティブ側の 1 回の要求結果を共有する。
  Future<bool> request() {
    if (!_isAndroid()) return Future<bool>.value(true);
    return _inFlight ??= _requestNative().whenComplete(() {
      _inFlight = null;
    });
  }

  Future<bool> _requestNative() async {
    try {
      return await channel.invokeMethod<bool>('requestBluetoothConnect') ??
          false;
    } on Object catch (e, s) {
      _log.warning('BLUETOOTH_CONNECT 権限の要求に失敗しました', e, s);
      return false;
    }
  }
}

/// アプリ全体で共有する [AndroidBluetoothPermission]。
final androidBluetoothPermission = AndroidBluetoothPermission();
