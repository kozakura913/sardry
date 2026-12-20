// トレイ・通知・Android 通話通知の ja 文言が従来のハードコード文言と一致することのテスト。

import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/core/app_config.dart';
import 'package:sardry/core/build_channel.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  test('アプリ名とパッケージ ID は Sardry', () {
    expect(AppConfig.appName, 'Sardry Debug');
    expect(AppConfig.clientName, 'Sardry Debug');
    expect(AppConfig.packageId, 'com.tomadoi.app.sardry');
  });

  test('チャンネルごとの表示名・ID・通知 GUID が分かれている', () {
    expect(AppConfig.appNameForChannel(BuildChannel.release), 'Sardry');
    expect(AppConfig.appNameForChannel(BuildChannel.nightly), 'Sardry Nightly');
    expect(AppConfig.appNameForChannel(BuildChannel.debug), 'Sardry Debug');

    expect(
      AppConfig.packageIdForChannel(BuildChannel.release),
      'com.tomadoi.app.sardry',
    );
    expect(
      AppConfig.packageIdForChannel(BuildChannel.nightly),
      'com.tomadoi.app.sardry.nightly',
    );
    expect(
      AppConfig.packageIdForChannel(BuildChannel.debug),
      'com.tomadoi.app.sardry.debug',
    );

    final releaseGuid = AppConfig.windowsNotificationGuidForChannel(
      BuildChannel.release,
    );
    expect(
      AppConfig.windowsNotificationGuidForChannel(BuildChannel.dev),
      releaseGuid,
    );
    expect(
      AppConfig.windowsNotificationGuidForChannel(BuildChannel.nightly),
      isNot(releaseGuid),
    );
    expect(
      AppConfig.windowsNotificationGuidForChannel(BuildChannel.debug),
      isNot(releaseGuid),
    );
    expect(
      AppConfig.windowsNotificationGuidForChannel(BuildChannel.debug),
      isNot(AppConfig.windowsNotificationGuidForChannel(BuildChannel.nightly)),
    );
  });

  test('トレイの文言が従来どおり', () {
    expect(
      l10n.trayTooltipInCall(AppConfig.appName, 'room'),
      '${AppConfig.appName} — 通話中: room',
    );
    expect(l10n.trayShowApp(AppConfig.appName), '${AppConfig.appName} を表示');
    expect(l10n.trayInCall('room'), '通話中: room');
    expect(l10n.trayMuteMic, 'マイクをミュート');
    expect(l10n.trayDisconnect, '通話を切断');
    expect(l10n.trayQuit, '終了');
  });

  test('通知の文言が従来どおり', () {
    expect(l10n.notificationLinuxOpenAction, '開く');
    expect(l10n.notificationEncryptedBody, '暗号化されたメッセージ');
    expect(l10n.notificationChannelDirect, 'ダイレクトメッセージ');
    expect(l10n.notificationChannelMessages, 'メッセージ');
    expect(l10n.notificationGroupTitle('sender', 'room'), 'sender（#room）');
  });

  test('Android 通話通知の文言が従来どおり', () {
    expect(l10n.callNotificationTitle, '通話中');
    expect(l10n.callNotificationChannelName, '通話');
    expect(l10n.callNotificationChannelDescription, '通話中に表示されます');
    expect(l10n.callNotificationUnmute, 'ミュート解除');
    expect(l10n.callNotificationMute, 'ミュート');
    expect(l10n.callNotificationDisconnect, '切断');
    expect(l10n.callNotificationRoom('a'), '#a');
    expect(l10n.callNotificationRoomMuted('a'), '#a（ミュート中）');
  });
}
