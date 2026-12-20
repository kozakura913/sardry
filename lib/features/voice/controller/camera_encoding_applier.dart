// カメラ配信の回線監視とエンコーディング反映の協調。

import 'dart:async';

import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/logging.dart';
import '../broadcast_settings.dart';
import 'voice_camera_network_monitor.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// カメラ配信の回線種別を監視し、回線や設定の変化に応じて送信ビットレートを反映する。
///
/// フレームレートは 30fps 固定のため配信中には変更しない。
///
/// 状態は `VoiceCameraController` からコールバックで毎回参照し、キャッシュしない。
class CameraEncodingApplier {
  CameraEncodingApplier({
    CameraNetworkMonitor? networkMonitor,
    required BroadcastSettings Function() broadcastSettings,
    required lk.LocalVideoTrack? Function() track,
    required int Function() generation,
  }) : _networkMonitor = networkMonitor ?? DefaultCameraNetworkMonitor(),
       _broadcastSettings = broadcastSettings,
       _track = track,
       _generation = generation;

  final CameraNetworkMonitor _networkMonitor;
  final BroadcastSettings Function() _broadcastSettings;
  final lk.LocalVideoTrack? Function() _track;
  final int Function() _generation;

  /// カメラ配信に適用中の回線種別。
  CameraNetworkType _networkType = CameraNetworkType.wifi;

  /// 配信中のみ有効にする回線監視の購読。
  StreamSubscription<CameraNetworkType>? _networkSub;

  /// `applyEncoding` の並列実行を直列化するためのフラグ。
  bool _applyingEncoding = false;
  bool _pendingEncodingApply = false;

  /// `onNetworkChanged` の処理世代。開始直後の再確認が新しいイベントを
  /// 古い結果で上書きしないために使う。
  int _networkEventSeq = 0;

  /// `sender` / `encodings` 未確立時に再適用するためのリトライタイマー。
  Timer? _encodingRetryTimer;
  int _encodingRetryCount = 0;

  static const int _maxEncodingRetryCount = 8;
  static const Duration _encodingRetryDelay = Duration(milliseconds: 250);

  /// カメラ配信に適用中の回線種別。
  CameraNetworkType get networkType => _networkType;

  /// 配信開始時に初期回線を設定し、監視と開始直後の回線再確認を始める。
  void start(CameraNetworkType network, int gen, lk.LocalVideoTrack track) {
    _networkType = network;
    _startNetworkMonitor(gen, track);
    // 開始待ち（権限ダイアログ〜publish）の間に回線が切り替わっていた場合に追従する。
    unawaited(_reconcileNetworkAfterStart(gen, track));
  }

  /// 監視購読とリトライタイマーを止める（停止・退出時）。
  void cancel() {
    _cancelNetworkMonitor();
    _cancelEncodingRetry();
  }

  /// 配信中のカメラへ現在の回線種別に応じたビットレートを即時反映する（フレームレートは 30fps 固定）。
  ///
  /// 設定変更と回線切替が重なっても `sender.setParameters` とロールバックが
  /// 競合しないよう、実行を直列化して常に最新の設定・回線種別を適用する。
  /// simulcast を使わない設定なのでエンコーディングは 1 つ。ネゴシエーション前などで
  /// `sender` や `encodings` が未確立の場合は短時間リトライして確立後に反映する。
  Future<void> applyEncoding(BroadcastSettings settings) async {
    _pendingEncodingApply = true;
    if (_applyingEncoding) return;
    _applyingEncoding = true;
    try {
      while (_pendingEncodingApply) {
        _pendingEncodingApply = false;
        final track = _track();
        if (track == null) {
          _cancelEncodingRetry();
          return;
        }
        final ready = await _applyEncodingOnce(_broadcastSettings(), track);
        if (ready) {
          _cancelEncodingRetry();
        } else if (identical(_track(), track)) {
          _scheduleEncodingRetry(_generation(), track);
        }
      }
    } finally {
      _applyingEncoding = false;
    }
  }

