// プラットフォーム統合の入口（トレイ・通知・ウィンドウ・フォアグラウンドサービス）。

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../app/l10n.dart';
import '../app/navigation.dart';
import '../core/client_manager.dart';
import '../core/logging.dart';
import '../features/spaces/space_actions.dart';
import '../features/voice/ptt_service.dart';
import '../features/voice/voice_controller.dart';
import '../features/voice/voice_models.dart';
import '../features/voice/voice_providers.dart';
import 'android_call_service.dart';
import 'desktop_connectivity.dart';
import 'desktop_shell.dart';
import 'keep_screen_on.dart';
import 'notification_settings.dart';
import 'notifications.dart';

/// runApp の前に呼ぶ。
Future<void> initPlatformBeforeRun() async {
  if (Platform.isAndroid) AndroidCallService.initBeforeRun();
  installDesktopConnectivityPlatform();
}

/// アプリのライフサイクル変化でカメラ配信を自動停止すべきか。
///
/// Android / iOS で完全にバックグラウンド（[AppLifecycleState.paused]）へ移行したときだけ
/// 止める。`inactive` は通知シェードや権限ダイアログの表示でも発火するため使わない。
/// [cameraActive] は「配信中または開始処理中」を渡す（生成・権限ダイアログ・publish の
/// 途中でバックグラウンドへ移っても公開されないようにするため）。
/// 音声通話（Android は `microphone` 型フォアグラウンドサービス、iOS は音声セッション）は
/// そのまま継続する。
@visibleForTesting
bool shouldStopCameraOnLifecycle(
  AppLifecycleState state, {
  required bool isMobile,
  required bool cameraActive,
}) => isMobile && state == AppLifecycleState.paused && cameraActive;

/// デスクトップ終了時のクリーンアップ（通話退出・PTT 解除・通知停止・DB クローズ）。
///
/// 各処理は個別のタイムアウトと try/catch で保護し、通話退出が遅延・失敗しても
/// DB クローズを確実に実行する。
Future<void> performDesktopShutdown({
  required VoiceController voice,
  required Client client,
  PttService? ptt,
  NotificationService? notifications,
  Duration voiceTimeout = const Duration(seconds: 6),
  Duration pttTimeout = const Duration(seconds: 1),
  Duration notificationsTimeout = const Duration(seconds: 1),
  Duration dbTimeout = const Duration(seconds: 2),
}) async {
  try {
    await voice.dispose().timeout(voiceTimeout);
  } on Object catch (e, s) {
    log('platform').warning('終了時の音声クリーンアップに失敗しました', e, s);
  }
  if (ptt != null) {
    try {
      await ptt.dispose().timeout(pttTimeout);
    } on Object catch (e, s) {
      log('platform').warning('終了時の PTT 解除に失敗しました', e, s);
    }
  }
  if (notifications != null) {
    try {
      await notifications.dispose().timeout(notificationsTimeout);
    } on Object catch (e, s) {
      log('platform').warning('終了時の通知停止に失敗しました', e, s);
    }
  }
  try {
    await client.dispose(closeDatabase: true).timeout(dbTimeout);
  } on Object catch (e, s) {
    log('platform').warning('終了時の DB クローズに失敗しました', e, s);
  }
}

/// アプリ全体を包み、OS との連携を受け持つ。
class PlatformIntegration extends ConsumerStatefulWidget {
  const PlatformIntegration({
    super.key,
    required this.child,
    @visibleForTesting this.desktop,
    @visibleForTesting this.android,
    @visibleForTesting this.notifications,
    @visibleForTesting this.keepScreenOn,
  });
  final Widget child;

  /// テスト用に差し替えるデスクトップ連携（未指定ならプラットフォームに応じて生成）。
  @visibleForTesting
  final DesktopShell? desktop;

  /// テスト用に差し替える Android 通話サービス（未指定なら Android でのみ生成）。
  @visibleForTesting
  final AndroidCallService? android;

  /// テスト用に差し替える通知サービス（未指定なら生成）。
  @visibleForTesting
  final NotificationService? notifications;

  /// テスト用に差し替える画面常時点灯制御（未指定なら生成）。
  @visibleForTesting
  final KeepScreenOn? keepScreenOn;

