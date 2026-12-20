// デスクトップ（Linux / Windows）: トレイアイコンとウィンドウ。
//
// - ウィンドウを閉じると（設定が有効なら）トレイに格納し、通話は続ける
// - トレイメニュー: 表示 / ミュート / 切断 / 終了
// - 終了時は通話から抜けてからプロセスを終える

import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale, Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../core/app_config.dart';
import '../core/logging.dart';
import '../l10n/generated/app_localizations.dart';

final _log = log('desktop');

/// ネイティブ側（Linux / Windows）に終了開始を伝えるチャネル。
const _lifecycleChannel = MethodChannel('com.tomadoi.app.sardry/lifecycle');

bool get isDesktop => !kIsWeb && (Platform.isLinux || Platform.isWindows);

/// トレイの表示に使う通話の状態。
class TrayCallState {
  const TrayCallState({this.inCall = false, this.muted = false, this.roomName});
  final bool inCall;
  final bool muted;
  final String? roomName;

  @override
  bool operator ==(Object other) =>
      other is TrayCallState &&
      other.inCall == inCall &&
      other.muted == muted &&
      other.roomName == roomName;

  @override
  int get hashCode => Object.hash(inCall, muted, roomName);
}

class DesktopShell {
  DesktopShell({
    required this.closeToTray,
    required this.onToggleMute,
    required this.onDisconnect,
    required this.beforeQuit,
    this.quitTimeout = defaultQuitTimeout,
    AppLocalizations Function()? l10n,
    @visibleForTesting void Function(int code)? exitFn,
  }) : _l10n = l10n ?? (() => lookupAppLocalizations(const Locale('ja'))),
       _exit = exitFn ?? exit;

  /// 通話退出・PTT/通知停止・DB クローズの個別タイムアウト合計（10 秒）より長い全体の待機上限。
  static const defaultQuitTimeout = Duration(seconds: 11);

  final bool Function() closeToTray;
  final VoidCallback onToggleMute;
  final VoidCallback onDisconnect;
  final Future<void> Function() beforeQuit;
  final Duration quitTimeout;
  final void Function(int code) _exit;
  final AppLocalizations Function() _l10n;

  Window? _window;
  ListenerId? _windowListener;
  TrayIcon? _tray;
  Menu? _menu;
  bool _quitting = false;
  bool _focused = true;
  TrayCallState _call = const TrayCallState();

  /// ウィンドウにフォーカスがあるか（通知の抑制に使う）。
  bool get isFocused => _focused;

  Future<void> start() async {
    final w = _window = WindowManager.instance.getCurrent();
    if (w != null) {
      w.minimumSize = const Size(400, 560).toNative();
      _windowListener = w.addListener((event) {
        switch (event) {
          case WindowCloseRequestedEvent():
            if (_quitting) return;
            event.request.cancel();
            if (_tray != null && closeToTray()) {
              w.hide();
            } else {
              unawaited(quit());
            }
          case WindowFocusedEvent():
            _focused = true;
          case WindowBlurredEvent():
            _focused = false;
          default:
            break;
        }
      });
    }

    try {
      final tray = TrayIcon.create();
      if (tray == null) throw StateError('TrayIcon.create() が null を返しました');
      tray
        ..icon = ImageAsset.fromAsset(_iconPath(muted: false))
        ..setTooltip(_tooltipFor(_call))
        ..setContextMenuTrigger(ContextMenuTrigger.rightClicked)
        ..addListener((event) {
          if (event is TrayIconClickedEvent) unawaited(showWindow());
        });
      _tray = tray;
      _rebuildMenu();
      tray.setVisible(true);
    } on Object catch (e, s) {
      // StatusNotifierItem を表示できないデスクトップ（GNOME で拡張なし等）では閉じる＝終了
      _log.warning('トレイアイコンを作れませんでした', e, s);
      _tray = null;
    }
  }

  String _iconPath({required bool muted}) =>
      muted ? 'assets/icons/tray_muted.png' : 'assets/icons/tray.png';

  String _tooltipFor(TrayCallState state) => state.inCall
      ? _l10n().trayTooltipInCall(AppConfig.appName, state.roomName ?? '')
      : AppConfig.appName;

