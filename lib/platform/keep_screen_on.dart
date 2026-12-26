// 配信を視聴している間だけ画面を常時点灯にする。
//
// wakelock_plus で画面の自動オフを抑止する。

import 'dart:async';

import 'package:wakelock_plus/wakelock_plus.dart';

import '../app/navigation.dart';
import '../core/logging.dart';
import '../features/voice/voice_models.dart';

final _log = log('keep-screen-on');

/// 画面を常時点灯すべき状態か。
///
/// 通話に接続中で、その通話ルームのボイス画面を表示しており、
/// 実際に受信中の配信のうち視聴中のものが 1 本以上あるときだけ true。
bool shouldKeepScreenOn({required VoiceCallState call, required NavState nav}) {
  final roomId = call.roomId;
  return call.isActive &&
      roomId != null &&
      nav.mainView == MainView.voice &&
      nav.roomId == roomId &&
      call.videoStreams.any(
        (stream) => call.watchedStreamIds.contains(stream.streamId),
      );
}

/// 画面常時点灯を管理する。
///
/// 連続した状態変化は最新の希望状態へ集約して直列適用し、
/// 同じ状態の重複呼び出しや起動直後の不要な解除呼び出しを避ける。
/// テストでは [toggle] を差し替える。
class KeepScreenOn {
  KeepScreenOn({Future<void> Function(bool enabled)? toggle})
    : _toggle = toggle ?? _defaultToggle;

  final Future<void> Function(bool enabled) _toggle;

  /// ネイティブへ適用済みとみなしている状態（初期状態はオフ）。
  bool _applied = false;

  /// 現在の希望状態。
  bool _desired = false;

  /// 破棄済みか。
  bool _disposed = false;

  /// 進行中の適用ループ。
  Future<void>? _running;

  static Future<void> _defaultToggle(bool enabled) =>
      WakelockPlus.toggle(enable: enabled);

  /// 画面常時点灯の希望状態を更新する。
  Future<void> setEnabled(bool enabled) {
    if (_disposed) return _running ?? Future<void>.value();
    _desired = enabled;
    return _pump();
  }

  /// 常時点灯を解除して破棄する。以降の [setEnabled] は無視する。
  Future<void> dispose() {
    _disposed = true;
    _desired = false;
    return _pump();
  }

  Future<void> _pump() {
    if (_running != null) return _running!;
    if (_applied == _desired) return Future<void>.value();
    final future = _run();
    _running = future;
    return future;
  }

  Future<void> _run() async {
    try {
      while (_applied != _desired) {
        final target = _desired;
        try {
          await _toggle(target);
          _applied = target;
        } on Object catch (e, s) {
          _log.warning('画面常時点灯の設定に失敗しました (enabled=$target)', e, s);
          break;
        }
      }
    } finally {
      _running = null;
    }
  }
}
