// ネットワーク接続種別の監視（モバイル回線判定）。

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/logging.dart';

/// 接続種別の一覧から、モバイル回線のみで接続中かを判定する。
///
/// Wi-Fi や有線 LAN が同時にアクティブな場合はそちらが優先されるため `false` を返す。
/// モバイル回線上の VPN（`[mobile, vpn]`）は `true` になる。
bool isMobileConnectivity(List<ConnectivityResult> results) =>
    results.contains(ConnectivityResult.mobile) &&
    !results.contains(ConnectivityResult.wifi) &&
    !results.contains(ConnectivityResult.ethernet);

/// 現在のネットワーク接続種別を監視する。
///
/// プラグイン未対応環境（テスト等）では空リスト（非モバイル扱い）へフォールバックする。
/// `PlatformException` で初期取得に失敗した場合は `null`（未確定）を返し、
/// 後続の接続変化イベントがあれば自動復帰する。
final networkConnectivityProvider = StreamProvider<List<ConnectivityResult>?>((
  ref,
) async* {
  final connectivity = Connectivity();
  try {
    try {
      yield await connectivity.checkConnectivity();
    } on PlatformException catch (e, s) {
      log('network').fine('接続状態の取得に失敗しました', e, s);
      yield null;
    }
    yield* connectivity.onConnectivityChanged.handleError((
      Object e,
      StackTrace s,
    ) {
      log('network').fine('接続状態の監視に失敗しました', e, s);
    });
  } on MissingPluginException {
    yield const <ConnectivityResult>[];
  } on PlatformException catch (e, s) {
    log('network').fine('接続状態の監視開始に失敗しました', e, s);
    yield null;
  }
}, retry: (_, _) => null);

/// 現在モバイル回線で接続中かどうか（判定完了前は `AsyncLoading`、判定失敗時は `null`）。
final isMobileNetworkProvider = Provider<AsyncValue<bool?>>(
  (ref) => ref
      .watch(networkConnectivityProvider)
      .whenData(
        (results) => results == null ? null : isMobileConnectivity(results),
      ),
);