  Future<void> updateCall(TrayCallState state) async {
    if (state == _call) return;
    final iconChanged =
        state.muted != _call.muted || state.inCall != _call.inCall;
    _call = state;
    final tray = _tray;
    if (tray == null) return;
    try {
      if (iconChanged) {
        tray.icon = ImageAsset.fromAsset(
          _iconPath(muted: state.inCall && state.muted),
        );
      }
      tray.setTooltip(_tooltipFor(state));
      _rebuildMenu();
    } on Object catch (e) {
      _log.fine('トレイの更新に失敗: $e');
    }
  }

  /// ロケール変更時にトレイのツールチップとメニューを今の言語で作り直す。
  void refreshLocalizations() {
    final tray = _tray;
    if (tray == null) return;
    try {
      tray.setTooltip(_tooltipFor(_call));
      _rebuildMenu();
    } on Object catch (e) {
      _log.fine('トレイの更新に失敗: $e');
    }
  }

  void _rebuildMenu() {
    final tray = _tray;
    final menu = Menu.create();
    if (tray == null || menu == null) return;
    final l10n = _l10n();
    void item(
      String label,
      VoidCallback onClick, {
      MenuItemType type = MenuItemType.normal,
      bool enabled = true,
      bool? checked,
    }) {
      final i = MenuItem.createWithLabelAndType(label, type);
      if (i == null) return;
      i.isEnabled = enabled;
      if (checked != null) {
        i.state = checked ? MenuItemState.checked : MenuItemState.unchecked;
      }
      i.addListener((event) {
        if (event is MenuItemClickedEvent) onClick();
      });
      menu.addItem(i);
    }

    item(l10n.trayShowApp(AppConfig.appName), () => unawaited(showWindow()));
    menu.addSeparator();
    if (_call.inCall) {
      item(l10n.trayInCall(_call.roomName ?? ''), () {}, enabled: false);
      item(
        l10n.trayMuteMic,
        onToggleMute,
        type: MenuItemType.checkbox,
        checked: _call.muted,
      );
      item(l10n.trayDisconnect, onDisconnect);
      menu.addSeparator();
    }
    item(l10n.trayQuit, () => unawaited(quit()));

    final old = _menu;
    tray.setContextMenu(menu);
    _menu = menu;
    old?.dispose();
  }

  Future<void> showWindow() async {
    // 終了中は隠したウィンドウを再表示しない（トレイクリック等）。
    if (_quitting) return;
    _window
      ?..show()
      ..focus();
  }

  Future<void> quit() async {
    if (_quitting) return;
    _quitting = true;
    try {
      // ネイティブ側の quitting フラグが立ってからウィンドウを隠す。終了待ちの
      // 間に2個目が起動しても、ネイティブ側は activate を無視する。
      await _notifyNativeQuitting();
      try {
        _window?.hide();
      } on Object catch (e) {
        _log.fine('終了時のウィンドウ非表示に失敗: $e');
      }
      try {
        await beforeQuit().timeout(quitTimeout);
      } on Object catch (e) {
        _log.warning('終了前の処理に失敗: $e');
      }
    } finally {
      _cleanupNativeResources();
      _exit(0);
    }
  }

  /// ネイティブ側に「終了中」を伝える。テスト環境などプラグインが無い場合は
  /// 失敗するが、終了処理そのものは続ける。
  Future<void> _notifyNativeQuitting() async {
    try {
      await _lifecycleChannel
          .invokeMethod<void>('setQuitting')
          .timeout(const Duration(milliseconds: 500));
    } on Object catch (e) {
      _log.fine('終了中の通知に失敗: $e');
    }
  }

  void _cleanupNativeResources() {
    final id = _windowListener;
    _windowListener = null;
    if (id != null) {
      try {
        _window?.removeListener(id);
      } on Object catch (e) {
        _log.fine('ウィンドウリスナー解除に失敗: $e');
      }
    }
    final menu = _menu;
    _menu = null;
    if (menu != null) {
      try {
        menu.dispose();
      } on Object catch (e) {
        _log.fine('トレイメニュー破棄に失敗: $e');
      }
    }
    final tray = _tray;
    _tray = null;
    if (tray != null) {
      try {
        tray
          ..setVisible(false)
          ..dispose();
      } on Object catch (e) {
        _log.fine('トレイアイコン破棄に失敗: $e');
      }
    }
  }

  Future<void> dispose() async {
    _cleanupNativeResources();
  }
}