  /// `sender` / `encodings` が利用可能なら適用して true、未確立なら false を返す。
  Future<bool> _applyEncodingOnce(
    BroadcastSettings settings,
    lk.LocalVideoTrack track,
  ) async {
    final sender = track.sender;
    if (sender == null) {
      log('voice').fine('カメラの sender が未確立のため、エンコーディング反映を保留します');
      return false;
    }
    try {
      final params = sender.parameters;
      final encodings = params.encodings;
      if (encodings == null || encodings.isEmpty) {
        log('voice').fine('カメラのエンコーディングが未確立のため、設定の即時反映を保留します');
        return false;
      }
      final quality = settings.cameraQualityFor(_networkType);
      final maxBitrate = clampCameraBitrateKbps(quality.bitrateKbps) * 1000;
      final previous = [for (final e in encodings) e.maxBitrate];
      void rollback() {
        for (var i = 0; i < encodings.length; i++) {
          encodings[i].maxBitrate = previous[i];
        }
      }

      var changed = false;
      for (final encoding in encodings) {
        if (encoding.maxBitrate != maxBitrate) {
          encoding.maxBitrate = maxBitrate;
          changed = true;
        }
      }
      if (!changed) return true;
      try {
        final result = await sender.setParameters(params);
        if (!result) {
          rollback();
          log('voice').warning('カメラのビットレートの反映が拒否されました');
        }
      } on Object catch (e) {
        rollback();
        log('voice').warning('カメラのビットレートの反映に失敗しました', e);
      }
    } on Object catch (e) {
      log('voice').warning('カメラのビットレートの反映に失敗しました', e);
    }
    return true;
  }

  void _scheduleEncodingRetry(int gen, lk.LocalVideoTrack track) {
    if (_encodingRetryTimer != null) return;
    if (_encodingRetryCount >= _maxEncodingRetryCount) {
      log('voice').fine('カメラのエンコーディング未確立リトライ上限に達したため次回開始時に反映します');
      return;
    }
    _encodingRetryCount++;
    _encodingRetryTimer = Timer(_encodingRetryDelay, () {
      _encodingRetryTimer = null;
      if (gen != _generation() || !identical(_track(), track)) return;
      unawaited(applyEncoding(_broadcastSettings()));
    });
  }

  void _cancelEncodingRetry() {
    _encodingRetryTimer?.cancel();
    _encodingRetryTimer = null;
    _encodingRetryCount = 0;
  }

  Future<void> _reconcileNetworkAfterStart(
    int gen,
    lk.LocalVideoTrack track,
  ) async {
    final seq = _networkEventSeq;
    CameraNetworkType current;
    try {
      current = await _networkMonitor.currentNetwork();
    } on Object catch (e) {
      log('voice').fine('カメラ開始後の回線種別再確認に失敗しました', e);
      return;
    }
    if (gen != _generation() || !identical(_track(), track)) return;
    // 待機中に新しい回線イベントが処理済みなら古い再確認結果を破棄する。
    if (seq != _networkEventSeq) return;
    if (current == _networkType) return;
    _networkType = current;
    await applyEncoding(_broadcastSettings());
  }

  void _startNetworkMonitor(int gen, lk.LocalVideoTrack track) {
    _cancelNetworkMonitor();
    _networkSub = _networkMonitor.onNetworkChanged.listen(
      (next) {
        if (gen != _generation() || !identical(_track(), track)) return;
        _networkEventSeq++;
        if (next == _networkType) return;
        _networkType = next;
        unawaited(applyEncoding(_broadcastSettings()));
      },
      onError: (Object e, StackTrace s) {
        log('voice').fine('カメラの回線監視でエラーが発生しました', e, s);
      },
    );
  }

  void _cancelNetworkMonitor() {
    unawaited(_networkSub?.cancel());
    _networkSub = null;
  }
}