  @override
  ConsumerState<PlatformIntegration> createState() =>
      _PlatformIntegrationState();
}

class _PlatformIntegrationState extends ConsumerState<PlatformIntegration>
    with WidgetsBindingObserver {
  DesktopShell? _desktop;
  AndroidCallService? _android;
  NotificationService? _notifications;
  KeepScreenOn? _keepScreenOn;
  bool _appResumed = true;

  /// 直近 `_onCallState` に渡した通話中ルーム名。sync tick での不要な再通知を防ぐ。
  String? _lastCallRoomName;

  Client get _client => ref.read(clientProvider);

  VoiceController get _voice => ref.read(voiceControllerProvider);

  NotificationSettings get _settings =>
      ref.read(notificationSettingsProvider).value ??
      const NotificationSettings();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    void toggleMute() {
      if (!mounted) return;
      final voice = _voice;
      final effectiveMuted = voice.state.selfMuted || voice.state.selfDeafened;
      unawaited(voice.setMuted(!effectiveMuted));
    }

    void disconnect() {
      if (!mounted) return;
      unawaited(_voice.leave());
    }

    final injectedDesktop = widget.desktop;
    if (injectedDesktop != null || isDesktop) {
      final desktop = _desktop =
          injectedDesktop ??
          DesktopShell(
            closeToTray: () => _settings.closeToTray,
            onToggleMute: toggleMute,
            onDisconnect: disconnect,
            l10n: () => ref.read(appLocalizationsProvider),
            beforeQuit: () async {
              if (!mounted) return;
              await performDesktopShutdown(
                voice: _voice,
                client: _client,
                ptt: ref.read(pttServiceProvider),
                notifications: _notifications,
              );
            },
          );
      unawaited(desktop.start());
    }
    final injectedAndroid = widget.android;
    if (injectedAndroid != null || Platform.isAndroid) {
      _android =
          injectedAndroid ??
          AndroidCallService(
            onToggleMute: toggleMute,
            onDisconnect: disconnect,
            l10n: () => ref.read(appLocalizationsProvider),
          );
      _android!.start();
    }

    final notifications = _notifications =
        widget.notifications ??
        NotificationService(
          client: _client,
          settings: () => _settings,
          isRoomVisible: (roomId) =>
              _windowFocused && ref.read(navProvider).roomId == roomId,
          onOpenRoom: _openRoomFromNotification,
          l10n: () => ref.read(appLocalizationsProvider),
        );
    unawaited(notifications.start());

    _keepScreenOn = widget.keepScreenOn ?? KeepScreenOn();
    // マウント時点ですでに視聴中の場合は初回同期する（ref.listen は初期値を通知しない）。
    _syncKeepScreenOn(ref.read(voiceCallStateProvider).value);
  }

  bool get _windowFocused => _appResumed && (_desktop?.isFocused ?? true);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    // Android / iOS でバックグラウンドへ移行したらカメラ配信だけを止める（音声通話は継続）。
    // 生成〜publish の途中でも中断できるよう、開始処理中（cameraBusy）も対象にする。
    if (mounted &&
        shouldStopCameraOnLifecycle(
          state,
          isMobile: Platform.isAndroid || Platform.isIOS,
          cameraActive: _voice.state.cameraEnabled || _voice.state.cameraBusy,
        )) {
      unawaited(_voice.setCameraEnabled(false));
    }
    // 復帰時に未参加ルーム名などのスペース階層キャッシュを最新化する。
    if (state == AppLifecycleState.resumed && mounted) {
      final spaceId = ref.read(navProvider).spaceId;
      if (spaceId != null) {
        ref.invalidate(spaceHierarchyProvider(spaceId));
      }
    }
    // 復帰時にサービスが止まっていれば通話中でも開始し直す（OS による停止対策）。
    final android = _android;
    if (state == AppLifecycleState.resumed && android != null && mounted) {
      final call = _voice.state;
      if (shouldRunAndroidCallService(call)) {
        unawaited(
          android.syncIfInCall(
            inCall: true,
            muted: call.selfMuted || call.selfDeafened,
            roomName: _roomNameOf(call),
          ),
        );
      }
    }
  }

  /// 通話ルームの表示名（未参加・不明なら null）。
  String? _roomNameOf(VoiceCallState call) {
    final roomId = call.roomId;
    return roomId == null
        ? null
        : _client.getRoomById(RoomId(roomId))?.getLocalizedDisplayname();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    ref
        .read(systemLocalesProvider.notifier)
        .setLocales(
          locales ?? WidgetsBinding.instance.platformDispatcher.locales,
        );
  }

  void _openRoomFromNotification(String roomId) {
    unawaited(_openRoomFromNotificationAsync(roomId));
  }

  Future<void> _openRoomFromNotificationAsync(String roomId) async {
    unawaited(_desktop?.showWindow());
    final client = _client;
    // 起動直後はルーム一覧の読み込みが終わっていないことがあるため待つ。
    final room = await resolveNotificationRoom(client, roomId);
    if (room == null || !mounted) return;
    // ルームを含むスペース（参加済みのもの）を探す。DM はホーム。
    String? spaceId;
    if (!room.isDirectChat) {
      for (final parent in room.spaceParents) {
        final id = parent.roomId;
        if (id != null &&
            client.getRoomById(RoomId(id))?.membership == Membership.join) {
          spaceId = id;
          break;
        }
      }
      spaceId ??= client.rooms
          .where(
            (r) => r.isSpace && r.spaceChildren.any((c) => c.roomId == roomId),
          )
          .map((r) => r.id)
          .firstOrNull;
    }
    ref.read(navProvider.notifier).openRoom(roomId, spaceId: spaceId);
  }

  void _onCallState(VoiceCallState call) {
    final inCall = call.isActive;
    final roomName = _roomNameOf(call);
    _lastCallRoomName = inCall ? roomName : null;
    final effectiveMuted = call.selfMuted || call.selfDeafened;
    unawaited(
      _desktop?.updateCall(
        TrayCallState(
          inCall: inCall,
          muted: effectiveMuted,
          roomName: roomName,
        ),
      ),
    );
    // Android はマイク権限が確定してから（connected / reconnecting）サービスを動かす。
    unawaited(
      _android?.update(
        inCall: shouldRunAndroidCallService(call),
        muted: effectiveMuted,
        roomName: roomName,
      ),
    );
    _syncKeepScreenOn(call);
  }

  void _syncKeepScreenOn(VoiceCallState? call) {
    final keepScreenOn = _keepScreenOn;
    if (keepScreenOn == null) return;
    final nav = ref.read(navProvider);
    final enabled = call != null && shouldKeepScreenOn(call: call, nav: nav);
    unawaited(keepScreenOn.setEnabled(enabled));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_desktop?.dispose());
    unawaited(_android?.dispose());
    unawaited(_notifications?.dispose());
    unawaited(_keepScreenOn?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(voiceCallStateProvider, (_, next) {
        final call = next.value;
        if (call != null) _onCallState(call);
      })
      // 設定を読み込んでおく（通知の判定で同期的に読むため）
      ..watch(notificationSettingsProvider);
    ref.listen(loginStateProvider, (_, next) {
      if (next.value == LoginState.loggedOut) {
        unawaited(_notifications?.cancelAll());
      }
    });
    // 開いたルームの通知は消す
    ref.listen(navProvider.select((s) => s.roomId), (_, roomId) {
      if (roomId != null) unawaited(_notifications?.cancelRoom(roomId));
    });
    // 配信視聴中だけ画面を常時点灯にする。
    ref.listen(navProvider.select((s) => (s.roomId, s.mainView)), (_, _) {
      _syncKeepScreenOn(ref.read(voiceCallStateProvider).value);
    });
    // ロケール変更をトレイと通話中通知へ即時反映する
    ref.listen(appLocalizationsProvider, (_, _) {
      _desktop?.refreshLocalizations();
      final call = ref.read(voiceCallStateProvider).value;
      if (call != null && call.isActive) _onCallState(call);
    });
    // 同期による通話中ルーム名変更をトレイと Android 通話通知へ即時反映する。
    // 名前が変わっていない sync では再通知しない（失敗時の再試行連発を防ぐ）。
    ref.listen(syncTickProvider, (_, _) {
      final call = ref.read(voiceCallStateProvider).value;
      if (call == null || !call.isActive) return;
      if (_roomNameOf(call) != _lastCallRoomName) _onCallState(call);
    });
    return widget.child;
  }
}
