// メッセージ通知（Linux: freedesktop 通知 / Windows: トースト / Android: 通知チャンネル）。
//
// SDK の onNotification（プッシュルールで notify と判定された新着イベント）を受けて、
// 設定・表示中のルーム・ウィンドウのフォーカスで絞り込んでから表示する。

import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:matrix/matrix.dart';
import 'package:meta/meta.dart';

import '../core/app_config.dart';
import '../core/logging.dart';
import '../l10n/generated/app_localizations.dart';
import 'notification_settings.dart';

final _log = log('notifications');

/// 通知を出すかどうか（純粋関数・テスト用）。
bool shouldNotify({
  required NotificationSettings settings,
  required bool fromSelf,
  required bool isDirect,
  required bool isHighlight,
  required bool roomIsOpenAndFocused,
}) {
  if (!settings.enabled || fromSelf || roomIsOpenAndFocused) return false;
  if (settings.mentionsAndDmsOnly && !isDirect && !isHighlight) return false;
  return true;
}

/// アプリの起動が通知タップによるものなら、その通知の payload（ルーム ID）を返す。
String? notificationLaunchRoomId(NotificationAppLaunchDetails? details) {
  if (details == null || !details.didNotificationLaunchApp) return null;
  final payload = details.notificationResponse?.payload;
  if (payload == null || payload.isEmpty) return null;
  return payload;
}

/// 通知から開く対象のルームを、起動直後のルーム一覧読み込みを待って解決する。
///
/// 未ログイン・ルーム一覧の読み込み失敗・退出済み/招待中/存在しないルームなら null。
Future<Room?> resolveNotificationRoom(Client client, String roomId) async {
  if (roomId.isEmpty || !client.isLogged()) return null;
  final loading = client.roomsLoading;
  if (loading != null) {
    try {
      await loading;
    } on Object catch (e, s) {
      _log.warning('通知から開くルーム一覧を読み込めませんでした', e, s);
      return null;
    }
  }
  final room = client.getRoomById(RoomId(roomId));
  if (room == null || room.membership != Membership.join || room.isSpace) {
    return null;
  }
  return room;
}

class NotificationService {
  NotificationService({
    required this.client,
    required this.settings,
    required this.isRoomVisible,
    required this.onOpenRoom,
    AppLocalizations Function()? l10n,
    @visibleForTesting FlutterLocalNotificationsPlugin? plugin,
    @visibleForTesting bool? supportsLaunchDetails,
    @visibleForTesting bool? dedupeLaunchResponse,
    @visibleForTesting Duration? launchEchoTimeout,
  }) : _l10n = l10n ?? (() => lookupAppLocalizations(const Locale('ja'))),
       _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       // Linux 実装は getNotificationAppLaunchDetails が未実装。
       _supportsLaunchDetails = supportsLaunchDetails ?? !Platform.isLinux,
       // Windows は起動通知が launch details と応答コールバックの両方に来る。
       _dedupeLaunchResponse = dedupeLaunchResponse ?? Platform.isWindows,
       _launchEchoTimeout = launchEchoTimeout ?? const Duration(seconds: 2);

  final Client client;
  final NotificationSettings Function() settings;

  /// そのルームを開いていて、かつウィンドウにフォーカスがあるか。
  final bool Function(String roomId) isRoomVisible;
  final void Function(String roomId) onOpenRoom;
  final AppLocalizations Function() _l10n;
  final FlutterLocalNotificationsPlugin _plugin;
  final bool _supportsLaunchDetails;
  final bool _dedupeLaunchResponse;
  final Duration _launchEchoTimeout;
  final _earlyResponsePayloads = <String>{};
  bool _checkingLaunchDetails = false;
  String? _launchPayloadAwaitingEcho;
  Timer? _launchEchoTimer;
  StreamSubscription<Event>? _sub;
  bool _ready = false;

  /// ルームごとの通知 ID（同じルームの通知は置き換える）。
  int _idFor(String roomId) => roomId.hashCode & 0x7fffffff;

