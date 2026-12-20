// アプリ全体の定数。

import 'package:flutter/foundation.dart' show kDebugMode;

import 'build_channel.dart';

abstract final class AppConfig {
  static const _envAppName = String.fromEnvironment('MV_APP_NAME');
  static const _buildChannel = String.fromEnvironment('MV_BUILD_CHANNEL');

  /// 実効チャンネル。`MV_BUILD_CHANNEL` が未指定の開発ビルドは、ネイティブ側の
  /// 既定（Debug 構成なら debug）に合わせて debug として扱う。
  static BuildChannel get _channel {
    final parsed = BuildChannel.parse(_buildChannel);
    if (parsed == BuildChannel.dev && kDebugMode) return BuildChannel.debug;
    return parsed;
  }

  /// チャンネルごとの表示名。
  ///
  /// `MV_APP_NAME` が指定されていればそれを優先し、無ければチャンネルから決める。
  static String get appName {
    if (_envAppName.isNotEmpty) return _envAppName;
    return appNameForChannel(_channel);
  }

  static String get clientName => appName;
  static const packageId = 'com.tomadoi.app.sardry';

  /// Windows の通知など、チャンネルごとに分けたい ID。
  static String get channelPackageId => packageIdForChannel(_channel);

  /// Windows の通知用 GUID。チャンネルごとに別の通知 ID にする。
  static String get windowsNotificationGuid =>
      windowsNotificationGuidForChannel(_channel);

  static String appNameForChannel(BuildChannel channel) => switch (channel) {
    BuildChannel.nightly => 'Sardry Nightly',
    BuildChannel.debug => 'Sardry Debug',
    _ => 'Sardry',
  };

  static String packageIdForChannel(BuildChannel channel) => switch (channel) {
    BuildChannel.nightly => '$packageId.nightly',
    BuildChannel.debug => '$packageId.debug',
    _ => packageId,
  };

  static String windowsNotificationGuidForChannel(BuildChannel channel) =>
      switch (channel) {
        BuildChannel.nightly => 'b5d0a7e4-3c1f-4f7e-9a51-6d2a0c8e7f14',
        BuildChannel.debug => 'b5d0a7e4-3c1f-4f7e-9a51-6d2a0c8e7f15',
        _ => 'b5d0a7e4-3c1f-4f7e-9a51-6d2a0c8e7f13',
      };

  static const defaultHomeserver = 'matrix.org';

  /// OAuth 2.0 の動的クライアント登録（MSC2966）で送る client_uri。
  /// https である必要がある（ログイン時の同意画面にアプリのページとして表示される）。
  static final oidcClientUri = Uri.parse(
    'https://github.com/shiroha-a/niboshi',
  );

  /// ボイスチャンネル（Element の「ビデオルーム」と同じルームタイプ）。
  static const voiceRoomType = 'org.matrix.msc3417.call';

  /// 画像パック（stable / MSC2545）。state event と account data。
  static const imagePackEventType = 'm.room.image_pack';
  static const imagePackRoomsAccountDataType = 'm.image_pack.rooms';

  /// 個人パック。MSC2545 の stable 仕様には含まれないが、実装している
  /// クライアントがあるため legacy の `im.ponies.user_emotes` と併読する。
  static const imagePackAccountDataType = 'm.image_pack';

  /// 画像パック（legacy / Element などが使う im.ponies.*）。
  static const legacyRoomEmotesEventType = 'im.ponies.room_emotes';
  static const legacyEmoteRoomsAccountDataType = 'im.ponies.emote_rooms';
  static const legacyUserEmotesAccountDataType = 'im.ponies.user_emotes';
}
