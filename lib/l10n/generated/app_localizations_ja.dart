// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appSyncing => '同期しています…';

  @override
  String get commonCancel => 'キャンセル';

  @override
  String get commonSave => '保存';

  @override
  String get commonClose => '閉じる';

  @override
  String get commonDone => '完了';

  @override
  String get sendKeyEnterLabel => 'Enter で送信';

  @override
  String get sendKeyEnterDescription => 'Enter で送信、Shift+Enter で改行（既定）';

  @override
  String get sendKeyCtrlEnterLabel => 'Ctrl+Enter で送信';

  @override
  String get sendKeyCtrlEnterDescription =>
      'Ctrl+Enter（macOS では Cmd+Enter）で送信、Enter で改行';

  @override
  String get sendKeyShiftEnterLabel => 'Shift+Enter で送信';

  @override
  String get sendKeyShiftEnterDescription => 'Shift+Enter で送信、Enter で改行';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsSectionGeneral => '一般';

  @override
  String get settingsSectionTheme => '外観';

  @override
  String get settingsSectionAccount => 'アカウント';

  @override
  String get settingsSectionSecurity => '暗号化とデバイス';

  @override
  String get settingsSectionChat => 'チャット';

  @override
  String get settingsSectionLanguage => '言語';

  @override
  String get settingsSectionVoice => '音声';

  @override
  String get settingsSectionCamera => 'カメラ';

  @override
  String get settingsSectionScreenShare => '画面共有';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSectionAbout => 'このアプリについて';

  @override
  String get settingsLogoutConfirmTitle => 'ログアウトしますか？';

  @override
  String get settingsLogoutConfirmBody =>
      'リカバリーキーを保存していない場合、暗号化されたメッセージが読めなくなることがあります。';

  @override
  String get settingsLogoutAction => 'ログアウト';

  @override
  String settingsLogoutFailed(String error) {
    return 'ログアウトできませんでした: $error';
  }

  @override
  String settingsAccountDevice(String deviceName, String deviceId) {
    return 'デバイス: $deviceName ($deviceId)';
  }

  @override
  String get settingsAccountDisplayName => '表示名';

  @override
  String get settingsAccountDisplayNameChanged => '変更しました';

  @override
  String get settingsAccountDisplayNameChangeFailed => '表示名を変更できませんでした';

  @override
  String get settingsSecurityReadyWithBackup => 'このデバイスは検証済みで、鍵のバックアップが有効です';

  @override
  String get settingsSecurityReadyNoBackup => 'このデバイスは検証済みです（鍵のバックアップは未設定）';

  @override
  String get settingsSecurityUnverified => 'このデバイスは未検証です';

  @override
  String get settingsSecurityNotInitialized => '暗号化の鍵がまだ設定されていません';

  @override
  String get settingsSecurityUnavailable => '暗号化ライブラリを読み込めません';

  @override
  String get settingsSecurityChecking => '確認しています…';

  @override
  String get settingsSecuritySetup => '設定する';

  @override
  String get settingsSecurityVerifyOtherDevice => '他のデバイスを検証';

  @override
  String get settingsSecurityOwnDevices => '自分のデバイス';

  @override
  String get settingsSecurityThisDevice => '（このデバイス）';

  @override
  String get settingsSecurityVerify => '検証';

  @override
  String get settingsSecurityVerifyStartFailed => '検証を開始できませんでした';

  @override
  String get settingsGeneralImageLoadTitle => '画像の読み込み';

  @override
  String get settingsGeneralImageLoadDescription => 'チャット内の画像を自動で読み込む条件を設定します。';

  @override
  String get imageAutoLoadAlwaysLabel => '常に自動で読み込む';

  @override
  String get imageAutoLoadAlwaysDescription => 'Wi-Fi・モバイル回線を問わず画像を自動で読み込みます';

  @override
  String get imageAutoLoadWifiOnlyLabel => 'Wi-Fi 接続時のみ自動で読み込む';

  @override
  String get imageAutoLoadWifiOnlyDescription =>
      'モバイル回線では画像を自動で読み込まず、ボタンから表示します';

  @override
  String get imageAutoLoadWifiOnlyMobileOnly =>
      'モバイル端末（Android / iOS）でのみ選択できます';

  @override
  String get imageAutoLoadNeverLabel => '自動で読み込まない';

  @override
  String get imageAutoLoadNeverDescription => 'すべての回線で画像を自動で読み込まず、ボタンから表示します';

  @override
  String get settingsGeneralVoiceTitle => 'ボイスチャット';

  @override
  String get settingsGeneralAutoWatchVideoStreams => '映像配信が開始されたら自動で再生する';

  @override
  String get settingsGeneralAutoWatchVideoStreamsSub =>
      '通話中に他の参加者が画面共有やカメラ配信を開始したときに、手動操作なしで視聴を開始します';

  @override
  String get settingsGeneralWindowTitle => 'ウィンドウ';

  @override
  String get settingsGeneralCloseToTray => '閉じるとトレイに格納';

  @override
  String get settingsGeneralCloseToTraySub =>
      'ウィンドウを閉じてもアプリと通話を続けます（終了はトレイのメニューから）';

  @override
  String get settingsChatSendKeyTitle => 'メッセージ送信キー';

  @override
  String get settingsChatImeNote => '日本語などの IME 変換中は、変換確定の Enter で送信されません。';

  @override
  String get settingsChatImageUploadTitle => '画像のアップロード';

  @override
  String get settingsChatAutoResizeUploadImages => '大きい画像を自動でリサイズする';

  @override
  String get settingsChatAutoResizeUploadImagesSub =>
      '長辺が 2048px を超える画像を送信時に自動で縮小してアップロードします';

  @override
  String get settingsChatConvertUploadImagesToWebp =>
      'JPEG・PNG を WebP に変換してアップロードする';

  @override
  String get settingsChatConvertUploadImagesToWebpSub =>
      '送信時に JPEG・PNG の静止画を WebP 形式へ変換してアップロードします（アニメーション画像はそのまま送信します）';

  @override
  String get settingsLanguageTitle => '言語';

  @override
  String get settingsLanguageDescription =>
      '表示言語を選択します。システムに従う場合は OS の設定が使われます。';

  @override
  String get settingsLanguageSystem => 'システムに従う';

  @override
  String get settingsLanguageSystemSub => 'システムの言語設定に従います';

  @override
  String get settingsNotificationsShow => '通知を表示';

  @override
  String get settingsNotificationsShowSub => '新着メッセージをデスクトップ / 端末の通知で知らせます';

  @override
  String get settingsNotificationsMentionsOnly => 'メンションと DM だけ';

  @override
  String get settingsNotificationsMentionsOnlySub =>
      'グループのルームは @メンションされたときだけ通知します';

  @override
  String get settingsNotificationsSound => '通知音';

  @override
  String get settingsNotificationsSoundSub => '通知と一緒に音を鳴らします';

  @override
  String get settingsNotificationsFocusedNote => '表示中のルームにフォーカスがあるときは通知しません。';

  @override
  String get settingsAboutDescription => 'Discord 風の Matrix クライアント（チャット・音声通話）。';

  @override
  String get settingsAboutLicense => 'ライセンス: AGPL-3.0-or-later';

  @override
  String get settingsAboutCredits =>
      'matrix Dart SDK（AGPL-3.0）、livekit_client（Apache-2.0）ほかを使用しています。';

  @override
  String get settingsAboutOpenSourceLicenses => 'オープンソースライセンス';

  @override
  String get settingsAboutCacheTitle => 'キャッシュ';

  @override
  String get settingsAboutCacheDescription =>
      '画像などのキャッシュを保存しています。使用量は「使用量を計算」を押したときに計算します。';

  @override
  String get settingsAboutCacheUsageUncalculated => 'まだ計算していません';

  @override
  String get settingsAboutCacheUsageCalculating => '計算中…';

  @override
  String get settingsAboutCacheCalculate => '使用量を計算';

  @override
  String get settingsAboutCacheClear => 'キャッシュをクリア';

  @override
  String get settingsAboutCacheClearing => 'クリアしています…';

  @override
  String get settingsAboutCacheCleared => 'キャッシュをクリアしました';

  @override
  String settingsAboutCacheFailed(String error) {
    return 'キャッシュをクリアできませんでした: $error';
  }

  @override
  String settingsAboutCacheCalculateFailed(String error) {
    return 'キャッシュの使用量を計算できませんでした: $error';
  }

  @override
  String get shellWelcomeTitle => 'ルームを選んでください';

  @override
  String get shellWelcomeBody => '左のサイドバーからルームまたは DM を開きます';

  @override
  String get authTagline => 'Matrix のチャットと音声通話';

  @override
  String get authHomeserverLabel => 'ホームサーバー';

  @override
  String get authHomeserverHelp => 'matrix.org などの公開サーバー、または自分のサーバーのアドレス';

  @override
  String get authContinue => '続ける';

  @override
  String get authChange => '変更';

  @override
  String get authCheckingServer => 'サーバーを確認しています…';

  @override
  String get authCompleteBrowserLogin => 'ブラウザでログインを完了してください…';

  @override
  String get authLoggingIn => 'ログインしています…';

  @override
  String get authNoLoginMethod => 'このサーバーで使えるログイン方式がありません';

  @override
  String get authBrowserLogin => 'ブラウザでログイン';

  @override
  String get authOauthDescription => 'OAuth 2.0。パスワードはこのアプリに渡りません（推奨）';

  @override
  String get authSsoLogin => 'SSO でログイン';

  @override
  String authSsoProviderLogin(String provider) {
    return '$provider でログイン';
  }

  @override
  String get authPasswordLogin => 'パスワードでログイン';

  @override
  String get authUsernameHint => 'ユーザー名（@user:server も可）';

  @override
  String get authPasswordHint => 'パスワード';

  @override
  String get authLoginAction => 'ログイン';

  @override
  String get authErrorForbidden => 'ユーザー名またはパスワードが違います';

  @override
  String get authErrorUserDeactivated => 'このアカウントは無効化されています';

  @override
  String get authErrorLimitExceeded => '試行回数が多すぎます。しばらく待ってからやり直してください';

  @override
  String get authHomeserverRequired => 'ホームサーバーを入力してください';

  @override
  String authHomeserverInvalidUrl(String input) {
    return 'URL として解釈できません: $input';
  }

  @override
  String get authPageSuccessTitle => 'ログインしました';

  @override
  String authPageSuccessBody(String appName) {
    return '$appName に戻ってください。このタブは閉じてかまいません。';
  }

  @override
  String get authPageFailureTitle => 'ログインできませんでした';

  @override
  String get authBrowserNoResponse => 'ブラウザからの応答がありません';

  @override
  String authBrowserOpenFailed(String uri) {
    return 'ブラウザを開けません: $uri';
  }

  @override
  String get authMissingAuthCode => '認可コードを受け取れませんでした';

  @override
  String get authMissingLoginToken => 'ログイントークンを受け取れませんでした';

  @override
  String spacesCreateRoomTitle(String space) {
    return '「$space」にルームを作成';
  }

  @override
  String get spacesRoomKindText => 'テキスト';

  @override
  String get spacesRoomKindVoice => 'ボイス';

  @override
  String get spacesRoomNameHint => 'ルーム名';

  @override
  String get spacesRoomEncrypted => 'エンドツーエンド暗号化';

  @override
  String get spacesRoomEncryptionIrreversible => 'あとから無効にはできません';

  @override
  String get spacesCreate => '作成';

  @override
  String spacesCreateRoomFailed(String error) {
    return 'ルームを作成できませんでした: $error';
  }

  @override
  String get spacesTitle => 'スペース';

  @override
  String get spacesTabCreate => '作成する';

  @override
  String get spacesTabJoin => '参加する';

  @override
  String get spacesNameHint => 'スペースの名前（例: 開発チーム）';

  @override
  String get spacesJoinHint => '#space:matrix.org または https://matrix.to/#/…';

  @override
  String get spacesJoin => '参加';

  @override
  String spacesActionFailed(String error) {
    return 'できませんでした: $error';
  }

  @override
  String get spacesDmTitle => 'ダイレクトメッセージ';

  @override
  String get spacesDmStart => '開始';

  @override
  String get spacesDmInvalidUserId => 'ユーザー ID は @user:server の形式で入力してください';

  @override
  String spacesDmStartFailed(String error) {
    return 'DM を開始できませんでした: $error';
  }

  @override
  String get spacesDefaultTextCategory => 'テキストルーム';

  @override
  String get spacesDefaultVoiceCategory => 'ボイスルーム';

  @override
  String get shellSpaceNotFound => 'スペースが見つかりません';

  @override
  String get shellSpaceMenu => 'スペースのメニュー';

  @override
  String get shellInviteLink => '招待リンク';

  @override
  String get shellClose => '閉じる';

  @override
  String get shellLeaveSpaceFailed => 'スペースから退出できませんでした';

  @override
  String get shellCreateTextRoom => 'テキストルームを作成';

  @override
  String get shellCreateVoiceRoom => 'ボイスルームを作成';

  @override
  String get shellLeaveSpace => 'スペースから退出';

  @override
  String get shellJoinRoomFailed => 'ルームに参加できませんでした';

  @override
  String get shellJoin => '参加';

  @override
  String shellParticipantCount(int count) {
    return '$count人';
  }

  @override
  String get shellHome => 'ホーム';

  @override
  String shellInviteSection(int count) {
    return '招待 — $count';
  }

  @override
  String get shellDirectMessages => '▼ ダイレクトメッセージ';

  @override
  String get shellNoDms => 'まだ DM はありません';

  @override
  String get shellOtherRooms => '▼ その他のルーム';

  @override
  String get shellMembersTab => 'メンバー';

  @override
  String shellSelf(String name) {
    return '$name (自分)';
  }

  @override
  String shellInCall(String call) {
    return '$callに参加中';
  }

  @override
  String shellInCallMuted(String call) {
    return '$callに参加中（消音）';
  }

  @override
  String shellAdminsSection(int count) {
    return '管理者 — $count';
  }

  @override
  String shellModeratorsSection(int count) {
    return 'モデレーター — $count';
  }

  @override
  String shellMembersSection(int count) {
    return 'メンバー — $count';
  }

  @override
  String get shellRoomInfo => 'ルーム情報';

  @override
  String get shellEncryption => '暗号化';

  @override
  String get shellEncryptionMegolm => 'Megolm';

  @override
  String get shellEncryptionNone => 'なし';

  @override
  String get shellServer => 'サーバー';

  @override
  String get shellServerUnknown => '不明';

  @override
  String get shellHomeTooltip => 'ホーム（ダイレクトメッセージ）';

  @override
  String get shellAddSpace => 'スペースを作成・参加';

  @override
  String get shellSettings => '設定';

  @override
  String get shellLogout => 'ログアウト';

  @override
  String get shellVoiceConnected => '音声接続済み';

  @override
  String get shellVoiceConnecting => '接続しています…';

  @override
  String get shellVoiceReconnecting => '再接続しています…';

  @override
  String get shellVoiceFailed => '接続に失敗しました';

  @override
  String get shellVoiceDisconnected => '未接続';

  @override
  String get shellVoiceDisconnect => '切断';

  @override
  String get shellVoiceMute => 'ミュート';

  @override
  String get shellVoiceUnmute => 'ミュート解除';

  @override
  String get shellVoiceDeafen => 'スピーカーミュート';

  @override
  String get shellVoiceUndeafen => 'スピーカーミュート解除';

  @override
  String get shellVoiceSettings => '音声設定';

  @override
  String get chatTimeJustNow => 'たった今';

  @override
  String chatTimeMinutesAgo(int minutes) {
    return '$minutes分前';
  }

  @override
  String chatTimeYesterday(String time) {
    return '昨日 $time';
  }

  @override
  String chatTimeThisYear(int month, int day, String time) {
    return '$month/$day $time';
  }

  @override
  String chatTimeOtherYear(int year, int month, int day, String time) {
    return '$year/$month/$day $time';
  }

  @override
  String chatDateSeparator(int year, int month, int day) {
    return '$year年$month月$day日';
  }

  @override
  String get chatEditedSuffix => '・ 編集済';

  @override
  String get chatEditedMarker => '（編集済）';

  @override
  String chatThreadReplyCount(int count) {
    return '$count件の返信';
  }

  @override
  String chatThreadLastUpdated(String time) {
    return '最終更新 $time';
  }

  @override
  String get chatMessageRedacted => 'メッセージは削除されました';

  @override
  String get chatMessageUndecryptable => 'このメッセージを復号できません（鍵を待っています）';

  @override
  String get chatSendFailed => '送信できませんでした';

  @override
  String get chatResendFailed => '再送できませんでした';

  @override
  String get chatResend => '再送';

  @override
  String get chatDiscardFailed => '破棄できませんでした';

  @override
  String get chatDiscard => '破棄';

  @override
  String chatSystemRoomCreated(String who) {
    return '$who がルームを作成しました';
  }

  @override
  String chatSystemRoomNameChanged(String who, String name) {
    return '$who がルーム名を「$name」に変更しました';
  }

  @override
  String chatSystemRoomTopicChanged(String who) {
    return '$who がトピックを変更しました';
  }

  @override
  String chatSystemEncryptionEnabled(String who) {
    return '$who がエンドツーエンド暗号化を有効にしました';
  }

  @override
  String chatSystemJoined(String target) {
    return '$target が参加しました';
  }

  @override
  String chatSystemDeclinedInvite(String target) {
    return '$target が招待を辞退しました';
  }

  @override
  String chatSystemKicked(String who, String target) {
    return '$who が $target を退出させました';
  }

  @override
  String chatSystemLeft(String target) {
    return '$target が退出しました';
  }

  @override
  String chatSystemInvited(String who, String target) {
    return '$who が $target を招待しました';
  }

  @override
  String chatSystemBanned(String who, String target) {
    return '$who が $target をBANしました';
  }

  @override
  String chatSystemMembershipChanged(String target) {
    return '$target のメンバー状態が変わりました';
  }

  @override
  String get chatRoomNotFound => 'ルームが見つかりません';

  @override
  String get chatCallChat => '通話チャット';

  @override
  String get chatOpenFullscreen => 'チャットを全画面で開く';

  @override
  String get chatCloseSidePane => 'チャットサイドペインを閉じる';

  @override
  String get chatCallView => '通話画面';

  @override
  String get chatThreads => 'スレッド';

  @override
  String get chatMembers => 'メンバー';

  @override
  String chatTimelineLoadFailed(String error) {
    return '読み込めません: $error';
  }

  @override
  String get chatLoadOlderMessages => '過去のメッセージを読み込む';

  @override
  String chatRoomWelcome(String room) {
    return '#$room へようこそ';
  }

  @override
  String get chatRoomStartBody => 'ここがこのルームの始まりです。';

  @override
  String get chatInviteBody => 'このルームに招待されています。';

  @override
  String get chatDeclineInviteFailed => '招待を辞退できませんでした';

  @override
  String get chatDeclineInvite => '辞退';

  @override
  String get chatJoinRoomFailed => 'ルームに参加できませんでした';

  @override
  String get chatJoin => '参加';

  @override
  String get chatRoomLinkJoinTitle => 'ルームに参加しますか？';

  @override
  String chatRoomLinkJoinBody(String room) {
    return '「$room」に参加しますか？';
  }

  @override
  String get chatDownload => 'ダウンロード';

  @override
  String get chatChooseSaveLocation => '保存先を選択';

  @override
  String chatSavedFile(String name) {
    return '保存しました: $name';
  }

  @override
  String chatSaveFileFailed(String error) {
    return '保存できませんでした: $error';
  }

  @override
  String get chatAttachmentLoadFailed => '画像を読み込めませんでした';

  @override
  String get chatAttachmentRetry => '再試行';

  @override
  String get chatImageLoadButton => '表示する';

  @override
  String chatImageLoadButtonWithSize(String size) {
    return '表示する ($size)';
  }

  @override
  String get chatEncrypted => '暗号化';

  @override
  String get chatChooseAttachFile => '添付するファイルを選択';

  @override
  String chatFileReadFailed(String name, String error) {
    return 'ファイルを読み込めませんでした ($name): $error';
  }

  @override
  String chatFilePickFailed(String error) {
    return 'ファイルを選択できませんでした: $error';
  }

  @override
  String chatAttachPrepareFailed(String error) {
    return '添付ファイルを処理できませんでした: $error';
  }

  @override
  String get chatHeicAttachConfirmTitle => 'HEIC 画像をそのまま添付しますか？';

  @override
  String chatHeicAttachConfirmMessageSingle(String name) {
    return 'この端末では「$name」を JPEG に変換できないため、位置情報（GPS）などの EXIF 情報を削除できません。そのまま添付すると、位置情報などが含まれたまま送信される可能性があります。';
  }

  @override
  String chatHeicAttachConfirmMessageMultiple(int count, String names) {
    return 'この端末では位置情報（GPS）などの EXIF 情報を削除できない HEIC 画像が $count 件含まれています（$names）。そのまま添付すると、位置情報などが含まれたまま送信される可能性があります。';
  }

  @override
  String get chatHeicAttachExcludeAction => 'HEIC を除外';

  @override
  String get chatMetadataStripConfirmTitle => '画像をそのまま添付しますか？';

  @override
  String chatMetadataStripConfirmMessageSingle(String name) {
    return '「$name」から位置情報（GPS）などの EXIF 情報を削除できませんでした。そのまま添付すると、位置情報などが含まれたまま送信される可能性があります。';
  }

  @override
  String chatMetadataStripConfirmMessageMultiple(int count, String names) {
    return '位置情報（GPS）などの EXIF 情報を削除できない画像が $count 件含まれています（$names）。そのまま添付すると、位置情報などが含まれたまま送信される可能性があります。';
  }

  @override
  String get chatMetadataStripExcludeAction => '画像を除外';

  @override
  String chatAttachConfirmNamesOverflow(String names, int remaining) {
    return '$names ほか $remaining 件';
  }

  @override
  String get chatAttachConfirmNamesSeparator => '、';

  @override
  String get chatAttachConfirmAction => 'そのまま添付';

  @override
  String chatSendFailedWithError(String error) {
    return '送信できませんでした: $error';
  }

  @override
  String chatComposerHint(String room) {
    return '#$room へメッセージを入力… (Markdown / 添付対応)';
  }

  @override
  String get chatCannotPostNoEncryption => '暗号化が利用できないため、このルームには投稿できません';

  @override
  String get chatCannotPost => 'このルームには投稿できません';

  @override
  String get chatAttachFile => 'ファイルを添付';

  @override
  String get chatEmoji => '絵文字';

  @override
  String get chatEmojiNoRecents => '最近使った絵文字はありません';

  @override
  String get chatMentionRoomDescription => 'ルーム内の全員に通知';

  @override
  String get chatSend => '送信';

  @override
  String chatSendWithShortcut(String shortcut) {
    return '送信 ($shortcut)';
  }

  @override
  String chatSaveWithShortcut(String shortcut) {
    return '保存 ($shortcut)';
  }

  @override
  String get chatEditingMessage => 'メッセージを編集中（Esc でキャンセル）';

  @override
  String chatReplyingTo(String who) {
    return '$who に返信中';
  }

  @override
  String get chatReactionFailed => 'リアクションを送れませんでした';

  @override
  String get chatDeleteMessageFailed => 'メッセージを削除できませんでした';

  @override
  String get chatDeleteConfirmTitle => 'メッセージを削除しますか？';

  @override
  String get chatDeleteConfirmBody => '削除したメッセージは元に戻せません。';

  @override
  String get chatDelete => '削除';

  @override
  String get chatReaction => 'リアクション';

  @override
  String get chatReply => '返信';

  @override
  String get chatCreateThread => 'スレッドを作成';

  @override
  String get chatEdit => '編集';

  @override
  String get chatChooseReaction => 'リアクションを選ぶ';

  @override
  String get chatCopyText => 'テキストをコピー';

  @override
  String get chatThreadReplyHint => 'スレッドに返信…';

  @override
  String get e2eeTitle => 'エンドツーエンド暗号化';

  @override
  String get e2eeRecoveryKeySaveTitle => 'リカバリーキーを保存してください';

  @override
  String get e2eeRecoveryKeySaveBody =>
      '新しいデバイスで過去の暗号化メッセージを読むときに必要です。パスワードマネージャーなど安全な場所に保存してください。';

  @override
  String get e2eeRecoveryKeyCopied => 'コピーしました';

  @override
  String get e2eeRecoveryKeyCopy => 'コピー';

  @override
  String get e2eeSavedConfirm => '安全な場所に保存しました';

  @override
  String get e2eeUnavailableBody => '暗号化ライブラリを読み込めなかったため、暗号化ルームは利用できません。';

  @override
  String get e2eeContinue => '続ける';

  @override
  String get e2eeReadyBody => 'このデバイスは設定済みです。';

  @override
  String get e2eeNotInitializedOtherDevices =>
      'このアカウントにはまだクロス署名の鍵がありません（他のデバイスでも未設定です）。ここで鍵を作成すると、他のデバイスはあとでこのデバイスから検証できます。';

  @override
  String get e2eeNotInitializedBody =>
      'このアカウントにはまだ暗号化の鍵がありません。鍵を作成し、バックアップ用のリカバリーキーを発行します。';

  @override
  String get e2eeCreating => '作成しています…';

  @override
  String get e2eeSetupAction => '暗号化を設定する';

  @override
  String get e2eeLater => 'あとで';

  @override
  String get e2eeNeedsRestoreWithSsss =>
      'このデバイスで暗号化メッセージを読むには、他のデバイスで検証するか、リカバリーキーを入力してください。';

  @override
  String get e2eeNeedsRestoreOtherDevice =>
      'このデバイスで暗号化メッセージを読むには、ログイン済みの他のデバイスで検証してください。';

  @override
  String get e2eeVerifyWithOtherDevice => '他のデバイスで検証';

  @override
  String get e2eeRecoveryKeyHint => 'リカバリーキー（EsT… の 48 文字）またはパスフレーズ';

  @override
  String get e2eeRestoring => '復元しています…';

  @override
  String get e2eeRestoreAction => 'リカバリーキーで復元';

  @override
  String get e2eeNoRecoveryKey => 'このアカウントにはリカバリーキーが設定されていません。';

  @override
  String get e2eeResetKey => 'キーを失くした（リセット）';

  @override
  String get e2eeResetConfirmTitle => '暗号化をリセットしますか？';

  @override
  String get e2eeResetConfirmBody =>
      '新しい鍵を作り直します。過去の暗号化メッセージは読めなくなり、他のユーザーには再検証が必要になります。';

  @override
  String get e2eeResetConfirmAction => 'リセット';

  @override
  String get e2eeRecoveryKeyRequired => 'リカバリーキーまたはパスフレーズを入力してください';

  @override
  String get e2eeEncryptionUnavailable => '暗号化が利用できません';

  @override
  String get e2eeVerifyNoLoginInfo => 'ログイン情報が取得できません';

  @override
  String get e2eeVerifyDeviceKeysFailed => 'デバイス鍵の取得に失敗しました。少し待ってからもう一度お試しください';

  @override
  String get e2eeVerifyNoOtherDevice => '検証できる他のデバイスが見つかりません';

  @override
  String get e2eeVerifyCanceledTitle => '検証を中止しました';

  @override
  String e2eeVerifyCanceledReason(String reason) {
    return '理由: $reason';
  }

  @override
  String get e2eeVerifyUnknownReason => '不明';

  @override
  String get e2eeVerifyRequestTitle => '検証のリクエスト';

  @override
  String e2eeVerifyRequestBody(String userId, String deviceId) {
    return '$userId（$deviceId）から検証を求められています。';
  }

  @override
  String get e2eeVerifyNewDevice => '新しいデバイス';

  @override
  String get e2eeVerifyReject => '拒否';

  @override
  String get e2eeVerifyAccept => '受け入れる';

  @override
  String get e2eeVerifyChooseMethodTitle => '検証方法の選択';

  @override
  String get e2eeVerifyEmojiChoiceBody => '絵文字を比べて検証します。';

  @override
  String get e2eeVerifyEmojiAction => '絵文字で検証';

  @override
  String get e2eeVerifyRecoveryKeyTitle => 'リカバリーキーの確認';

  @override
  String get e2eeVerifyRecoveryKeyBody =>
      'クロス署名鍵をロック解除するにはリカバリーキーまたはパスフレーズを入力してください。入力せずにスキップして続行することもできます。';

  @override
  String get e2eeVerifyRecoveryKeyHint => 'リカバリーキーまたはパスフレーズ';

  @override
  String get e2eeVerifySkip => 'スキップ';

  @override
  String get e2eeVerifyUnlock => 'ロック解除';

  @override
  String get e2eeVerifyEmojiTitle => '絵文字を比べてください';

  @override
  String get e2eeVerifyEmojiBody => '相手の画面に同じ絵文字が同じ順番で表示されているか確認してください。';

  @override
  String get e2eeVerifyMismatch => '一致しない';

  @override
  String get e2eeVerifyMatch => '一致する';

  @override
  String get e2eeVerifyDoneTitle => '検証しました';

  @override
  String get e2eeVerifyDoneBody => 'このデバイスは信頼済みになりました。';

  @override
  String get e2eeVerifyFailedTitle => '検証に失敗しました';

  @override
  String get e2eeVerifyFailedBody => 'もう一度やり直してください。';

  @override
  String get e2eeVerifyWaitingTitle => '相手の操作を待っています';

  @override
  String get e2eeVerifyWaitingBody => 'もう一方のデバイスで検証を受け入れてください。';

  @override
  String get e2eeVerifyWaitingStartBody => 'もう一方のデバイスが検証を開始するのを待っています。';

  @override
  String get e2eeUiaCanceled => 'キャンセルしました';

  @override
  String e2eeUiaUnsupportedStage(String stage) {
    return 'この認証方式には対応していません: $stage';
  }

  @override
  String get e2eeUiaBrowserTitle => 'ブラウザで承認してください';

  @override
  String get e2eeUiaBrowserBody =>
      'この操作にはアカウントの確認が必要です。ブラウザで開いたページで承認してから「続行」を押してください。';

  @override
  String get e2eeUiaContinue => '続行';

  @override
  String get e2eeUiaPasswordTitle => 'パスワードの確認';

  @override
  String get e2eeUiaPasswordBody => '続けるにはアカウントのパスワードを入力してください。';

  @override
  String get e2eeUiaPasswordHint => 'パスワード';

  @override
  String get voiceErrorOpenIdFailed => '通話の認証情報を取得できませんでした';

  @override
  String get voiceErrorJwtUnavailable => '通話サーバーの認証トークンを取得できませんでした';

  @override
  String get voiceErrorHomeserverUrlMissing => 'ホームサーバーの URL が設定されていません';

  @override
  String get voiceErrorInvalidResponse => '通話サーバーの応答を解釈できませんでした';

  @override
  String get voiceErrorRequestFailed => '通話サーバーへの接続に失敗しました';

  @override
  String get voiceErrorEndpointUnsupported => 'このホームサーバーは通話に対応していません';

  @override
  String voiceErrorHttp(int status) {
    return '通話サーバーがエラーを返しました (HTTP $status)';
  }

  @override
  String get voiceErrorNoTransport => '通話サーバー（LiveKit）が見つかりませんでした';

  @override
  String get voiceErrorNoAudioBackend =>
      '音声デバイスが見つかりません（PulseAudio / PipeWire またはサウンドカードが必要です）';

  @override
  String get voiceErrorNotLoggedIn => 'ログインしていません';

  @override
  String voiceErrorMembershipLost(String error) {
    return 'メンバーシップを維持できませんでした: $error';
  }

  @override
  String voiceErrorSfuDisconnected(String reason) {
    return 'SFU から切断されました（$reason）';
  }

  @override
  String get voiceSourceScreenShare => '画面共有';

  @override
  String get voiceSourceCamera => 'カメラ';

  @override
  String get voiceCameraStart => 'カメラをオン';

  @override
  String get voiceCameraStop => 'カメラをオフ';

  @override
  String get voiceCameraSwitch => 'カメラを切り替え';

  @override
  String get voiceCameraSwitchConfirmTitle => 'カメラを切り替えますか？';

  @override
  String get voiceCameraSwitchConfirmToFront => '配信中の映像がフロントカメラに切り替わります。';

  @override
  String get voiceCameraSwitchConfirmToBack => '配信中の映像がリアカメラに切り替わります。';

  @override
  String get voiceCameraSwitchConfirmAction => '切り替える';

  @override
  String get voiceCameraStartConfirmTitle => 'カメラを配信しますか？';

  @override
  String get voiceCameraStartConfirmBody => '通話中の参加者にカメラの映像が配信されます。';

  @override
  String get voiceCameraStartConfirmAction => '配信する';

  @override
  String get voiceCameraNotConnected => '通話に接続していないためカメラを配信できません';

  @override
  String get voiceCameraDisabledTooltip => '設定でカメラが無効になっています';

  @override
  String get voiceStatusConnected => '接続済み';

  @override
  String get voiceStatusReconnecting => '再接続中';

  @override
  String get voiceStatusConnecting => '接続中';

  @override
  String voiceParticipantCount(int count) {
    return '$count人';
  }

  @override
  String voiceStreamCount(int count) {
    return '配信 $count件';
  }

  @override
  String get voiceNoParticipants => '誰も参加していません';

  @override
  String voiceParticipantsActive(int count) {
    return '$count人が参加中';
  }

  @override
  String get voiceMembers => 'メンバー';

  @override
  String voiceStreamsTitle(int count) {
    return '配信中 ($count)';
  }

  @override
  String voiceParticipantsTitle(int count) {
    return '参加者 ($count)';
  }

  @override
  String voiceOthersAndParticipants(int streams, int participants) {
    return 'その他の配信 ($streams) ・ 参加者 ($participants)';
  }

  @override
  String get voiceZoomReset => 'ズームを等倍にリセット';

  @override
  String get voiceZoomHint => 'ドラッグで移動 ・ ダブルタップでリセット';

  @override
  String get voiceChatTooltip => 'この通話ルームのチャット';

  @override
  String get voiceChatSidePaneClose => 'チャットサイドペインを閉じる';

  @override
  String get voiceChatSidePaneOpen => 'チャットサイドペインを開く';

  @override
  String get voiceEmptyTitle => 'まだ誰も通話していません';

  @override
  String get voiceEmptyBody => '参加すると、Element Call / Element X からも同じ通話に入れます。';

  @override
  String get voiceJoinCall => '通話に参加';

  @override
  String get voiceMoveToCall => 'この通話に移動';

  @override
  String get voiceMute => 'ミュート';

  @override
  String get voiceUnmute => 'ミュート解除';

  @override
  String get voiceDeafen => 'スピーカーミュート';

  @override
  String get voiceUndeafen => 'スピーカーミュート解除';

  @override
  String get voiceSettings => '音声設定';

  @override
  String get voiceDisconnect => '切断';

  @override
  String get voicePttSending => '送信中…';

  @override
  String get voicePttHoldToTalk => '長押しで話す (Push-to-Talk)';

  @override
  String get voiceBackToChat => 'チャットに戻る';

  @override
  String voiceSelfName(String name) {
    return '$name (自分)';
  }

  @override
  String get voicePoorConnection => '接続品質が低下しています';

  @override
  String voiceUserVolume(String name) {
    return '$name — ユーザー音量';
  }

  @override
  String get voiceReset100 => '100% にリセット';

  @override
  String get voiceLocalMute => 'ローカルミュート（自分だけ消音）';

  @override
  String get voiceNoiseRemoval => 'ノイズ除去（RNNoise）';

  @override
  String get voiceStreamWatch => '視聴する';

  @override
  String get voiceStreamMinimize => '最小化';

  @override
  String get voiceStreamRestore => '通常表示に戻す';

  @override
  String get voiceStreamStopWatching => '視聴を終了';

  @override
  String get voiceStreamAudioUnmute => '配信音声のミュートを解除';

  @override
  String get voiceStreamAudioMute => 'この配信の音声だけミュート';

  @override
  String get voiceExitFullscreen => 'フルスクリーンを終了';

  @override
  String get voiceEnterFullscreen => 'フルスクリーンで表示';

  @override
  String voiceStreamVolume(String name) {
    return '$name — 配信音量';
  }

  @override
  String get voiceNoStreamAudio =>
      'この配信には独立した音声トラックがありません（マイク音声は参加者タイルから調整できます）。';

  @override
  String get voiceFullscreen => 'フルスクリーン';

  @override
  String get voiceSettingsDescription =>
      '入出力デバイス ・ VAD 入力感度 ・ Push-to-Talk ・ ノイズ抑制・入力ゲイン';

  @override
  String get voiceDefaultDevice => '既定のデバイス';

  @override
  String get voiceInputDevice => '入力デバイス（マイク）';

  @override
  String get voiceOutputDevice => '出力デバイス（スピーカー）';

  @override
  String get voiceInputMode => '入力モード';

  @override
  String get voiceInputSensitivityPrefix => '入力感度（';

  @override
  String get voiceVadThresholdLabel => 'VAD ゲートしきい値';

  @override
  String get voiceInputSensitivitySuffix => ' / ヒステリシス 300ms）';

  @override
  String get voiceVadBelowThreshold =>
      'しきい値未満は送信しません（バーの色: ライム = 送信 / 黄 → 赤 = 大きすぎ）';

  @override
  String get voiceNoiseSuppression => 'ノイズ抑制';

  @override
  String get voiceRnnoiseNote =>
      '※ マイク入力直後に RNNoise（48kHz / 10ms）を適用します（ヘッドセット推奨 ・ WebRTC AEC 無効）';

  @override
  String get voiceRnnoiseWithAecNote =>
      '※ マイク入力に RNNoise（48kHz / 10ms）を適用します（WebRTC AEC と併用可）';

  @override
  String get voiceEchoCancellation => 'エコー抑制';

  @override
  String get voiceRnnoiseGainDisablesAec => 'RNNoise / 入力ゲイン使用時は無効';

  @override
  String get voiceWebrtcAec => 'WebRTC AEC';

  @override
  String get voiceAutoGain => '自動ゲイン';

  @override
  String get voiceWebrtcAgc => 'WebRTC AGC';

  @override
  String get voiceOtherUsersNoiseDefault => '他ユーザーのノイズ除去（既定）';

  @override
  String get voiceOtherUsersNoiseDefaultSub => 'RNNoise（通話中の右クリックでユーザーごとに変更可）';

  @override
  String get voiceJoinInitialState => '通話参加時の初期状態';

  @override
  String get voiceJoinSpeakerMuted => 'スピーカーミュート（マイクもミュート）';

  @override
  String get voiceJoinMicMuted => 'マイクミュート';

  @override
  String get voiceJoinNone => 'ミュートなし';

  @override
  String get voiceInputModeVad => '音声検出 (VAD)';

  @override
  String get voiceInputModePtt => 'プッシュトゥトーク (PTT)';

  @override
  String get voiceRnnoiseNotSupported => 'このプラットフォームでは RNNoise に対応していません';

  @override
  String get voiceOff => 'オフ';

  @override
  String get voiceNoiseSuppressionWebrtc => 'ノイズ抑制 (WebRTC)';

  @override
  String get voiceMicGain => 'マイク入力ゲイン';

  @override
  String get voiceSoundEffectVolume => '効果音の音量';

  @override
  String get voiceResetGain => '0.0 dB にリセット';

  @override
  String get voiceMicGainUnsupported =>
      '※ マイク入力ゲインは現在 Linux / Windows のみ対応しています';

  @override
  String get voiceCameraSettingsTitle => 'カメラ設定';

  @override
  String get voiceCameraSettingsDescription => 'カメラ配信に使用するカメラと画質を設定します。';

  @override
  String get voiceCameraBackTitle => 'リアカメラ';

  @override
  String get voiceCameraBackSub => '背面カメラでの配信を有効にする';

  @override
  String get voiceCameraFrontTitle => 'フロントカメラ';

  @override
  String get voiceCameraFrontSub => '前面カメラでの配信を有効にする';

  @override
  String get voiceCameraDefaultFacingTitle => '初期カメラの向き';

  @override
  String get voiceCameraFacingBack => 'リア';

  @override
  String get voiceCameraFacingFront => 'フロント';

  @override
  String get voiceCameraAllDisabledHint => 'すべてのカメラが無効のため配信できません';

  @override
  String get voiceCameraQualitySectionTitle => '配信画質';

  @override
  String get voiceCameraNetworkWifi => 'Wi-Fi（有線を含む）';

  @override
  String get voiceCameraNetworkMobile => 'モバイル回線';

  @override
  String get voiceCameraResolutionTitle => '解像度';

  @override
  String get voiceCameraResolution480 => '480p';

  @override
  String get voiceCameraResolution720 => '720p';

  @override
  String get voiceCameraResolution1080 => '1080p';

  @override
  String get voiceCameraBitrateTitle => 'ビットレート';

  @override
  String voiceCameraBitrateValue(int value) {
    return '$value kbps';
  }

  @override
  String get voiceCameraWifiHint => 'Wi-Fi（有線を含む）接続時の配信に適用されます';

  @override
  String get voiceCameraMobileHint => 'モバイル回線（4G / 5G 等）での配信に適用されます';

  @override
  String get voiceCameraQualityApplyNote =>
      '接続中の回線（Wi-Fi / モバイル）に応じて自動切替され、ビットレートは配信中も即時反映されます。解像度の変更は次回カメラ開始時から有効になります。';

  @override
  String get voiceCameraQualityApplyNoteWifiOnly =>
      'ビットレートは配信中も即時反映されます。解像度の変更は次回カメラ開始時から有効になります。';

  @override
  String get voiceCameraBackgroundNote => 'バックグラウンド遷移時はカメラを自動停止し、音声通話のみ継続します。';

  @override
  String get voiceErrorCameraDisabled => '設定でカメラが無効になっています';

  @override
  String get voiceErrorCameraPermissionDenied => 'カメラの権限が許可されていません';

  @override
  String get voiceErrorCameraUnavailable => '利用可能なカメラが見つかりません';

  @override
  String get voiceErrorCameraPublishFailed => 'カメラ配信の開始に失敗しました';

  @override
  String get voiceErrorCameraSwitchFailed => 'カメラの切り替えに失敗しました';

  @override
  String get voiceErrorScreenShareCancelled => '画面共有がキャンセルされました';

  @override
  String get voiceErrorScreenSharePermissionDenied => '画面共有の権限が許可されていません';

  @override
  String get voiceErrorScreenShareSourceNotFound => '共有する画面が見つかりません';

  @override
  String get voiceErrorScreenShareUnavailable => '画面共有を開始できません';

  @override
  String get voiceErrorScreenSharePublishFailed => '画面共有の配信に失敗しました';

  @override
  String get voiceErrorScreenShareCodecUnsupported =>
      '配信サーバーがその映像コーデックを許可していないため、そのまま配信できませんでした';

  @override
  String get voiceErrorScreenSharePeerDisconnected => 'OBS の配信が終わりました';

  @override
  String get voiceScreenSharePickerTitle => '画面を共有';

  @override
  String get voiceScreenShareStart => '画面共有を開始';

  @override
  String get voiceScreenShareStop => '画面共有を停止';

  @override
  String voiceScreenShareStopWithSource(String source) {
    return '画面共有を停止（$source）';
  }

  @override
  String get voiceScreenShareNotConnected => '通話に接続していないため画面共有を開始できません';

  @override
  String get voiceScreenShareSettingsTitle => '画面共有設定';

  @override
  String get voiceScreenShareSettingsDescription => '共有する画面の解像度や画質を設定します';

  @override
  String get voiceScreenShareTabScreens => '画面';

  @override
  String get voiceScreenShareTabWindows => 'ウィンドウ';

  @override
  String get voiceScreenShareReload => 'キャプチャ元を再読み込み';

  @override
  String get voiceScreenShareEmptyScreens => '共有できる画面が見つかりません';

  @override
  String get voiceScreenShareEmptyWindows => '共有できるウィンドウが見つかりません';

  @override
  String get voiceScreenShareNativePickerHint =>
      '「共有する画面を選択」を押してシステムのダイアログから画面やウィンドウを選んでください';

  @override
  String get voiceScreenShareSelectNativeAction => '共有する画面を選択';

  @override
  String get voiceScreenShareReselectNativeAction => '画面を選び直す';

  @override
  String get voiceScreenShareNativeSelected => '共有する画面を選択済みです';

  @override
  String get voiceScreenShareSourcesError => '共有できる画面を取得できません';

  @override
  String get voiceScreenShareStartAction => '共有を開始';

  @override
  String get voiceScreenShareRetry => '再試行';

  @override
  String get voiceScreenShareQuickSettingsTitle => '開始前の設定';

  @override
  String get voiceScreenShareResolutionTitle => '解像度';

  @override
  String get voiceScreenShareResolutionSource => '元の解像度';

  @override
  String get voiceScreenShareResolution720 => '720p';

  @override
  String get voiceScreenShareResolution1080 => '1080p';

  @override
  String get voiceScreenShareResolution1440 => '1440p';

  @override
  String get voiceScreenShareResolution480 => '480p';

  @override
  String get voiceScreenShareResolution2160 => '2160p（4K）';

  @override
  String get voiceScreenShareFpsTitle => 'フレームレート';

  @override
  String voiceScreenShareFpsValue(int value) {
    return '$value fps';
  }

  @override
  String get voiceScreenShareBitrateTitle => 'ビットレート';

  @override
  String voiceScreenShareBitrateValue(int value) {
    return '$value kbps';
  }

  @override
  String get voiceScreenShareBitrateAutoAction => 'おまかせ';

  @override
  String voiceScreenShareBitrateAutoTooltip(int value) {
    return '解像度・フレームレート・コーデックに合わせた推奨値（$value kbps）に設定します';
  }

  @override
  String get voiceScreenShareAudioTitle => 'システム音声を共有';

  @override
  String get voiceScreenShareAudioSub => 'PC で再生している音も一緒に配信します';

  @override
  String get voiceScreenShareCursorTitle => 'カーソルを表示';

  @override
  String get voiceScreenShareCursorSub => '共有映像にマウスカーソルを含めます';

  @override
  String get voiceScreenShareApplyNote =>
      '解像度・システム音声・カーソル・コーデックとフレームレートの引き上げは次回の共有開始時、ビットレートとフレームレートの引き下げは配信中にも反映されます';

  @override
  String get voiceScreenShareCodecTitle => 'コーデック';

  @override
  String get voiceScreenShareCodecNote =>
      'どれも CPU でエンコードします。VP9 は同じビットレートでも VP8 よりきれいになりやすい代わりに、CPU の負荷が上がります。サーバーが対応していないコーデックは自動で別のコーデックに切り替わります';

  @override
  String get voiceWhipTab => 'OBS (WHIP)';

  @override
  String get voiceWhipIdle => 'OBS の配信開始を待っています';

  @override
  String get voiceWhipConnecting => 'OBS に接続しています';

  @override
  String get voiceWhipConnected => '接続済み。最初のキーフレームを待機中です';

  @override
  String get voiceWhipStreaming => 'OBS から映像を受信中';

  @override
  String get voiceWhipStatResolution => '解像度';

  @override
  String get voiceWhipStatFrames => '受信フレーム';

  @override
  String get voiceWhipStatKeyFrames => 'キーフレーム';

  @override
  String get voiceWhipStatCodec => 'コーデック';

  @override
  String get voiceWhipStatAudio => '音声';

  @override
  String get voiceWhipStatSendCodec => '配信コーデック';

  @override
  String get voiceWhipStatSendEncoder => '配信エンコーダー';

  @override
  String get voiceWhipStatSendFrames => '送信フレーム';

  @override
  String get voiceWhipStatSendFps => '配信 FPS';

  @override
  String get voiceWhipStatSendGap => '未送信フレーム';

  @override
  String get voiceWhipStatSendPli => 'PLI 受信';

  @override
  String get voiceWhipStatSendFir => 'FIR 受信';

  @override
  String get voiceWhipStatSendNack => 'NACK 受信';

  @override
  String get voiceWhipStatSendRetx => '再送パケット';

  @override
  String get voiceWhipStatSendHugeFrames => '超大型フレーム';

  @override
  String get voiceWhipStatSendTargetBitrate => '目標ビットレート';

  @override
  String get voiceWhipSendStatsMissing => '配信側の統計が読めません (共有が開始されていないか、停止中です)';

  @override
  String get voiceWhipAudioYes => 'あり';

  @override
  String get voiceWhipAudioNo => 'なし';

  @override
  String get voiceWhipNoAudioNote =>
      '音声なしで共有します（OBS が音声を送っていないか、音声のリレーを作れませんでした）';

  @override
  String get voiceWhipRequestKeyFrame => 'キーフレームを要求';

  @override
  String voiceWhipDroppedWarning(int dropped) {
    return 'リレーで $dropped フレームが破棄されています';
  }

  @override
  String get voiceWhipEndedStopped => 'OBS 入力を終了しました';

  @override
  String get voiceWhipEndedConnectionFailed => 'OBS との接続が切れました';

  @override
  String get voiceWhipEndedAudioFailed => 'OBS の音声を中継できませんでした。音声なしで共有します';

  @override
  String get voiceWhipEndedSetupFailed => 'OBS とのセッション確立に失敗しました';

  @override
  String voiceWhipErrorPortInUse(int port) {
    return 'ポート $port はすでに使われています';
  }

  @override
  String get voiceWhipSettingsTitle => 'OBS 入力 (WHIP)';

  @override
  String get voiceWhipSettingsDescription =>
      'OBS の WHIP 配信を受け取り、再エンコードせずに画面共有として中継します';

  @override
  String get voiceWhipUrlTitle => 'WHIP URL';

  @override
  String get voiceWhipTokenTitle => 'ベアラートークン';

  @override
  String get voiceWhipTokenRegenerate => 'トークンを作り直す';

  @override
  String get voiceWhipTokenRegenerateNote => '作り直したあとは OBS 側にも貼り直しが必要です';

  @override
  String get voiceWhipTokenCopied => 'トークンをコピーしました';

  @override
  String get voiceWhipPortTitle => 'ポート';

  @override
  String get voiceWhipPortSave => 'ポートを保存';

  @override
  String get voiceWhipAllowRemote => '他のPCからの接続を受け入れる';

  @override
  String voiceWhipListening(String host, int port) {
    return '$host:$port で待ち受けています';
  }

  @override
  String get voiceWhipNotListening =>
      'WHIP サーバーは待機していません。通話中に OBS (WHIP) タブを開いている間だけ待ち受けます';

  @override
  String get voiceWhipRecommendedTitle => 'OBS の推奨設定';

  @override
  String get voiceWhipRecommendedBody =>
      '配信サービス: WHIP / 映像: H.264 か AV1 (CBR、キーフレーム間隔 1〜2 秒、ビットレートとフレームレートは OBS に準拠) / 音声: Opus';

  @override
  String get voiceWhipPreviewTitle => 'OBS 入力のプレビュー';

  @override
  String get voiceWhipPreviewSub =>
      'OBS の配信開始待ちと共有中の自分のタイルで受信映像を表示します。表示中はデコードするため CPU を使います';

  @override
  String get voiceWhipPreviewOff => 'プレビューは設定でオフになっています';

  @override
  String get voiceWhipPreviewWaiting => 'OBS の配信を待っています';

  @override
  String get voiceWhipPreviewStarting => '最初のフレームを待機中';

  @override
  String get voiceWhipPreviewFailed => 'プレビューを開始できませんでした';

  @override
  String get voiceWhipStatsTitle => '統計';

  @override
  String get voiceWhipStatsDescription => 'WHIP セッション中は受信と配信のカウンタを定期的に読み直します';

  @override
  String get voiceWhipNoStats => '統計はまだありません';

  @override
  String get voicePttShortcut => 'PTT ショートカット';

  @override
  String get voicePttPressKey => 'キーを押してください…';

  @override
  String get voicePttAndroidNote => '※ Android では通話画面の PTT ボタンを使います';

  @override
  String get voicePttWaylandNote => '※ Wayland ではアプリにフォーカスがあるときのみ動作します';

  @override
  String get voicePttGlobalNote => '※ 他のアプリを使っていても動作します（グローバルホットキー）';

  @override
  String trayTooltipInCall(String appName, String roomName) {
    return '$appName — 通話中: $roomName';
  }

  @override
  String trayShowApp(String appName) {
    return '$appName を表示';
  }

  @override
  String trayInCall(String roomName) {
    return '通話中: $roomName';
  }

  @override
  String get trayMuteMic => 'マイクをミュート';

  @override
  String get trayDisconnect => '通話を切断';

  @override
  String get trayQuit => '終了';

  @override
  String get notificationLinuxOpenAction => '開く';

  @override
  String get notificationEncryptedBody => '暗号化されたメッセージ';

  @override
  String get notificationChannelDirect => 'ダイレクトメッセージ';

  @override
  String get notificationChannelMessages => 'メッセージ';

  @override
  String notificationGroupTitle(String sender, String roomName) {
    return '$sender（#$roomName）';
  }

  @override
  String get callNotificationTitle => '通話中';

  @override
  String get callNotificationChannelName => '通話';

  @override
  String get callNotificationChannelDescription => '通話中に表示されます';

  @override
  String get callNotificationUnmute => 'ミュート解除';

  @override
  String get callNotificationMute => 'ミュート';

  @override
  String get callNotificationDisconnect => '切断';

  @override
  String callNotificationRoom(String roomName) {
    return '#$roomName';
  }

  @override
  String callNotificationRoomMuted(String roomName) {
    return '#$roomName（ミュート中）';
  }

  @override
  String chatVoiceChatJoined(String who) {
    return '$who がボイスチャットに参加しました';
  }

  @override
  String chatVoiceChatLeft(String who) {
    return '$who がボイスチャットから退出しました';
  }

  @override
  String chatCallJoined(String who) {
    return '$who が通話に参加しました';
  }

  @override
  String chatCallLeft(String who) {
    return '$who が通話から退出しました';
  }

  @override
  String get voiceSettingsBackgroundCallTitle => 'バックグラウンド・スリープ中の通話';

  @override
  String get voiceSettingsBatteryExempt => 'バッテリーの最適化は除外されています（スリープ中も通話が安定します）';

  @override
  String get voiceSettingsBatteryNotExempt =>
      'バッテリーの最適化が有効です。長時間のスリープ中に通話が切れる場合は「制限なし」に設定してください';

  @override
  String get voiceSettingsBatteryChecking => '確認中…';

  @override
  String get voiceSettingsOpenBatterySettings => 'バッテリー設定を開く';

  @override
  String get updateBuildDev => '開発ビルド';

  @override
  String updateBuildNumber(int number) {
    return 'ビルド $number';
  }

  @override
  String updateBuildNumberWithSha(int number, String sha) {
    return 'ビルド $number（$sha）';
  }

  @override
  String updateBannerAvailable(int buildNumber) {
    return '新しい Nightly ビルドがあります: $buildNumber';
  }

  @override
  String get updateBannerOpenCompact => '開く';

  @override
  String get updateOpenDownloadPage => 'ダウンロードページを開く';

  @override
  String get updateBannerDismissTooltip => 'このビルドの通知を閉じる';

  @override
  String get settingsUpdateDescription =>
      'GitHub Releases の Nightly ビルドを確かめて、新しければ知らせます';

  @override
  String get settingsUpdateStatusDevBuild => 'Nightly ビルドではないため、新しいビルドは確かめません。';

  @override
  String get settingsUpdateStatusDisabled => '新しいビルドを確かめない設定になっています。';

  @override
  String get settingsUpdateStatusChecking => '確かめています…';

  @override
  String settingsUpdateStatusFailed(String error) {
    return '確かめられませんでした: $error';
  }

  @override
  String get settingsUpdateStatusUnchecked => 'まだ確かめていません。';

  @override
  String settingsUpdateStatusAvailable(int buildNumber, String sha) {
    return '新しい Nightly ビルドがあります: $buildNumber（$sha）';
  }

  @override
  String get settingsUpdateStatusUpToDate => '最新のビルドです。';

  @override
  String get settingsUpdateCheckNow => '今すぐ確認';

  @override
  String get updateErrorRateLimited => 'GitHub の利用制限に達しました。しばらくしてから確かめてください';

  @override
  String updateErrorHttp(int statusCode) {
    return 'GitHub から応答がありません（HTTP $statusCode）';
  }

  @override
  String get updateErrorInvalidManifest => 'Nightly の情報を読めません';

  @override
  String get updateErrorConnectionFailed => 'GitHub に接続できません';

  @override
  String get settingsThemeModeTitle => '外観モード';

  @override
  String get settingsThemeModeSystem => 'システムに従う';

  @override
  String get settingsThemeModeLight => 'ライト';

  @override
  String get settingsThemeModeDark => 'ダーク';

  @override
  String get settingsThemeColorTitle => 'カラーテーマ';

  @override
  String get settingsThemeBuiltinGreen => 'グリーン';

  @override
  String get settingsThemeBuiltinPink => 'ピンク';

  @override
  String get settingsThemeBuiltinBlue => 'ブルー';

  @override
  String get settingsThemeBuiltinOrange => 'オレンジ';

  @override
  String get settingsThemeBuiltinPurple => 'パープル';

  @override
  String get settingsThemeBuiltinGray => 'グレー';

  @override
  String get settingsThemeCustomTitle => 'カスタムテーマ';

  @override
  String get settingsThemeCustomEmpty => 'カスタムテーマはまだありません。';

  @override
  String get settingsThemeCustomMeta => 'ダーク / ライト ・ カスタム';

  @override
  String get settingsThemeCustomNote => 'カスタムテーマは JSON ファイルとして書き出し・読み込みできます。';

  @override
  String get settingsThemeCreate => '新規作成';

  @override
  String get settingsThemeImport => 'ファイルから読み込む';

  @override
  String get settingsThemeEdit => '編集';

  @override
  String get settingsThemeExport => '書き出す';

  @override
  String get settingsThemeDuplicate => '複製';

  @override
  String get settingsThemeDelete => '削除';

  @override
  String get settingsThemeDeleteConfirmTitle => 'テーマを削除しますか？';

  @override
  String settingsThemeDeleteConfirmBody(String name) {
    return '「$name」を削除します。この操作は取り消せません。';
  }

  @override
  String settingsThemeCopyName(String name) {
    return '$nameのコピー';
  }

  @override
  String get settingsThemeEditorTitleNew => 'テーマを新規作成';

  @override
  String get settingsThemeEditorTitleEdit => 'テーマを編集';

  @override
  String get settingsThemeEditorUntitled => '新しいテーマ';

  @override
  String get settingsThemeEditorNameLabel => 'テーマ名';

  @override
  String settingsThemeEditorId(String id) {
    return 'ID: $id';
  }

  @override
  String get settingsThemeEditorMainColorsTitle => '主要カラー';

  @override
  String get settingsThemeEditorMainColorsHint => '色をタップして編集';

  @override
  String get settingsThemeEditorDetailsOpen => '詳細設定を開く';

  @override
  String get settingsThemeEditorDetailsClose => '詳細設定を閉じる';

  @override
  String get settingsThemeEditorDetailsTitle => '詳細カラー（28 トークン）';

  @override
  String get settingsThemeEditorSaveNote => '保存するとダーク・ライト両方のパレットが保存されます。';

  @override
  String get settingsThemeEditorNameInvalid => 'テーマ名は 1〜40 文字で入力してください';

  @override
  String settingsThemeEditorPreviewTitle(String name, String mode) {
    return 'ライブプレビュー（$name・$mode）';
  }

  @override
  String get settingsThemeEditorPreviewRoomGeneral => '一般';

  @override
  String get settingsThemeEditorPreviewRoomRandom => '雑談';

  @override
  String get settingsThemeEditorPreviewRoomNotice => 'お知らせ';

  @override
  String get settingsThemeEditorPreviewRoomVoice => 'ボイス';

  @override
  String get settingsThemeEditorPreviewUser => 'ユーザー';

  @override
  String get settingsThemeEditorPreviewMessage => 'こんにちは、サンプルメッセージです';

  @override
  String get settingsThemeEditorPreviewInput => 'メッセージを送信';

  @override
  String get settingsThemeEditorPreviewButton => '送信';

  @override
  String get settingsThemeTokenBackground => '背景';

  @override
  String get settingsThemeTokenBase => '下地';

  @override
  String get settingsThemeTokenCard => 'カード';

  @override
  String get settingsThemeTokenCardRaised => 'カード内パネル';

  @override
  String get settingsThemeTokenInput => '入力欄';

  @override
  String get settingsThemeTokenHover => 'ホバー';

  @override
  String get settingsThemeTokenBorder => '境界線';

  @override
  String get settingsThemeTokenBorderStrong => '強い境界線';

  @override
  String get settingsThemeTokenTextStrong => '強調テキスト';

  @override
  String get settingsThemeTokenText => 'テキスト';

  @override
  String get settingsThemeTokenTextSoft => 'ソフトテキスト';

  @override
  String get settingsThemeTokenTextMuted => '補助テキスト';

  @override
  String get settingsThemeTokenTextDim => '淡いテキスト';

  @override
  String get settingsThemeTokenAccent => 'アクセント';

  @override
  String get settingsThemeTokenAccentBright => '明るいアクセント';

  @override
  String get settingsThemeTokenAccentGradientEnd => 'グラデーション終端';

  @override
  String get settingsThemeTokenAccentText => 'アクセント文字';

  @override
  String get settingsThemeTokenAccentCode => 'コード文字';

  @override
  String get settingsThemeTokenAccentSurface => 'アクセント面';

  @override
  String get settingsThemeTokenAccentSurfaceDeep => 'アクセント面（濃）';

  @override
  String get settingsThemeTokenOnAccent => 'アクセント上の文字';

  @override
  String get settingsThemeTokenDanger => '危険';

  @override
  String get settingsThemeTokenDangerSurface => '危険の面';

  @override
  String get settingsThemeTokenWarning => '警告';

  @override
  String get settingsThemeTokenInfo => '情報';

  @override
  String get settingsThemeTokenOnline => 'オンライン';

  @override
  String get settingsThemeTokenIdle => '離席';

  @override
  String get settingsThemeTokenShadow => '影';

  @override
  String get settingsThemeTokenGroupSurfaces => '面';

  @override
  String get settingsThemeTokenGroupText => 'テキスト';

  @override
  String get settingsThemeTokenGroupAccent => 'アクセント';

  @override
  String get settingsThemeTokenGroupStatus => 'ステータス';

  @override
  String get settingsThemeTokenGroupEffect => '効果';

  @override
  String settingsThemePickerTitle(String label) {
    return '$labelを選択';
  }

  @override
  String get settingsThemePickerPresets => 'プリセット';

  @override
  String settingsThemePickerContrast(String ratio) {
    return 'コントラスト: $ratio:1';
  }

  @override
  String get settingsThemeContrastTitle => 'コントラスト';

  @override
  String get settingsThemeContrastBodyCard => '本文 / カード';

  @override
  String get settingsThemeContrastAccentTextCard => 'アクセント文字 / カード';

  @override
  String get settingsThemeContrastAccentTextSurface => 'アクセント文字 / アクセント面';

  @override
  String get settingsThemeContrastOnAccent => 'アクセント上の文字 / 明るいアクセント';

  @override
  String get settingsThemeContrastGood => '良好';

  @override
  String get settingsThemeContrastLow => '不足';

  @override
  String settingsThemeContrastLowDetail(String ratio) {
    return 'コントラスト不足 ($ratio:1)';
  }

  @override
  String get settingsThemeEditorExport => 'ファイルに書き出す';

  @override
  String get settingsThemeEditorPreviewRoomLounge => 'ラウンジ';

  @override
  String get settingsThemeExportDialogTitle => 'テーマを書き出す';

  @override
  String settingsThemeExportSuccess(String fileName) {
    return '$fileName を書き出しました';
  }

  @override
  String settingsThemeExportFailed(String error) {
    return '書き出しに失敗しました: $error';
  }

  @override
  String get settingsThemeImportDialogTitle => 'テーマファイルを読み込む';

  @override
  String settingsThemeImportSuccess(String name) {
    return '「$name」を読み込みました';
  }

  @override
  String settingsThemeImportFailed(String error) {
    return '読み込みに失敗しました: $error';
  }

  @override
  String get settingsThemeErrorReadFailed => 'ファイルを読み込めませんでした';

  @override
  String get settingsThemeErrorInvalidJson => 'JSON ファイルとして読み込めませんでした';

  @override
  String get settingsThemeErrorSchema => 'テーマファイルの形式（schema）が一致しません';

  @override
  String get settingsThemeErrorVersion => '対応していないテーマファイルのバージョンです';

  @override
  String get settingsThemeErrorMissingToken => 'テーマの色設定が不足しています';

  @override
  String get settingsThemeErrorInvalidColor =>
      '色の形式が正しくありません（#RRGGBB または #AARRGGBB）';

  @override
  String get settingsThemeErrorInvalidName => 'テーマ名が正しくありません（1〜40 文字）';

  @override
  String get settingsThemeErrorInvalidId => 'テーマ ID が正しくありません';

  @override
  String get settingsThemeErrorInvalidStructure => 'テーマファイルの構造が正しくありません';

  @override
  String get settingsThemeErrorWriteFailed => 'ファイルを書き出せませんでした';

  @override
  String get settingsThemeErrorSaveFailed => 'テーマ設定を保存できませんでした';

  @override
  String get settingsThemeEditorPreviewMessage2 => 'ここにメッセージが表示されます';
}