  Future<void> start() async {
    _clearLaunchEcho();
    _earlyResponsePayloads.clear();
    _checkingLaunchDetails = _supportsLaunchDetails;
    try {
      _ready =
          await _plugin.initialize(
            settings: InitializationSettings(
              android: const AndroidInitializationSettings(
                '@mipmap/ic_launcher',
              ),
              linux: LinuxInitializationSettings(
                defaultActionName: _l10n().notificationLinuxOpenAction,
                defaultIcon: AssetsLinuxIcon('assets/icons/app_icon.png'),
              ),
              windows: WindowsInitializationSettings(
                appName: AppConfig.appName,
                appUserModelId: AppConfig.channelPackageId,
                guid: AppConfig.windowsNotificationGuid,
              ),
            ),
            onDidReceiveNotificationResponse: _onNotificationResponse,
          ) ??
          false;
      // Windows は initialize 後でないと getNotificationAppLaunchDetails が使えない。
      if (_ready && _supportsLaunchDetails) {
        await _deliverLaunchNotification();
      }
      if (Platform.isAndroid) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
    } on Object catch (e, s) {
      // 通知デーモンがない環境などでは通知なしで続ける
      _log.warning('通知を初期化できませんでした', e, s);
      _ready = false;
    } finally {
      _checkingLaunchDetails = false;
      _earlyResponsePayloads.clear();
    }
    _sub = client.onNotification.stream.listen((e) => unawaited(_handle(e)));
  }

  void _onNotificationResponse(NotificationResponse response) {
    final roomId = response.payload;
    if (roomId == null || roomId.isEmpty) return;
    if (_checkingLaunchDetails) _earlyResponsePayloads.add(roomId);
    if (_dedupeLaunchResponse &&
        _launchPayloadAwaitingEcho != null &&
        _launchPayloadAwaitingEcho == roomId) {
      // Windows の起動通知エコー。起動通知で開いた分なので重複して開かない。
      _clearLaunchEcho();
      return;
    }
    // 別ルームの応答が先に来ても起動通知のエコー待ちは残す。遅れて届いた
    // 起動通知のエコーを新しいタップとして起動ルームを開き直さないため。
    onOpenRoom(roomId);
  }

  Future<void> _deliverLaunchNotification() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      final roomId = notificationLaunchRoomId(details);
      if (roomId == null) return;
      // 起動中に応答コールバックで既に処理した通知なら重複して開かない。
      if (_earlyResponsePayloads.remove(roomId)) return;
      if (_dedupeLaunchResponse) {
        _launchPayloadAwaitingEcho = roomId;
        _launchEchoTimer?.cancel();
        _launchEchoTimer = Timer(_launchEchoTimeout, () {
          if (_launchPayloadAwaitingEcho == roomId) {
            _launchPayloadAwaitingEcho = null;
          }
          _launchEchoTimer = null;
        });
      }
      onOpenRoom(roomId);
    } on Object catch (e, s) {
      _log.warning('通知からの起動情報を取得できませんでした', e, s);
    }
  }

  void _clearLaunchEcho() {
    _launchEchoTimer?.cancel();
    _launchEchoTimer = null;
    _launchPayloadAwaitingEcho = null;
  }

  Future<void> _handle(Event event) async {
    if (!_ready) return;
    final room = event.room;
    final eval = client.pushruleEvaluator.match(event);
    final notify = shouldNotify(
      settings: settings(),
      fromSelf: event.senderId == client.userID,
      isDirect: room.isDirectChat,
      isHighlight: eval.highlight,
      roomIsOpenAndFocused: isRoomVisible(room.id),
    );
    if (!notify) return;

    final sender = event.senderFromMemoryOrFallback.calcDisplayname();
    final roomName = room.getLocalizedDisplayname();
    final l10n = _l10n();
    final title = room.isDirectChat
        ? sender
        : l10n.notificationGroupTitle(sender, roomName);
    final body = event.type == EventTypes.Encrypted
        ? l10n.notificationEncryptedBody
        : event.calcLocalizedBody(
            const MatrixDefaultLocalizations(),
            hideReply: true,
            plaintextBody: true,
          );
    final sound = settings().playSound;

    try {
      await _plugin.show(
        id: _idFor(room.id),
        title: title,
        body: body,
        payload: room.id,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            room.isDirectChat ? 'dm' : 'messages',
            room.isDirectChat
                ? l10n.notificationChannelDirect
                : l10n.notificationChannelMessages,
            importance: Importance.high,
            priority: Priority.high,
            playSound: sound,
            category: AndroidNotificationCategory.message,
          ),
          linux: LinuxNotificationDetails(
            category: LinuxNotificationCategory.imReceived,
            suppressSound: !sound,
          ),
          windows: WindowsNotificationDetails(
            audio: sound ? null : WindowsNotificationAudio.silent(),
          ),
        ),
      );
    } on Object catch (e, s) {
      _log.warning('通知を表示できませんでした', e, s);
    }
  }

  Future<void> cancelRoom(String roomId) async {
    if (_ready) await _plugin.cancel(id: _idFor(roomId));
  }

  Future<void> cancelAll() async {
    if (_ready) await _plugin.cancelAll();
  }

  Future<void> dispose() async {
    _clearLaunchEcho();
    await _sub?.cancel();
  }
}
