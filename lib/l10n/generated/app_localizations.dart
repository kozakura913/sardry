import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ja.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('ja')];

  /// No description provided for @appSyncing.
  ///
  /// In ja, this message translates to:
  /// **'同期しています…'**
  String get appSyncing;

  /// No description provided for @commonCancel.
  ///
  /// In ja, this message translates to:
  /// **'キャンセル'**
  String get commonCancel;

  /// No description provided for @commonSave.
  ///
  /// In ja, this message translates to:
  /// **'保存'**
  String get commonSave;

  /// No description provided for @commonClose.
  ///
  /// In ja, this message translates to:
  /// **'閉じる'**
  String get commonClose;

  /// No description provided for @commonDone.
  ///
  /// In ja, this message translates to:
  /// **'完了'**
  String get commonDone;

  /// No description provided for @sendKeyEnterLabel.
  ///
  /// In ja, this message translates to:
  /// **'Enter で送信'**
  String get sendKeyEnterLabel;

  /// No description provided for @sendKeyEnterDescription.
  ///
  /// In ja, this message translates to:
  /// **'Enter で送信、Shift+Enter で改行（既定）'**
  String get sendKeyEnterDescription;

  /// No description provided for @sendKeyCtrlEnterLabel.
  ///
  /// In ja, this message translates to:
  /// **'Ctrl+Enter で送信'**
  String get sendKeyCtrlEnterLabel;

  /// No description provided for @sendKeyCtrlEnterDescription.
  ///
  /// In ja, this message translates to:
  /// **'Ctrl+Enter（macOS では Cmd+Enter）で送信、Enter で改行'**
  String get sendKeyCtrlEnterDescription;

  /// No description provided for @sendKeyShiftEnterLabel.
  ///
  /// In ja, this message translates to:
  /// **'Shift+Enter で送信'**
  String get sendKeyShiftEnterLabel;

  /// No description provided for @sendKeyShiftEnterDescription.
  ///
  /// In ja, this message translates to:
  /// **'Shift+Enter で送信、Enter で改行'**
  String get sendKeyShiftEnterDescription;

  /// No description provided for @settingsTitle.
  ///
  /// In ja, this message translates to:
  /// **'設定'**
  String get settingsTitle;

  /// No description provided for @settingsSectionGeneral.
  ///
  /// In ja, this message translates to:
  /// **'一般'**
  String get settingsSectionGeneral;

  /// No description provided for @settingsSectionTheme.
  ///
  /// In ja, this message translates to:
  /// **'外観'**
  String get settingsSectionTheme;

  /// No description provided for @settingsSectionAccount.
  ///
  /// In ja, this message translates to:
  /// **'アカウント'**
  String get settingsSectionAccount;

  /// No description provided for @settingsSectionSecurity.
  ///
  /// In ja, this message translates to:
  /// **'暗号化とデバイス'**
  String get settingsSectionSecurity;

  /// No description provided for @settingsSectionChat.
  ///
  /// In ja, this message translates to:
  /// **'チャット'**
  String get settingsSectionChat;

  /// No description provided for @settingsSectionLanguage.
  ///
  /// In ja, this message translates to:
  /// **'言語'**
  String get settingsSectionLanguage;

  /// No description provided for @settingsSectionVoice.
  ///
  /// In ja, this message translates to:
  /// **'音声'**
  String get settingsSectionVoice;

  /// No description provided for @settingsSectionCamera.
  ///
  /// In ja, this message translates to:
  /// **'カメラ'**
  String get settingsSectionCamera;

  /// No description provided for @settingsSectionScreenShare.
  ///
  /// In ja, this message translates to:
  /// **'画面共有'**
  String get settingsSectionScreenShare;

  /// No description provided for @settingsSectionNotifications.
  ///
  /// In ja, this message translates to:
  /// **'通知'**
  String get settingsSectionNotifications;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In ja, this message translates to:
  /// **'このアプリについて'**
  String get settingsSectionAbout;

  /// No description provided for @settingsLogoutConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'ログアウトしますか？'**
  String get settingsLogoutConfirmTitle;

  /// No description provided for @settingsLogoutConfirmBody.
  ///
  /// In ja, this message translates to:
  /// **'リカバリーキーを保存していない場合、暗号化されたメッセージが読めなくなることがあります。'**
  String get settingsLogoutConfirmBody;

  /// No description provided for @settingsLogoutAction.
  ///
  /// In ja, this message translates to:
  /// **'ログアウト'**
  String get settingsLogoutAction;

  /// ログアウト処理が例外で失敗したときのスナックバー
  ///
  /// In ja, this message translates to:
  /// **'ログアウトできませんでした: {error}'**
  String settingsLogoutFailed(String error);

  /// アカウント情報に表示するデバイス名とデバイス ID
  ///
  /// In ja, this message translates to:
  /// **'デバイス: {deviceName} ({deviceId})'**
  String settingsAccountDevice(String deviceName, String deviceId);

  /// No description provided for @settingsAccountDisplayName.
  ///
  /// In ja, this message translates to:
  /// **'表示名'**
  String get settingsAccountDisplayName;

  /// No description provided for @settingsAccountDisplayNameChanged.
  ///
  /// In ja, this message translates to:
  /// **'変更しました'**
  String get settingsAccountDisplayNameChanged;

  /// No description provided for @settingsAccountDisplayNameChangeFailed.
  ///
  /// In ja, this message translates to:
  /// **'表示名を変更できませんでした'**
  String get settingsAccountDisplayNameChangeFailed;

  /// No description provided for @settingsSecurityReadyWithBackup.
  ///
  /// In ja, this message translates to:
  /// **'このデバイスは検証済みで、鍵のバックアップが有効です'**
  String get settingsSecurityReadyWithBackup;

  /// No description provided for @settingsSecurityReadyNoBackup.
  ///
  /// In ja, this message translates to:
  /// **'このデバイスは検証済みです（鍵のバックアップは未設定）'**
  String get settingsSecurityReadyNoBackup;

  /// No description provided for @settingsSecurityUnverified.
  ///
  /// In ja, this message translates to:
  /// **'このデバイスは未検証です'**
  String get settingsSecurityUnverified;

  /// No description provided for @settingsSecurityNotInitialized.
  ///
  /// In ja, this message translates to:
  /// **'暗号化の鍵がまだ設定されていません'**
  String get settingsSecurityNotInitialized;

  /// No description provided for @settingsSecurityUnavailable.
  ///
  /// In ja, this message translates to:
  /// **'暗号化ライブラリを読み込めません'**
  String get settingsSecurityUnavailable;

  /// No description provided for @settingsSecurityChecking.
  ///
  /// In ja, this message translates to:
  /// **'確認しています…'**
  String get settingsSecurityChecking;

  /// No description provided for @settingsSecuritySetup.
  ///
  /// In ja, this message translates to:
  /// **'設定する'**
  String get settingsSecuritySetup;

  /// No description provided for @settingsSecurityVerifyOtherDevice.
  ///
  /// In ja, this message translates to:
  /// **'他のデバイスを検証'**
  String get settingsSecurityVerifyOtherDevice;

  /// No description provided for @settingsSecurityOwnDevices.
  ///
  /// In ja, this message translates to:
  /// **'自分のデバイス'**
  String get settingsSecurityOwnDevices;

  /// No description provided for @settingsSecurityThisDevice.
  ///
  /// In ja, this message translates to:
  /// **'（このデバイス）'**
  String get settingsSecurityThisDevice;

  /// No description provided for @settingsSecurityVerify.
  ///
  /// In ja, this message translates to:
  /// **'検証'**
  String get settingsSecurityVerify;

  /// No description provided for @settingsSecurityVerifyStartFailed.
  ///
  /// In ja, this message translates to:
  /// **'検証を開始できませんでした'**
  String get settingsSecurityVerifyStartFailed;

  /// No description provided for @settingsGeneralImageLoadTitle.
  ///
  /// In ja, this message translates to:
  /// **'画像の読み込み'**
  String get settingsGeneralImageLoadTitle;

  /// No description provided for @settingsGeneralImageLoadDescription.
  ///
  /// In ja, this message translates to:
  /// **'チャット内の画像を自動で読み込む条件を設定します。'**
  String get settingsGeneralImageLoadDescription;

  /// No description provided for @imageAutoLoadAlwaysLabel.
  ///
  /// In ja, this message translates to:
  /// **'常に自動で読み込む'**
  String get imageAutoLoadAlwaysLabel;

  /// No description provided for @imageAutoLoadAlwaysDescription.
  ///
  /// In ja, this message translates to:
  /// **'Wi-Fi・モバイル回線を問わず画像を自動で読み込みます'**
  String get imageAutoLoadAlwaysDescription;

  /// No description provided for @imageAutoLoadWifiOnlyLabel.
  ///
  /// In ja, this message translates to:
  /// **'Wi-Fi 接続時のみ自動で読み込む'**
  String get imageAutoLoadWifiOnlyLabel;

  /// No description provided for @imageAutoLoadWifiOnlyDescription.
  ///
  /// In ja, this message translates to:
  /// **'モバイル回線では画像を自動で読み込まず、ボタンから表示します'**
  String get imageAutoLoadWifiOnlyDescription;

  /// No description provided for @imageAutoLoadWifiOnlyMobileOnly.
  ///
  /// In ja, this message translates to:
  /// **'モバイル端末（Android / iOS）でのみ選択できます'**
  String get imageAutoLoadWifiOnlyMobileOnly;

  /// No description provided for @imageAutoLoadNeverLabel.
  ///
  /// In ja, this message translates to:
  /// **'自動で読み込まない'**
  String get imageAutoLoadNeverLabel;

  /// No description provided for @imageAutoLoadNeverDescription.
  ///
  /// In ja, this message translates to:
  /// **'すべての回線で画像を自動で読み込まず、ボタンから表示します'**
  String get imageAutoLoadNeverDescription;

  /// No description provided for @settingsGeneralVoiceTitle.
  ///
  /// In ja, this message translates to:
  /// **'ボイスチャット'**
  String get settingsGeneralVoiceTitle;

  /// No description provided for @settingsGeneralAutoWatchVideoStreams.
  ///
  /// In ja, this message translates to:
  /// **'映像配信が開始されたら自動で再生する'**
  String get settingsGeneralAutoWatchVideoStreams;

  /// No description provided for @settingsGeneralAutoWatchVideoStreamsSub.
  ///
  /// In ja, this message translates to:
  /// **'通話中に他の参加者が画面共有やカメラ配信を開始したときに、手動操作なしで視聴を開始します'**
  String get settingsGeneralAutoWatchVideoStreamsSub;

  /// No description provided for @settingsGeneralWindowTitle.
  ///
  /// In ja, this message translates to:
  /// **'ウィンドウ'**
  String get settingsGeneralWindowTitle;

  /// No description provided for @settingsGeneralCloseToTray.
  ///
  /// In ja, this message translates to:
  /// **'閉じるとトレイに格納'**
  String get settingsGeneralCloseToTray;

  /// No description provided for @settingsGeneralCloseToTraySub.
  ///
  /// In ja, this message translates to:
  /// **'ウィンドウを閉じてもアプリと通話を続けます（終了はトレイのメニューから）'**
  String get settingsGeneralCloseToTraySub;

  /// No description provided for @settingsChatSendKeyTitle.
  ///
  /// In ja, this message translates to:
  /// **'メッセージ送信キー'**
  String get settingsChatSendKeyTitle;

  /// No description provided for @settingsChatImeNote.
  ///
  /// In ja, this message translates to:
  /// **'日本語などの IME 変換中は、変換確定の Enter で送信されません。'**
  String get settingsChatImeNote;

  /// No description provided for @settingsChatImageUploadTitle.
  ///
  /// In ja, this message translates to:
  /// **'画像のアップロード'**
  String get settingsChatImageUploadTitle;

  /// No description provided for @settingsChatAutoResizeUploadImages.
  ///
  /// In ja, this message translates to:
  /// **'大きい画像を自動でリサイズする'**
  String get settingsChatAutoResizeUploadImages;

  /// No description provided for @settingsChatAutoResizeUploadImagesSub.
  ///
  /// In ja, this message translates to:
  /// **'長辺が 2048px を超える画像を送信時に自動で縮小してアップロードします'**
  String get settingsChatAutoResizeUploadImagesSub;

  /// No description provided for @settingsChatConvertUploadImagesToWebp.
  ///
  /// In ja, this message translates to:
  /// **'JPEG・PNG を WebP に変換してアップロードする'**
  String get settingsChatConvertUploadImagesToWebp;

  /// No description provided for @settingsChatConvertUploadImagesToWebpSub.
  ///
  /// In ja, this message translates to:
  /// **'送信時に JPEG・PNG の静止画を WebP 形式へ変換してアップロードします（アニメーション画像はそのまま送信します）'**
  String get settingsChatConvertUploadImagesToWebpSub;

  /// No description provided for @settingsLanguageTitle.
  ///
  /// In ja, this message translates to:
  /// **'言語'**
  String get settingsLanguageTitle;

  /// No description provided for @settingsLanguageDescription.
  ///
  /// In ja, this message translates to:
  /// **'表示言語を選択します。システムに従う場合は OS の設定が使われます。'**
  String get settingsLanguageDescription;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In ja, this message translates to:
  /// **'システムに従う'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageSystemSub.
  ///
  /// In ja, this message translates to:
  /// **'システムの言語設定に従います'**
  String get settingsLanguageSystemSub;

  /// No description provided for @settingsNotificationsShow.
  ///
  /// In ja, this message translates to:
  /// **'通知を表示'**
  String get settingsNotificationsShow;

  /// No description provided for @settingsNotificationsShowSub.
  ///
  /// In ja, this message translates to:
  /// **'新着メッセージをデスクトップ / 端末の通知で知らせます'**
  String get settingsNotificationsShowSub;

  /// No description provided for @settingsNotificationsMentionsOnly.
  ///
  /// In ja, this message translates to:
  /// **'メンションと DM だけ'**
  String get settingsNotificationsMentionsOnly;

  /// No description provided for @settingsNotificationsMentionsOnlySub.
  ///
  /// In ja, this message translates to:
  /// **'グループのルームは @メンションされたときだけ通知します'**
  String get settingsNotificationsMentionsOnlySub;

  /// No description provided for @settingsNotificationsSound.
  ///
  /// In ja, this message translates to:
  /// **'通知音'**
  String get settingsNotificationsSound;

  /// No description provided for @settingsNotificationsSoundSub.
  ///
  /// In ja, this message translates to:
  /// **'通知と一緒に音を鳴らします'**
  String get settingsNotificationsSoundSub;

  /// No description provided for @settingsNotificationsFocusedNote.
  ///
  /// In ja, this message translates to:
  /// **'表示中のルームにフォーカスがあるときは通知しません。'**
  String get settingsNotificationsFocusedNote;

  /// No description provided for @settingsAboutDescription.
  ///
  /// In ja, this message translates to:
  /// **'Discord 風の Matrix クライアント（チャット・音声通話）。'**
  String get settingsAboutDescription;

  /// No description provided for @settingsAboutLicense.
  ///
  /// In ja, this message translates to:
  /// **'ライセンス: AGPL-3.0-or-later'**
  String get settingsAboutLicense;

  /// No description provided for @settingsAboutCredits.
  ///
  /// In ja, this message translates to:
  /// **'matrix Dart SDK（AGPL-3.0）、livekit_client（Apache-2.0）ほかを使用しています。'**
  String get settingsAboutCredits;

  /// No description provided for @settingsAboutOpenSourceLicenses.
  ///
  /// In ja, this message translates to:
  /// **'オープンソースライセンス'**
  String get settingsAboutOpenSourceLicenses;

  /// No description provided for @settingsAboutCacheTitle.
  ///
  /// In ja, this message translates to:
  /// **'キャッシュ'**
  String get settingsAboutCacheTitle;

  /// No description provided for @settingsAboutCacheDescription.
  ///
  /// In ja, this message translates to:
  /// **'画像などのキャッシュを保存しています。使用量は「使用量を計算」を押したときに計算します。'**
  String get settingsAboutCacheDescription;

  /// No description provided for @settingsAboutCacheUsageUncalculated.
  ///
  /// In ja, this message translates to:
  /// **'まだ計算していません'**
  String get settingsAboutCacheUsageUncalculated;

  /// No description provided for @settingsAboutCacheUsageCalculating.
  ///
  /// In ja, this message translates to:
  /// **'計算中…'**
  String get settingsAboutCacheUsageCalculating;

  /// No description provided for @settingsAboutCacheCalculate.
  ///
  /// In ja, this message translates to:
  /// **'使用量を計算'**
  String get settingsAboutCacheCalculate;

  /// No description provided for @settingsAboutCacheClear.
  ///
  /// In ja, this message translates to:
  /// **'キャッシュをクリア'**
  String get settingsAboutCacheClear;

  /// No description provided for @settingsAboutCacheClearing.
  ///
  /// In ja, this message translates to:
  /// **'クリアしています…'**
  String get settingsAboutCacheClearing;

  /// No description provided for @settingsAboutCacheCleared.
  ///
  /// In ja, this message translates to:
  /// **'キャッシュをクリアしました'**
  String get settingsAboutCacheCleared;

  /// 設定画面でキャッシュのクリアに失敗したときのスナックバー
  ///
  /// In ja, this message translates to:
  /// **'キャッシュをクリアできませんでした: {error}'**
  String settingsAboutCacheFailed(String error);

  /// 設定画面でキャッシュ使用量の計算に失敗したときのスナックバー
  ///
  /// In ja, this message translates to:
  /// **'キャッシュの使用量を計算できませんでした: {error}'**
  String settingsAboutCacheCalculateFailed(String error);

  /// No description provided for @shellWelcomeTitle.
  ///
  /// In ja, this message translates to:
  /// **'ルームを選んでください'**
  String get shellWelcomeTitle;

  /// No description provided for @shellWelcomeBody.
  ///
  /// In ja, this message translates to:
  /// **'左のサイドバーからルームまたは DM を開きます'**
  String get shellWelcomeBody;

  /// No description provided for @authTagline.
  ///
  /// In ja, this message translates to:
  /// **'Matrix のチャットと音声通話'**
  String get authTagline;

  /// No description provided for @authHomeserverLabel.
  ///
  /// In ja, this message translates to:
  /// **'ホームサーバー'**
  String get authHomeserverLabel;

  /// No description provided for @authHomeserverHelp.
  ///
  /// In ja, this message translates to:
  /// **'matrix.org などの公開サーバー、または自分のサーバーのアドレス'**
  String get authHomeserverHelp;

  /// No description provided for @authContinue.
  ///
  /// In ja, this message translates to:
  /// **'続ける'**
  String get authContinue;

  /// No description provided for @authChange.
  ///
  /// In ja, this message translates to:
  /// **'変更'**
  String get authChange;

  /// No description provided for @authCheckingServer.
  ///
  /// In ja, this message translates to:
  /// **'サーバーを確認しています…'**
  String get authCheckingServer;

  /// No description provided for @authCompleteBrowserLogin.
  ///
  /// In ja, this message translates to:
  /// **'ブラウザでログインを完了してください…'**
  String get authCompleteBrowserLogin;

  /// No description provided for @authLoggingIn.
  ///
  /// In ja, this message translates to:
  /// **'ログインしています…'**
  String get authLoggingIn;

  /// No description provided for @authNoLoginMethod.
  ///
  /// In ja, this message translates to:
  /// **'このサーバーで使えるログイン方式がありません'**
  String get authNoLoginMethod;

  /// No description provided for @authBrowserLogin.
  ///
  /// In ja, this message translates to:
  /// **'ブラウザでログイン'**
  String get authBrowserLogin;

  /// No description provided for @authOauthDescription.
  ///
  /// In ja, this message translates to:
  /// **'OAuth 2.0。パスワードはこのアプリに渡りません（推奨）'**
  String get authOauthDescription;

  /// No description provided for @authSsoLogin.
  ///
  /// In ja, this message translates to:
  /// **'SSO でログイン'**
  String get authSsoLogin;

  /// SSO の ID プロバイダーごとのログインボタン
  ///
  /// In ja, this message translates to:
  /// **'{provider} でログイン'**
  String authSsoProviderLogin(String provider);

  /// No description provided for @authPasswordLogin.
  ///
  /// In ja, this message translates to:
  /// **'パスワードでログイン'**
  String get authPasswordLogin;

  /// No description provided for @authUsernameHint.
  ///
  /// In ja, this message translates to:
  /// **'ユーザー名（@user:server も可）'**
  String get authUsernameHint;

  /// No description provided for @authPasswordHint.
  ///
  /// In ja, this message translates to:
  /// **'パスワード'**
  String get authPasswordHint;

  /// No description provided for @authLoginAction.
  ///
  /// In ja, this message translates to:
  /// **'ログイン'**
  String get authLoginAction;

  /// No description provided for @authErrorForbidden.
  ///
  /// In ja, this message translates to:
  /// **'ユーザー名またはパスワードが違います'**
  String get authErrorForbidden;

  /// No description provided for @authErrorUserDeactivated.
  ///
  /// In ja, this message translates to:
  /// **'このアカウントは無効化されています'**
  String get authErrorUserDeactivated;

  /// No description provided for @authErrorLimitExceeded.
  ///
  /// In ja, this message translates to:
  /// **'試行回数が多すぎます。しばらく待ってからやり直してください'**
  String get authErrorLimitExceeded;

  /// No description provided for @authHomeserverRequired.
  ///
  /// In ja, this message translates to:
  /// **'ホームサーバーを入力してください'**
  String get authHomeserverRequired;

  /// ホームサーバーの入力が URL として解釈できないときのエラー
  ///
  /// In ja, this message translates to:
  /// **'URL として解釈できません: {input}'**
  String authHomeserverInvalidUrl(String input);

  /// No description provided for @authPageSuccessTitle.
  ///
  /// In ja, this message translates to:
  /// **'ログインしました'**
  String get authPageSuccessTitle;

  /// ブラウザでログインを終えたあとに表示するページ
  ///
  /// In ja, this message translates to:
  /// **'{appName} に戻ってください。このタブは閉じてかまいません。'**
  String authPageSuccessBody(String appName);

  /// No description provided for @authPageFailureTitle.
  ///
  /// In ja, this message translates to:
  /// **'ログインできませんでした'**
  String get authPageFailureTitle;

  /// No description provided for @authBrowserNoResponse.
  ///
  /// In ja, this message translates to:
  /// **'ブラウザからの応答がありません'**
  String get authBrowserNoResponse;

  /// ブラウザの起動に失敗したときのエラー
  ///
  /// In ja, this message translates to:
  /// **'ブラウザを開けません: {uri}'**
  String authBrowserOpenFailed(String uri);

  /// No description provided for @authMissingAuthCode.
  ///
  /// In ja, this message translates to:
  /// **'認可コードを受け取れませんでした'**
  String get authMissingAuthCode;

  /// No description provided for @authMissingLoginToken.
  ///
  /// In ja, this message translates to:
  /// **'ログイントークンを受け取れませんでした'**
  String get authMissingLoginToken;

  /// ルーム作成ダイアログのタイトル
  ///
  /// In ja, this message translates to:
  /// **'「{space}」にルームを作成'**
  String spacesCreateRoomTitle(String space);

  /// No description provided for @spacesRoomKindText.
  ///
  /// In ja, this message translates to:
  /// **'テキスト'**
  String get spacesRoomKindText;

  /// No description provided for @spacesRoomKindVoice.
  ///
  /// In ja, this message translates to:
  /// **'ボイス'**
  String get spacesRoomKindVoice;

  /// No description provided for @spacesRoomNameHint.
  ///
  /// In ja, this message translates to:
  /// **'ルーム名'**
  String get spacesRoomNameHint;

  /// No description provided for @spacesRoomEncrypted.
  ///
  /// In ja, this message translates to:
  /// **'エンドツーエンド暗号化'**
  String get spacesRoomEncrypted;

  /// No description provided for @spacesRoomEncryptionIrreversible.
  ///
  /// In ja, this message translates to:
  /// **'あとから無効にはできません'**
  String get spacesRoomEncryptionIrreversible;

  /// No description provided for @spacesCreate.
  ///
  /// In ja, this message translates to:
  /// **'作成'**
  String get spacesCreate;

  /// ルーム作成が例外で失敗したときのスナックバー
  ///
  /// In ja, this message translates to:
  /// **'ルームを作成できませんでした: {error}'**
  String spacesCreateRoomFailed(String error);

  /// No description provided for @spacesTitle.
  ///
  /// In ja, this message translates to:
  /// **'スペース'**
  String get spacesTitle;

  /// No description provided for @spacesTabCreate.
  ///
  /// In ja, this message translates to:
  /// **'作成する'**
  String get spacesTabCreate;

  /// No description provided for @spacesTabJoin.
  ///
  /// In ja, this message translates to:
  /// **'参加する'**
  String get spacesTabJoin;

  /// No description provided for @spacesNameHint.
  ///
  /// In ja, this message translates to:
  /// **'スペースの名前（例: 開発チーム）'**
  String get spacesNameHint;

  /// No description provided for @spacesJoinHint.
  ///
  /// In ja, this message translates to:
  /// **'#space:matrix.org または https://matrix.to/#/…'**
  String get spacesJoinHint;

  /// No description provided for @spacesJoin.
  ///
  /// In ja, this message translates to:
  /// **'参加'**
  String get spacesJoin;

  /// スペースの作成・参加が失敗したときのスナックバー
  ///
  /// In ja, this message translates to:
  /// **'できませんでした: {error}'**
  String spacesActionFailed(String error);

  /// No description provided for @spacesDmTitle.
  ///
  /// In ja, this message translates to:
  /// **'ダイレクトメッセージ'**
  String get spacesDmTitle;

  /// No description provided for @spacesDmStart.
  ///
  /// In ja, this message translates to:
  /// **'開始'**
  String get spacesDmStart;

  /// No description provided for @spacesDmInvalidUserId.
  ///
  /// In ja, this message translates to:
  /// **'ユーザー ID は @user:server の形式で入力してください'**
  String get spacesDmInvalidUserId;

  /// DM の開始が例外で失敗したときのスナックバー
  ///
  /// In ja, this message translates to:
  /// **'DM を開始できませんでした: {error}'**
  String spacesDmStartFailed(String error);

  /// No description provided for @spacesDefaultTextCategory.
  ///
  /// In ja, this message translates to:
  /// **'テキストルーム'**
  String get spacesDefaultTextCategory;

  /// No description provided for @spacesDefaultVoiceCategory.
  ///
  /// In ja, this message translates to:
  /// **'ボイスルーム'**
  String get spacesDefaultVoiceCategory;

  /// No description provided for @shellSpaceNotFound.
  ///
  /// In ja, this message translates to:
  /// **'スペースが見つかりません'**
  String get shellSpaceNotFound;

  /// No description provided for @shellSpaceMenu.
  ///
  /// In ja, this message translates to:
  /// **'スペースのメニュー'**
  String get shellSpaceMenu;

  /// No description provided for @shellInviteLink.
  ///
  /// In ja, this message translates to:
  /// **'招待リンク'**
  String get shellInviteLink;

  /// No description provided for @shellClose.
  ///
  /// In ja, this message translates to:
  /// **'閉じる'**
  String get shellClose;

  /// No description provided for @shellLeaveSpaceFailed.
  ///
  /// In ja, this message translates to:
  /// **'スペースから退出できませんでした'**
  String get shellLeaveSpaceFailed;

  /// No description provided for @shellCreateTextRoom.
  ///
  /// In ja, this message translates to:
  /// **'テキストルームを作成'**
  String get shellCreateTextRoom;

  /// No description provided for @shellCreateVoiceRoom.
  ///
  /// In ja, this message translates to:
  /// **'ボイスルームを作成'**
  String get shellCreateVoiceRoom;

  /// No description provided for @shellLeaveSpace.
  ///
  /// In ja, this message translates to:
  /// **'スペースから退出'**
  String get shellLeaveSpace;

  /// No description provided for @shellJoinRoomFailed.
  ///
  /// In ja, this message translates to:
  /// **'ルームに参加できませんでした'**
  String get shellJoinRoomFailed;

  /// No description provided for @shellJoin.
  ///
  /// In ja, this message translates to:
  /// **'参加'**
  String get shellJoin;

  /// ボイスルームの参加人数
  ///
  /// In ja, this message translates to:
  /// **'{count}人'**
  String shellParticipantCount(int count);

  /// No description provided for @shellHome.
  ///
  /// In ja, this message translates to:
  /// **'ホーム'**
  String get shellHome;

  /// ホームの招待セクション見出し
  ///
  /// In ja, this message translates to:
  /// **'招待 — {count}'**
  String shellInviteSection(int count);

  /// No description provided for @shellDirectMessages.
  ///
  /// In ja, this message translates to:
  /// **'▼ ダイレクトメッセージ'**
  String get shellDirectMessages;

  /// No description provided for @shellNoDms.
  ///
  /// In ja, this message translates to:
  /// **'まだ DM はありません'**
  String get shellNoDms;

  /// No description provided for @shellOtherRooms.
  ///
  /// In ja, this message translates to:
  /// **'▼ その他のルーム'**
  String get shellOtherRooms;

  /// No description provided for @shellMembersTab.
  ///
  /// In ja, this message translates to:
  /// **'メンバー'**
  String get shellMembersTab;

  /// メンバー一覧で自分の表示名に付ける印
  ///
  /// In ja, this message translates to:
  /// **'{name} (自分)'**
  String shellSelf(String name);

  /// メンバーが参加している通話名
  ///
  /// In ja, this message translates to:
  /// **'{call}に参加中'**
  String shellInCall(String call);

  /// メンバーが参加している通話名（ミュート中）
  ///
  /// In ja, this message translates to:
  /// **'{call}に参加中（消音）'**
  String shellInCallMuted(String call);

  /// メンバー一覧の管理者見出し
  ///
  /// In ja, this message translates to:
  /// **'管理者 — {count}'**
  String shellAdminsSection(int count);

  /// メンバー一覧のモデレーター見出し
  ///
  /// In ja, this message translates to:
  /// **'モデレーター — {count}'**
  String shellModeratorsSection(int count);

  /// メンバー一覧の一般メンバー見出し
  ///
  /// In ja, this message translates to:
  /// **'メンバー — {count}'**
  String shellMembersSection(int count);

  /// No description provided for @shellRoomInfo.
  ///
  /// In ja, this message translates to:
  /// **'ルーム情報'**
  String get shellRoomInfo;

  /// No description provided for @shellEncryption.
  ///
  /// In ja, this message translates to:
  /// **'暗号化'**
  String get shellEncryption;

  /// No description provided for @shellEncryptionMegolm.
  ///
  /// In ja, this message translates to:
  /// **'Megolm'**
  String get shellEncryptionMegolm;

  /// No description provided for @shellEncryptionNone.
  ///
  /// In ja, this message translates to:
  /// **'なし'**
  String get shellEncryptionNone;

  /// No description provided for @shellServer.
  ///
  /// In ja, this message translates to:
  /// **'サーバー'**
  String get shellServer;

  /// No description provided for @shellServerUnknown.
  ///
  /// In ja, this message translates to:
  /// **'不明'**
  String get shellServerUnknown;

  /// No description provided for @shellHomeTooltip.
  ///
  /// In ja, this message translates to:
  /// **'ホーム（ダイレクトメッセージ）'**
  String get shellHomeTooltip;

  /// No description provided for @shellAddSpace.
  ///
  /// In ja, this message translates to:
  /// **'スペースを作成・参加'**
  String get shellAddSpace;

  /// No description provided for @shellSettings.
  ///
  /// In ja, this message translates to:
  /// **'設定'**
  String get shellSettings;

  /// No description provided for @shellLogout.
  ///
  /// In ja, this message translates to:
  /// **'ログアウト'**
  String get shellLogout;

  /// No description provided for @shellVoiceConnected.
  ///
  /// In ja, this message translates to:
  /// **'音声接続済み'**
  String get shellVoiceConnected;

  /// No description provided for @shellVoiceConnecting.
  ///
  /// In ja, this message translates to:
  /// **'接続しています…'**
  String get shellVoiceConnecting;

  /// No description provided for @shellVoiceReconnecting.
  ///
  /// In ja, this message translates to:
  /// **'再接続しています…'**
  String get shellVoiceReconnecting;

  /// No description provided for @shellVoiceFailed.
  ///
  /// In ja, this message translates to:
  /// **'接続に失敗しました'**
  String get shellVoiceFailed;

  /// No description provided for @shellVoiceDisconnected.
  ///
  /// In ja, this message translates to:
  /// **'未接続'**
  String get shellVoiceDisconnected;

  /// No description provided for @shellVoiceDisconnect.
  ///
  /// In ja, this message translates to:
  /// **'切断'**
  String get shellVoiceDisconnect;

  /// No description provided for @shellVoiceMute.
  ///
  /// In ja, this message translates to:
  /// **'ミュート'**
  String get shellVoiceMute;

  /// No description provided for @shellVoiceUnmute.
  ///
  /// In ja, this message translates to:
  /// **'ミュート解除'**
  String get shellVoiceUnmute;

  /// No description provided for @shellVoiceDeafen.
  ///
  /// In ja, this message translates to:
  /// **'スピーカーミュート'**
  String get shellVoiceDeafen;

  /// No description provided for @shellVoiceUndeafen.
  ///
  /// In ja, this message translates to:
  /// **'スピーカーミュート解除'**
  String get shellVoiceUndeafen;

  /// No description provided for @shellVoiceSettings.
  ///
  /// In ja, this message translates to:
  /// **'音声設定'**
  String get shellVoiceSettings;

  /// No description provided for @chatTimeJustNow.
  ///
  /// In ja, this message translates to:
  /// **'たった今'**
  String get chatTimeJustNow;

  /// チャットの相対時刻（1 時間未満）
  ///
  /// In ja, this message translates to:
  /// **'{minutes}分前'**
  String chatTimeMinutesAgo(int minutes);

  /// チャットの相対時刻（昨日）
  ///
  /// In ja, this message translates to:
  /// **'昨日 {time}'**
  String chatTimeYesterday(String time);

  /// チャットの相対時刻（今年の別の日）
  ///
  /// In ja, this message translates to:
  /// **'{month}/{day} {time}'**
  String chatTimeThisYear(int month, int day, String time);

  /// チャットの相対時刻（去年以前）
  ///
  /// In ja, this message translates to:
  /// **'{year}/{month}/{day} {time}'**
  String chatTimeOtherYear(int year, int month, int day, String time);

  /// タイムラインの日付区切り
  ///
  /// In ja, this message translates to:
  /// **'{year}年{month}月{day}日'**
  String chatDateSeparator(int year, int month, int day);

  /// No description provided for @chatEditedSuffix.
  ///
  /// In ja, this message translates to:
  /// **'・ 編集済'**
  String get chatEditedSuffix;

  /// No description provided for @chatEditedMarker.
  ///
  /// In ja, this message translates to:
  /// **'（編集済）'**
  String get chatEditedMarker;

  /// スレッドの返信数
  ///
  /// In ja, this message translates to:
  /// **'{count}件の返信'**
  String chatThreadReplyCount(int count);

  /// スレッドの最終更新時刻
  ///
  /// In ja, this message translates to:
  /// **'最終更新 {time}'**
  String chatThreadLastUpdated(String time);

  /// No description provided for @chatMessageRedacted.
  ///
  /// In ja, this message translates to:
  /// **'メッセージは削除されました'**
  String get chatMessageRedacted;

  /// No description provided for @chatMessageUndecryptable.
  ///
  /// In ja, this message translates to:
  /// **'このメッセージを復号できません（鍵を待っています）'**
  String get chatMessageUndecryptable;

  /// No description provided for @chatSendFailed.
  ///
  /// In ja, this message translates to:
  /// **'送信できませんでした'**
  String get chatSendFailed;

  /// No description provided for @chatResendFailed.
  ///
  /// In ja, this message translates to:
  /// **'再送できませんでした'**
  String get chatResendFailed;

  /// No description provided for @chatResend.
  ///
  /// In ja, this message translates to:
  /// **'再送'**
  String get chatResend;

  /// No description provided for @chatDiscardFailed.
  ///
  /// In ja, this message translates to:
  /// **'破棄できませんでした'**
  String get chatDiscardFailed;

  /// No description provided for @chatDiscard.
  ///
  /// In ja, this message translates to:
  /// **'破棄'**
  String get chatDiscard;

  /// システム表示（ルーム作成）
  ///
  /// In ja, this message translates to:
  /// **'{who} がルームを作成しました'**
  String chatSystemRoomCreated(String who);

  /// システム表示（ルーム名変更）
  ///
  /// In ja, this message translates to:
  /// **'{who} がルーム名を「{name}」に変更しました'**
  String chatSystemRoomNameChanged(String who, String name);

  /// システム表示（トピック変更）
  ///
  /// In ja, this message translates to:
  /// **'{who} がトピックを変更しました'**
  String chatSystemRoomTopicChanged(String who);

  /// システム表示（暗号化有効化）
  ///
  /// In ja, this message translates to:
  /// **'{who} がエンドツーエンド暗号化を有効にしました'**
  String chatSystemEncryptionEnabled(String who);

  /// システム表示（参加）
  ///
  /// In ja, this message translates to:
  /// **'{target} が参加しました'**
  String chatSystemJoined(String target);

  /// システム表示（招待の辞退）
  ///
  /// In ja, this message translates to:
  /// **'{target} が招待を辞退しました'**
  String chatSystemDeclinedInvite(String target);

  /// システム表示（退出させた）
  ///
  /// In ja, this message translates to:
  /// **'{who} が {target} を退出させました'**
  String chatSystemKicked(String who, String target);

  /// システム表示（退出）
  ///
  /// In ja, this message translates to:
  /// **'{target} が退出しました'**
  String chatSystemLeft(String target);

  /// システム表示（招待）
  ///
  /// In ja, this message translates to:
  /// **'{who} が {target} を招待しました'**
  String chatSystemInvited(String who, String target);

  /// システム表示（BAN）
  ///
  /// In ja, this message translates to:
  /// **'{who} が {target} をBANしました'**
  String chatSystemBanned(String who, String target);

  /// システム表示（メンバー状態の変更）
  ///
  /// In ja, this message translates to:
  /// **'{target} のメンバー状態が変わりました'**
  String chatSystemMembershipChanged(String target);

  /// No description provided for @chatRoomNotFound.
  ///
  /// In ja, this message translates to:
  /// **'ルームが見つかりません'**
  String get chatRoomNotFound;

  /// No description provided for @chatCallChat.
  ///
  /// In ja, this message translates to:
  /// **'通話チャット'**
  String get chatCallChat;

  /// No description provided for @chatOpenFullscreen.
  ///
  /// In ja, this message translates to:
  /// **'チャットを全画面で開く'**
  String get chatOpenFullscreen;

  /// No description provided for @chatCloseSidePane.
  ///
  /// In ja, this message translates to:
  /// **'チャットサイドペインを閉じる'**
  String get chatCloseSidePane;

  /// No description provided for @chatCallView.
  ///
  /// In ja, this message translates to:
  /// **'通話画面'**
  String get chatCallView;

  /// No description provided for @chatThreads.
  ///
  /// In ja, this message translates to:
  /// **'スレッド'**
  String get chatThreads;

  /// No description provided for @chatMembers.
  ///
  /// In ja, this message translates to:
  /// **'メンバー'**
  String get chatMembers;

  /// タイムラインの読み込み失敗
  ///
  /// In ja, this message translates to:
  /// **'読み込めません: {error}'**
  String chatTimelineLoadFailed(String error);

  /// No description provided for @chatLoadOlderMessages.
  ///
  /// In ja, this message translates to:
  /// **'過去のメッセージを読み込む'**
  String get chatLoadOlderMessages;

  /// ルーム冒頭のようこそ表示
  ///
  /// In ja, this message translates to:
  /// **'#{room} へようこそ'**
  String chatRoomWelcome(String room);

  /// No description provided for @chatRoomStartBody.
  ///
  /// In ja, this message translates to:
  /// **'ここがこのルームの始まりです。'**
  String get chatRoomStartBody;

  /// No description provided for @chatInviteBody.
  ///
  /// In ja, this message translates to:
  /// **'このルームに招待されています。'**
  String get chatInviteBody;

  /// No description provided for @chatDeclineInviteFailed.
  ///
  /// In ja, this message translates to:
  /// **'招待を辞退できませんでした'**
  String get chatDeclineInviteFailed;

  /// No description provided for @chatDeclineInvite.
  ///
  /// In ja, this message translates to:
  /// **'辞退'**
  String get chatDeclineInvite;

  /// No description provided for @chatJoinRoomFailed.
  ///
  /// In ja, this message translates to:
  /// **'ルームに参加できませんでした'**
  String get chatJoinRoomFailed;

  /// No description provided for @chatJoin.
  ///
  /// In ja, this message translates to:
  /// **'参加'**
  String get chatJoin;

  /// No description provided for @chatRoomLinkJoinTitle.
  ///
  /// In ja, this message translates to:
  /// **'ルームに参加しますか？'**
  String get chatRoomLinkJoinTitle;

  /// 未参加のルームリンクを開くときの確認ダイアログ本文
  ///
  /// In ja, this message translates to:
  /// **'「{room}」に参加しますか？'**
  String chatRoomLinkJoinBody(String room);

  /// No description provided for @chatDownload.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード'**
  String get chatDownload;

  /// No description provided for @chatChooseSaveLocation.
  ///
  /// In ja, this message translates to:
  /// **'保存先を選択'**
  String get chatChooseSaveLocation;

  /// 添付ファイルの保存成功
  ///
  /// In ja, this message translates to:
  /// **'保存しました: {name}'**
  String chatSavedFile(String name);

  /// 添付ファイルの保存失敗
  ///
  /// In ja, this message translates to:
  /// **'保存できませんでした: {error}'**
  String chatSaveFileFailed(String error);

  /// No description provided for @chatAttachmentLoadFailed.
  ///
  /// In ja, this message translates to:
  /// **'画像を読み込めませんでした'**
  String get chatAttachmentLoadFailed;

  /// No description provided for @chatAttachmentRetry.
  ///
  /// In ja, this message translates to:
  /// **'再試行'**
  String get chatAttachmentRetry;

  /// No description provided for @chatImageLoadButton.
  ///
  /// In ja, this message translates to:
  /// **'表示する'**
  String get chatImageLoadButton;

  /// 未読み込みの添付画像を手動で表示するボタン（ファイルサイズ併記）
  ///
  /// In ja, this message translates to:
  /// **'表示する ({size})'**
  String chatImageLoadButtonWithSize(String size);

  /// No description provided for @chatEncrypted.
  ///
  /// In ja, this message translates to:
  /// **'暗号化'**
  String get chatEncrypted;

  /// No description provided for @chatChooseAttachFile.
  ///
  /// In ja, this message translates to:
  /// **'添付するファイルを選択'**
  String get chatChooseAttachFile;

  /// 選択したファイルの読み込み失敗
  ///
  /// In ja, this message translates to:
  /// **'ファイルを読み込めませんでした ({name}): {error}'**
  String chatFileReadFailed(String name, String error);

  /// ファイル選択ダイアログの失敗
  ///
  /// In ja, this message translates to:
  /// **'ファイルを選択できませんでした: {error}'**
  String chatFilePickFailed(String error);

  /// 添付ファイルの前処理に失敗したときの通知
  ///
  /// In ja, this message translates to:
  /// **'添付ファイルを処理できませんでした: {error}'**
  String chatAttachPrepareFailed(String error);

  /// No description provided for @chatHeicAttachConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'HEIC 画像をそのまま添付しますか？'**
  String get chatHeicAttachConfirmTitle;

  /// 未変換 HEIC が 1 件のときの添付確認ダイアログ本文
  ///
  /// In ja, this message translates to:
  /// **'この端末では「{name}」を JPEG に変換できないため、位置情報（GPS）などの EXIF 情報を削除できません。そのまま添付すると、位置情報などが含まれたまま送信される可能性があります。'**
  String chatHeicAttachConfirmMessageSingle(String name);

  /// 未変換 HEIC が複数件のときの添付確認ダイアログ本文
  ///
  /// In ja, this message translates to:
  /// **'この端末では位置情報（GPS）などの EXIF 情報を削除できない HEIC 画像が {count} 件含まれています（{names}）。そのまま添付すると、位置情報などが含まれたまま送信される可能性があります。'**
  String chatHeicAttachConfirmMessageMultiple(int count, String names);

  /// No description provided for @chatHeicAttachExcludeAction.
  ///
  /// In ja, this message translates to:
  /// **'HEIC を除外'**
  String get chatHeicAttachExcludeAction;

  /// No description provided for @chatMetadataStripConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'画像をそのまま添付しますか？'**
  String get chatMetadataStripConfirmTitle;

  /// メタデータ除去に失敗した画像が 1 件のときの添付確認ダイアログ本文
  ///
  /// In ja, this message translates to:
  /// **'「{name}」から位置情報（GPS）などの EXIF 情報を削除できませんでした。そのまま添付すると、位置情報などが含まれたまま送信される可能性があります。'**
  String chatMetadataStripConfirmMessageSingle(String name);

  /// メタデータ除去に失敗した画像が複数件のときの添付確認ダイアログ本文
  ///
  /// In ja, this message translates to:
  /// **'位置情報（GPS）などの EXIF 情報を削除できない画像が {count} 件含まれています（{names}）。そのまま添付すると、位置情報などが含まれたまま送信される可能性があります。'**
  String chatMetadataStripConfirmMessageMultiple(int count, String names);

  /// No description provided for @chatMetadataStripExcludeAction.
  ///
  /// In ja, this message translates to:
  /// **'画像を除外'**
  String get chatMetadataStripExcludeAction;

  /// 添付確認ダイアログで表示するファイル名が 3 件を超える場合の省略表示
  ///
  /// In ja, this message translates to:
  /// **'{names} ほか {remaining} 件'**
  String chatAttachConfirmNamesOverflow(String names, int remaining);

  /// 添付確認ダイアログでファイル名を区切る文字
  ///
  /// In ja, this message translates to:
  /// **'、'**
  String get chatAttachConfirmNamesSeparator;

  /// No description provided for @chatAttachConfirmAction.
  ///
  /// In ja, this message translates to:
  /// **'そのまま添付'**
  String get chatAttachConfirmAction;

  /// メッセージ送信の失敗
  ///
  /// In ja, this message translates to:
  /// **'送信できませんでした: {error}'**
  String chatSendFailedWithError(String error);

  /// メッセージ入力欄のプレースホルダー
  ///
  /// In ja, this message translates to:
  /// **'#{room} へメッセージを入力… (Markdown / 添付対応)'**
  String chatComposerHint(String room);

  /// No description provided for @chatCannotPostNoEncryption.
  ///
  /// In ja, this message translates to:
  /// **'暗号化が利用できないため、このルームには投稿できません'**
  String get chatCannotPostNoEncryption;

  /// No description provided for @chatCannotPost.
  ///
  /// In ja, this message translates to:
  /// **'このルームには投稿できません'**
  String get chatCannotPost;

  /// No description provided for @chatAttachFile.
  ///
  /// In ja, this message translates to:
  /// **'ファイルを添付'**
  String get chatAttachFile;

  /// No description provided for @chatEmoji.
  ///
  /// In ja, this message translates to:
  /// **'絵文字'**
  String get chatEmoji;

  /// No description provided for @chatEmojiNoRecents.
  ///
  /// In ja, this message translates to:
  /// **'最近使った絵文字はありません'**
  String get chatEmojiNoRecents;

  /// No description provided for @chatMentionRoomDescription.
  ///
  /// In ja, this message translates to:
  /// **'ルーム内の全員に通知'**
  String get chatMentionRoomDescription;

  /// No description provided for @chatSend.
  ///
  /// In ja, this message translates to:
  /// **'送信'**
  String get chatSend;

  /// 送信ボタンのツールチップ
  ///
  /// In ja, this message translates to:
  /// **'送信 ({shortcut})'**
  String chatSendWithShortcut(String shortcut);

  /// 保存ボタンのツールチップ
  ///
  /// In ja, this message translates to:
  /// **'保存 ({shortcut})'**
  String chatSaveWithShortcut(String shortcut);

  /// No description provided for @chatEditingMessage.
  ///
  /// In ja, this message translates to:
  /// **'メッセージを編集中（Esc でキャンセル）'**
  String get chatEditingMessage;

  /// 返信先のプレビュー
  ///
  /// In ja, this message translates to:
  /// **'{who} に返信中'**
  String chatReplyingTo(String who);

  /// No description provided for @chatReactionFailed.
  ///
  /// In ja, this message translates to:
  /// **'リアクションを送れませんでした'**
  String get chatReactionFailed;

  /// No description provided for @chatDeleteMessageFailed.
  ///
  /// In ja, this message translates to:
  /// **'メッセージを削除できませんでした'**
  String get chatDeleteMessageFailed;

  /// No description provided for @chatDeleteConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'メッセージを削除しますか？'**
  String get chatDeleteConfirmTitle;

  /// No description provided for @chatDeleteConfirmBody.
  ///
  /// In ja, this message translates to:
  /// **'削除したメッセージは元に戻せません。'**
  String get chatDeleteConfirmBody;

  /// No description provided for @chatDelete.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get chatDelete;

  /// No description provided for @chatReaction.
  ///
  /// In ja, this message translates to:
  /// **'リアクション'**
  String get chatReaction;

  /// No description provided for @chatReply.
  ///
  /// In ja, this message translates to:
  /// **'返信'**
  String get chatReply;

  /// No description provided for @chatCreateThread.
  ///
  /// In ja, this message translates to:
  /// **'スレッドを作成'**
  String get chatCreateThread;

  /// No description provided for @chatEdit.
  ///
  /// In ja, this message translates to:
  /// **'編集'**
  String get chatEdit;

  /// No description provided for @chatChooseReaction.
  ///
  /// In ja, this message translates to:
  /// **'リアクションを選ぶ'**
  String get chatChooseReaction;

  /// No description provided for @chatCopyText.
  ///
  /// In ja, this message translates to:
  /// **'テキストをコピー'**
  String get chatCopyText;

  /// No description provided for @chatThreadReplyHint.
  ///
  /// In ja, this message translates to:
  /// **'スレッドに返信…'**
  String get chatThreadReplyHint;

  /// No description provided for @e2eeTitle.
  ///
  /// In ja, this message translates to:
  /// **'エンドツーエンド暗号化'**
  String get e2eeTitle;

  /// No description provided for @e2eeRecoveryKeySaveTitle.
  ///
  /// In ja, this message translates to:
  /// **'リカバリーキーを保存してください'**
  String get e2eeRecoveryKeySaveTitle;

  /// No description provided for @e2eeRecoveryKeySaveBody.
  ///
  /// In ja, this message translates to:
  /// **'新しいデバイスで過去の暗号化メッセージを読むときに必要です。パスワードマネージャーなど安全な場所に保存してください。'**
  String get e2eeRecoveryKeySaveBody;

  /// No description provided for @e2eeRecoveryKeyCopied.
  ///
  /// In ja, this message translates to:
  /// **'コピーしました'**
  String get e2eeRecoveryKeyCopied;

  /// No description provided for @e2eeRecoveryKeyCopy.
  ///
  /// In ja, this message translates to:
  /// **'コピー'**
  String get e2eeRecoveryKeyCopy;

  /// No description provided for @e2eeSavedConfirm.
  ///
  /// In ja, this message translates to:
  /// **'安全な場所に保存しました'**
  String get e2eeSavedConfirm;

  /// No description provided for @e2eeUnavailableBody.
  ///
  /// In ja, this message translates to:
  /// **'暗号化ライブラリを読み込めなかったため、暗号化ルームは利用できません。'**
  String get e2eeUnavailableBody;

  /// No description provided for @e2eeContinue.
  ///
  /// In ja, this message translates to:
  /// **'続ける'**
  String get e2eeContinue;

  /// No description provided for @e2eeReadyBody.
  ///
  /// In ja, this message translates to:
  /// **'このデバイスは設定済みです。'**
  String get e2eeReadyBody;

  /// No description provided for @e2eeNotInitializedOtherDevices.
  ///
  /// In ja, this message translates to:
  /// **'このアカウントにはまだクロス署名の鍵がありません（他のデバイスでも未設定です）。ここで鍵を作成すると、他のデバイスはあとでこのデバイスから検証できます。'**
  String get e2eeNotInitializedOtherDevices;

  /// No description provided for @e2eeNotInitializedBody.
  ///
  /// In ja, this message translates to:
  /// **'このアカウントにはまだ暗号化の鍵がありません。鍵を作成し、バックアップ用のリカバリーキーを発行します。'**
  String get e2eeNotInitializedBody;

  /// No description provided for @e2eeCreating.
  ///
  /// In ja, this message translates to:
  /// **'作成しています…'**
  String get e2eeCreating;

  /// No description provided for @e2eeSetupAction.
  ///
  /// In ja, this message translates to:
  /// **'暗号化を設定する'**
  String get e2eeSetupAction;

  /// No description provided for @e2eeLater.
  ///
  /// In ja, this message translates to:
  /// **'あとで'**
  String get e2eeLater;

  /// No description provided for @e2eeNeedsRestoreWithSsss.
  ///
  /// In ja, this message translates to:
  /// **'このデバイスで暗号化メッセージを読むには、他のデバイスで検証するか、リカバリーキーを入力してください。'**
  String get e2eeNeedsRestoreWithSsss;

  /// No description provided for @e2eeNeedsRestoreOtherDevice.
  ///
  /// In ja, this message translates to:
  /// **'このデバイスで暗号化メッセージを読むには、ログイン済みの他のデバイスで検証してください。'**
  String get e2eeNeedsRestoreOtherDevice;

  /// No description provided for @e2eeVerifyWithOtherDevice.
  ///
  /// In ja, this message translates to:
  /// **'他のデバイスで検証'**
  String get e2eeVerifyWithOtherDevice;

  /// No description provided for @e2eeRecoveryKeyHint.
  ///
  /// In ja, this message translates to:
  /// **'リカバリーキー（EsT… の 48 文字）またはパスフレーズ'**
  String get e2eeRecoveryKeyHint;

  /// No description provided for @e2eeRestoring.
  ///
  /// In ja, this message translates to:
  /// **'復元しています…'**
  String get e2eeRestoring;

  /// No description provided for @e2eeRestoreAction.
  ///
  /// In ja, this message translates to:
  /// **'リカバリーキーで復元'**
  String get e2eeRestoreAction;

  /// No description provided for @e2eeNoRecoveryKey.
  ///
  /// In ja, this message translates to:
  /// **'このアカウントにはリカバリーキーが設定されていません。'**
  String get e2eeNoRecoveryKey;

  /// No description provided for @e2eeResetKey.
  ///
  /// In ja, this message translates to:
  /// **'キーを失くした（リセット）'**
  String get e2eeResetKey;

  /// No description provided for @e2eeResetConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'暗号化をリセットしますか？'**
  String get e2eeResetConfirmTitle;

  /// No description provided for @e2eeResetConfirmBody.
  ///
  /// In ja, this message translates to:
  /// **'新しい鍵を作り直します。過去の暗号化メッセージは読めなくなり、他のユーザーには再検証が必要になります。'**
  String get e2eeResetConfirmBody;

  /// No description provided for @e2eeResetConfirmAction.
  ///
  /// In ja, this message translates to:
  /// **'リセット'**
  String get e2eeResetConfirmAction;

  /// No description provided for @e2eeRecoveryKeyRequired.
  ///
  /// In ja, this message translates to:
  /// **'リカバリーキーまたはパスフレーズを入力してください'**
  String get e2eeRecoveryKeyRequired;

  /// No description provided for @e2eeEncryptionUnavailable.
  ///
  /// In ja, this message translates to:
  /// **'暗号化が利用できません'**
  String get e2eeEncryptionUnavailable;

  /// No description provided for @e2eeVerifyNoLoginInfo.
  ///
  /// In ja, this message translates to:
  /// **'ログイン情報が取得できません'**
  String get e2eeVerifyNoLoginInfo;

  /// No description provided for @e2eeVerifyDeviceKeysFailed.
  ///
  /// In ja, this message translates to:
  /// **'デバイス鍵の取得に失敗しました。少し待ってからもう一度お試しください'**
  String get e2eeVerifyDeviceKeysFailed;

  /// No description provided for @e2eeVerifyNoOtherDevice.
  ///
  /// In ja, this message translates to:
  /// **'検証できる他のデバイスが見つかりません'**
  String get e2eeVerifyNoOtherDevice;

  /// No description provided for @e2eeVerifyCanceledTitle.
  ///
  /// In ja, this message translates to:
  /// **'検証を中止しました'**
  String get e2eeVerifyCanceledTitle;

  /// 検証の中止理由
  ///
  /// In ja, this message translates to:
  /// **'理由: {reason}'**
  String e2eeVerifyCanceledReason(String reason);

  /// No description provided for @e2eeVerifyUnknownReason.
  ///
  /// In ja, this message translates to:
  /// **'不明'**
  String get e2eeVerifyUnknownReason;

  /// No description provided for @e2eeVerifyRequestTitle.
  ///
  /// In ja, this message translates to:
  /// **'検証のリクエスト'**
  String get e2eeVerifyRequestTitle;

  /// 他デバイスからの検証リクエストの説明
  ///
  /// In ja, this message translates to:
  /// **'{userId}（{deviceId}）から検証を求められています。'**
  String e2eeVerifyRequestBody(String userId, String deviceId);

  /// No description provided for @e2eeVerifyNewDevice.
  ///
  /// In ja, this message translates to:
  /// **'新しいデバイス'**
  String get e2eeVerifyNewDevice;

  /// No description provided for @e2eeVerifyReject.
  ///
  /// In ja, this message translates to:
  /// **'拒否'**
  String get e2eeVerifyReject;

  /// No description provided for @e2eeVerifyAccept.
  ///
  /// In ja, this message translates to:
  /// **'受け入れる'**
  String get e2eeVerifyAccept;

  /// No description provided for @e2eeVerifyChooseMethodTitle.
  ///
  /// In ja, this message translates to:
  /// **'検証方法の選択'**
  String get e2eeVerifyChooseMethodTitle;

  /// No description provided for @e2eeVerifyEmojiChoiceBody.
  ///
  /// In ja, this message translates to:
  /// **'絵文字を比べて検証します。'**
  String get e2eeVerifyEmojiChoiceBody;

  /// No description provided for @e2eeVerifyEmojiAction.
  ///
  /// In ja, this message translates to:
  /// **'絵文字で検証'**
  String get e2eeVerifyEmojiAction;

  /// No description provided for @e2eeVerifyRecoveryKeyTitle.
  ///
  /// In ja, this message translates to:
  /// **'リカバリーキーの確認'**
  String get e2eeVerifyRecoveryKeyTitle;

  /// No description provided for @e2eeVerifyRecoveryKeyBody.
  ///
  /// In ja, this message translates to:
  /// **'クロス署名鍵をロック解除するにはリカバリーキーまたはパスフレーズを入力してください。入力せずにスキップして続行することもできます。'**
  String get e2eeVerifyRecoveryKeyBody;

  /// No description provided for @e2eeVerifyRecoveryKeyHint.
  ///
  /// In ja, this message translates to:
  /// **'リカバリーキーまたはパスフレーズ'**
  String get e2eeVerifyRecoveryKeyHint;

  /// No description provided for @e2eeVerifySkip.
  ///
  /// In ja, this message translates to:
  /// **'スキップ'**
  String get e2eeVerifySkip;

  /// No description provided for @e2eeVerifyUnlock.
  ///
  /// In ja, this message translates to:
  /// **'ロック解除'**
  String get e2eeVerifyUnlock;

  /// No description provided for @e2eeVerifyEmojiTitle.
  ///
  /// In ja, this message translates to:
  /// **'絵文字を比べてください'**
  String get e2eeVerifyEmojiTitle;

  /// No description provided for @e2eeVerifyEmojiBody.
  ///
  /// In ja, this message translates to:
  /// **'相手の画面に同じ絵文字が同じ順番で表示されているか確認してください。'**
  String get e2eeVerifyEmojiBody;

  /// No description provided for @e2eeVerifyMismatch.
  ///
  /// In ja, this message translates to:
  /// **'一致しない'**
  String get e2eeVerifyMismatch;

  /// No description provided for @e2eeVerifyMatch.
  ///
  /// In ja, this message translates to:
  /// **'一致する'**
  String get e2eeVerifyMatch;

  /// No description provided for @e2eeVerifyDoneTitle.
  ///
  /// In ja, this message translates to:
  /// **'検証しました'**
  String get e2eeVerifyDoneTitle;

  /// No description provided for @e2eeVerifyDoneBody.
  ///
  /// In ja, this message translates to:
  /// **'このデバイスは信頼済みになりました。'**
  String get e2eeVerifyDoneBody;

  /// No description provided for @e2eeVerifyFailedTitle.
  ///
  /// In ja, this message translates to:
  /// **'検証に失敗しました'**
  String get e2eeVerifyFailedTitle;

  /// No description provided for @e2eeVerifyFailedBody.
  ///
  /// In ja, this message translates to:
  /// **'もう一度やり直してください。'**
  String get e2eeVerifyFailedBody;

  /// No description provided for @e2eeVerifyWaitingTitle.
  ///
  /// In ja, this message translates to:
  /// **'相手の操作を待っています'**
  String get e2eeVerifyWaitingTitle;

  /// No description provided for @e2eeVerifyWaitingBody.
  ///
  /// In ja, this message translates to:
  /// **'もう一方のデバイスで検証を受け入れてください。'**
  String get e2eeVerifyWaitingBody;

  /// No description provided for @e2eeVerifyWaitingStartBody.
  ///
  /// In ja, this message translates to:
  /// **'もう一方のデバイスが検証を開始するのを待っています。'**
  String get e2eeVerifyWaitingStartBody;

  /// No description provided for @e2eeUiaCanceled.
  ///
  /// In ja, this message translates to:
  /// **'キャンセルしました'**
  String get e2eeUiaCanceled;

  /// 対応していない UIA ステージ
  ///
  /// In ja, this message translates to:
  /// **'この認証方式には対応していません: {stage}'**
  String e2eeUiaUnsupportedStage(String stage);

  /// No description provided for @e2eeUiaBrowserTitle.
  ///
  /// In ja, this message translates to:
  /// **'ブラウザで承認してください'**
  String get e2eeUiaBrowserTitle;

  /// No description provided for @e2eeUiaBrowserBody.
  ///
  /// In ja, this message translates to:
  /// **'この操作にはアカウントの確認が必要です。ブラウザで開いたページで承認してから「続行」を押してください。'**
  String get e2eeUiaBrowserBody;

  /// No description provided for @e2eeUiaContinue.
  ///
  /// In ja, this message translates to:
  /// **'続行'**
  String get e2eeUiaContinue;

  /// No description provided for @e2eeUiaPasswordTitle.
  ///
  /// In ja, this message translates to:
  /// **'パスワードの確認'**
  String get e2eeUiaPasswordTitle;

  /// No description provided for @e2eeUiaPasswordBody.
  ///
  /// In ja, this message translates to:
  /// **'続けるにはアカウントのパスワードを入力してください。'**
  String get e2eeUiaPasswordBody;

  /// No description provided for @e2eeUiaPasswordHint.
  ///
  /// In ja, this message translates to:
  /// **'パスワード'**
  String get e2eeUiaPasswordHint;

  /// No description provided for @voiceErrorOpenIdFailed.
  ///
  /// In ja, this message translates to:
  /// **'通話の認証情報を取得できませんでした'**
  String get voiceErrorOpenIdFailed;

  /// No description provided for @voiceErrorJwtUnavailable.
  ///
  /// In ja, this message translates to:
  /// **'通話サーバーの認証トークンを取得できませんでした'**
  String get voiceErrorJwtUnavailable;

  /// No description provided for @voiceErrorHomeserverUrlMissing.
  ///
  /// In ja, this message translates to:
  /// **'ホームサーバーの URL が設定されていません'**
  String get voiceErrorHomeserverUrlMissing;

  /// No description provided for @voiceErrorInvalidResponse.
  ///
  /// In ja, this message translates to:
  /// **'通話サーバーの応答を解釈できませんでした'**
  String get voiceErrorInvalidResponse;

  /// No description provided for @voiceErrorRequestFailed.
  ///
  /// In ja, this message translates to:
  /// **'通話サーバーへの接続に失敗しました'**
  String get voiceErrorRequestFailed;

  /// No description provided for @voiceErrorEndpointUnsupported.
  ///
  /// In ja, this message translates to:
  /// **'このホームサーバーは通話に対応していません'**
  String get voiceErrorEndpointUnsupported;

  /// 通話サーバーの HTTP エラー
  ///
  /// In ja, this message translates to:
  /// **'通話サーバーがエラーを返しました (HTTP {status})'**
  String voiceErrorHttp(int status);

  /// No description provided for @voiceErrorNoTransport.
  ///
  /// In ja, this message translates to:
  /// **'通話サーバー（LiveKit）が見つかりませんでした'**
  String get voiceErrorNoTransport;

  /// No description provided for @voiceErrorNoAudioBackend.
  ///
  /// In ja, this message translates to:
  /// **'音声デバイスが見つかりません（PulseAudio / PipeWire またはサウンドカードが必要です）'**
  String get voiceErrorNoAudioBackend;

  /// No description provided for @voiceErrorNotLoggedIn.
  ///
  /// In ja, this message translates to:
  /// **'ログインしていません'**
  String get voiceErrorNotLoggedIn;

  /// 通話メンバーシップの維持失敗
  ///
  /// In ja, this message translates to:
  /// **'メンバーシップを維持できませんでした: {error}'**
  String voiceErrorMembershipLost(String error);

  /// SFU からの予期しない切断
  ///
  /// In ja, this message translates to:
  /// **'SFU から切断されました（{reason}）'**
  String voiceErrorSfuDisconnected(String reason);

  /// No description provided for @voiceSourceScreenShare.
  ///
  /// In ja, this message translates to:
  /// **'画面共有'**
  String get voiceSourceScreenShare;

  /// No description provided for @voiceSourceCamera.
  ///
  /// In ja, this message translates to:
  /// **'カメラ'**
  String get voiceSourceCamera;

  /// No description provided for @voiceCameraStart.
  ///
  /// In ja, this message translates to:
  /// **'カメラをオン'**
  String get voiceCameraStart;

  /// No description provided for @voiceCameraStop.
  ///
  /// In ja, this message translates to:
  /// **'カメラをオフ'**
  String get voiceCameraStop;

  /// No description provided for @voiceCameraSwitch.
  ///
  /// In ja, this message translates to:
  /// **'カメラを切り替え'**
  String get voiceCameraSwitch;

  /// No description provided for @voiceCameraSwitchConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'カメラを切り替えますか？'**
  String get voiceCameraSwitchConfirmTitle;

  /// No description provided for @voiceCameraSwitchConfirmToFront.
  ///
  /// In ja, this message translates to:
  /// **'配信中の映像がフロントカメラに切り替わります。'**
  String get voiceCameraSwitchConfirmToFront;

  /// No description provided for @voiceCameraSwitchConfirmToBack.
  ///
  /// In ja, this message translates to:
  /// **'配信中の映像がリアカメラに切り替わります。'**
  String get voiceCameraSwitchConfirmToBack;

  /// No description provided for @voiceCameraSwitchConfirmAction.
  ///
  /// In ja, this message translates to:
  /// **'切り替える'**
  String get voiceCameraSwitchConfirmAction;

  /// No description provided for @voiceCameraStartConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'カメラを配信しますか？'**
  String get voiceCameraStartConfirmTitle;

  /// No description provided for @voiceCameraStartConfirmBody.
  ///
  /// In ja, this message translates to:
  /// **'通話中の参加者にカメラの映像が配信されます。'**
  String get voiceCameraStartConfirmBody;

  /// No description provided for @voiceCameraStartConfirmAction.
  ///
  /// In ja, this message translates to:
  /// **'配信する'**
  String get voiceCameraStartConfirmAction;

  /// No description provided for @voiceCameraNotConnected.
  ///
  /// In ja, this message translates to:
  /// **'通話に接続していないためカメラを配信できません'**
  String get voiceCameraNotConnected;

  /// No description provided for @voiceCameraDisabledTooltip.
  ///
  /// In ja, this message translates to:
  /// **'設定でカメラが無効になっています'**
  String get voiceCameraDisabledTooltip;

  /// No description provided for @voiceStatusConnected.
  ///
  /// In ja, this message translates to:
  /// **'接続済み'**
  String get voiceStatusConnected;

  /// No description provided for @voiceStatusReconnecting.
  ///
  /// In ja, this message translates to:
  /// **'再接続中'**
  String get voiceStatusReconnecting;

  /// No description provided for @voiceStatusConnecting.
  ///
  /// In ja, this message translates to:
  /// **'接続中'**
  String get voiceStatusConnecting;

  /// 通話の参加人数
  ///
  /// In ja, this message translates to:
  /// **'{count}人'**
  String voiceParticipantCount(int count);

  /// 受信中の映像配信数
  ///
  /// In ja, this message translates to:
  /// **'配信 {count}件'**
  String voiceStreamCount(int count);

  /// No description provided for @voiceNoParticipants.
  ///
  /// In ja, this message translates to:
  /// **'誰も参加していません'**
  String get voiceNoParticipants;

  /// 通話に参加中の人数
  ///
  /// In ja, this message translates to:
  /// **'{count}人が参加中'**
  String voiceParticipantsActive(int count);

  /// No description provided for @voiceMembers.
  ///
  /// In ja, this message translates to:
  /// **'メンバー'**
  String get voiceMembers;

  /// 配信一覧の見出し
  ///
  /// In ja, this message translates to:
  /// **'配信中 ({count})'**
  String voiceStreamsTitle(int count);

  /// 参加者一覧の見出し
  ///
  /// In ja, this message translates to:
  /// **'参加者 ({count})'**
  String voiceParticipantsTitle(int count);

  /// 拡大表示中の他の配信と参加者の見出し
  ///
  /// In ja, this message translates to:
  /// **'その他の配信 ({streams}) ・ 参加者 ({participants})'**
  String voiceOthersAndParticipants(int streams, int participants);

  /// No description provided for @voiceZoomReset.
  ///
  /// In ja, this message translates to:
  /// **'ズームを等倍にリセット'**
  String get voiceZoomReset;

  /// No description provided for @voiceZoomHint.
  ///
  /// In ja, this message translates to:
  /// **'ドラッグで移動 ・ ダブルタップでリセット'**
  String get voiceZoomHint;

  /// No description provided for @voiceChatTooltip.
  ///
  /// In ja, this message translates to:
  /// **'この通話ルームのチャット'**
  String get voiceChatTooltip;

  /// No description provided for @voiceChatSidePaneClose.
  ///
  /// In ja, this message translates to:
  /// **'チャットサイドペインを閉じる'**
  String get voiceChatSidePaneClose;

  /// No description provided for @voiceChatSidePaneOpen.
  ///
  /// In ja, this message translates to:
  /// **'チャットサイドペインを開く'**
  String get voiceChatSidePaneOpen;

  /// No description provided for @voiceEmptyTitle.
  ///
  /// In ja, this message translates to:
  /// **'まだ誰も通話していません'**
  String get voiceEmptyTitle;

  /// No description provided for @voiceEmptyBody.
  ///
  /// In ja, this message translates to:
  /// **'参加すると、Element Call / Element X からも同じ通話に入れます。'**
  String get voiceEmptyBody;

  /// No description provided for @voiceJoinCall.
  ///
  /// In ja, this message translates to:
  /// **'通話に参加'**
  String get voiceJoinCall;

  /// No description provided for @voiceMoveToCall.
  ///
  /// In ja, this message translates to:
  /// **'この通話に移動'**
  String get voiceMoveToCall;

  /// No description provided for @voiceMute.
  ///
  /// In ja, this message translates to:
  /// **'ミュート'**
  String get voiceMute;

  /// No description provided for @voiceUnmute.
  ///
  /// In ja, this message translates to:
  /// **'ミュート解除'**
  String get voiceUnmute;

  /// No description provided for @voiceDeafen.
  ///
  /// In ja, this message translates to:
  /// **'スピーカーミュート'**
  String get voiceDeafen;

  /// No description provided for @voiceUndeafen.
  ///
  /// In ja, this message translates to:
  /// **'スピーカーミュート解除'**
  String get voiceUndeafen;

  /// No description provided for @voiceSettings.
  ///
  /// In ja, this message translates to:
  /// **'音声設定'**
  String get voiceSettings;

  /// No description provided for @voiceDisconnect.
  ///
  /// In ja, this message translates to:
  /// **'切断'**
  String get voiceDisconnect;

  /// No description provided for @voicePttSending.
  ///
  /// In ja, this message translates to:
  /// **'送信中…'**
  String get voicePttSending;

  /// No description provided for @voicePttHoldToTalk.
  ///
  /// In ja, this message translates to:
  /// **'長押しで話す (Push-to-Talk)'**
  String get voicePttHoldToTalk;

  /// No description provided for @voiceBackToChat.
  ///
  /// In ja, this message translates to:
  /// **'チャットに戻る'**
  String get voiceBackToChat;

  /// 自分自身の参加者名
  ///
  /// In ja, this message translates to:
  /// **'{name} (自分)'**
  String voiceSelfName(String name);

  /// No description provided for @voicePoorConnection.
  ///
  /// In ja, this message translates to:
  /// **'接続品質が低下しています'**
  String get voicePoorConnection;

  /// 参加者ごとの音量ポップオーバーの見出し
  ///
  /// In ja, this message translates to:
  /// **'{name} — ユーザー音量'**
  String voiceUserVolume(String name);

  /// No description provided for @voiceReset100.
  ///
  /// In ja, this message translates to:
  /// **'100% にリセット'**
  String get voiceReset100;

  /// No description provided for @voiceLocalMute.
  ///
  /// In ja, this message translates to:
  /// **'ローカルミュート（自分だけ消音）'**
  String get voiceLocalMute;

  /// No description provided for @voiceNoiseRemoval.
  ///
  /// In ja, this message translates to:
  /// **'ノイズ除去（RNNoise）'**
  String get voiceNoiseRemoval;

  /// No description provided for @voiceStreamWatch.
  ///
  /// In ja, this message translates to:
  /// **'視聴する'**
  String get voiceStreamWatch;

  /// 視聴中の配信を最小化して下部のその他の配信へ移すボタン
  ///
  /// In ja, this message translates to:
  /// **'最小化'**
  String get voiceStreamMinimize;

  /// 最小化中の配信タイルをタップしてメイン表示に戻す操作の読み上げラベル
  ///
  /// In ja, this message translates to:
  /// **'通常表示に戻す'**
  String get voiceStreamRestore;

  /// No description provided for @voiceStreamStopWatching.
  ///
  /// In ja, this message translates to:
  /// **'視聴を終了'**
  String get voiceStreamStopWatching;

  /// No description provided for @voiceStreamAudioUnmute.
  ///
  /// In ja, this message translates to:
  /// **'配信音声のミュートを解除'**
  String get voiceStreamAudioUnmute;

  /// No description provided for @voiceStreamAudioMute.
  ///
  /// In ja, this message translates to:
  /// **'この配信の音声だけミュート'**
  String get voiceStreamAudioMute;

  /// No description provided for @voiceExitFullscreen.
  ///
  /// In ja, this message translates to:
  /// **'フルスクリーンを終了'**
  String get voiceExitFullscreen;

  /// No description provided for @voiceEnterFullscreen.
  ///
  /// In ja, this message translates to:
  /// **'フルスクリーンで表示'**
  String get voiceEnterFullscreen;

  /// 配信音声の音量ポップオーバーの見出し
  ///
  /// In ja, this message translates to:
  /// **'{name} — 配信音量'**
  String voiceStreamVolume(String name);

  /// No description provided for @voiceNoStreamAudio.
  ///
  /// In ja, this message translates to:
  /// **'この配信には独立した音声トラックがありません（マイク音声は参加者タイルから調整できます）。'**
  String get voiceNoStreamAudio;

  /// No description provided for @voiceFullscreen.
  ///
  /// In ja, this message translates to:
  /// **'フルスクリーン'**
  String get voiceFullscreen;

  /// No description provided for @voiceSettingsDescription.
  ///
  /// In ja, this message translates to:
  /// **'入出力デバイス ・ VAD 入力感度 ・ Push-to-Talk ・ ノイズ抑制・入力ゲイン'**
  String get voiceSettingsDescription;

  /// No description provided for @voiceDefaultDevice.
  ///
  /// In ja, this message translates to:
  /// **'既定のデバイス'**
  String get voiceDefaultDevice;

  /// No description provided for @voiceInputDevice.
  ///
  /// In ja, this message translates to:
  /// **'入力デバイス（マイク）'**
  String get voiceInputDevice;

  /// No description provided for @voiceOutputDevice.
  ///
  /// In ja, this message translates to:
  /// **'出力デバイス（スピーカー）'**
  String get voiceOutputDevice;

  /// No description provided for @voiceInputMode.
  ///
  /// In ja, this message translates to:
  /// **'入力モード'**
  String get voiceInputMode;

  /// No description provided for @voiceInputSensitivityPrefix.
  ///
  /// In ja, this message translates to:
  /// **'入力感度（'**
  String get voiceInputSensitivityPrefix;

  /// No description provided for @voiceVadThresholdLabel.
  ///
  /// In ja, this message translates to:
  /// **'VAD ゲートしきい値'**
  String get voiceVadThresholdLabel;

  /// No description provided for @voiceInputSensitivitySuffix.
  ///
  /// In ja, this message translates to:
  /// **' / ヒステリシス 300ms）'**
  String get voiceInputSensitivitySuffix;

  /// No description provided for @voiceVadBelowThreshold.
  ///
  /// In ja, this message translates to:
  /// **'しきい値未満は送信しません（バーの色: ライム = 送信 / 黄 → 赤 = 大きすぎ）'**
  String get voiceVadBelowThreshold;

  /// No description provided for @voiceNoiseSuppression.
  ///
  /// In ja, this message translates to:
  /// **'ノイズ抑制'**
  String get voiceNoiseSuppression;

  /// No description provided for @voiceRnnoiseNote.
  ///
  /// In ja, this message translates to:
  /// **'※ マイク入力直後に RNNoise（48kHz / 10ms）を適用します（ヘッドセット推奨 ・ WebRTC AEC 無効）'**
  String get voiceRnnoiseNote;

  /// No description provided for @voiceRnnoiseWithAecNote.
  ///
  /// In ja, this message translates to:
  /// **'※ マイク入力に RNNoise（48kHz / 10ms）を適用します（WebRTC AEC と併用可）'**
  String get voiceRnnoiseWithAecNote;

  /// No description provided for @voiceEchoCancellation.
  ///
  /// In ja, this message translates to:
  /// **'エコー抑制'**
  String get voiceEchoCancellation;

  /// No description provided for @voiceRnnoiseGainDisablesAec.
  ///
  /// In ja, this message translates to:
  /// **'RNNoise / 入力ゲイン使用時は無効'**
  String get voiceRnnoiseGainDisablesAec;

  /// No description provided for @voiceWebrtcAec.
  ///
  /// In ja, this message translates to:
  /// **'WebRTC AEC'**
  String get voiceWebrtcAec;

  /// No description provided for @voiceAutoGain.
  ///
  /// In ja, this message translates to:
  /// **'自動ゲイン'**
  String get voiceAutoGain;

  /// No description provided for @voiceWebrtcAgc.
  ///
  /// In ja, this message translates to:
  /// **'WebRTC AGC'**
  String get voiceWebrtcAgc;

  /// No description provided for @voiceOtherUsersNoiseDefault.
  ///
  /// In ja, this message translates to:
  /// **'他ユーザーのノイズ除去（既定）'**
  String get voiceOtherUsersNoiseDefault;

  /// No description provided for @voiceOtherUsersNoiseDefaultSub.
  ///
  /// In ja, this message translates to:
  /// **'RNNoise（通話中の右クリックでユーザーごとに変更可）'**
  String get voiceOtherUsersNoiseDefaultSub;

  /// No description provided for @voiceJoinInitialState.
  ///
  /// In ja, this message translates to:
  /// **'通話参加時の初期状態'**
  String get voiceJoinInitialState;

  /// No description provided for @voiceJoinSpeakerMuted.
  ///
  /// In ja, this message translates to:
  /// **'スピーカーミュート（マイクもミュート）'**
  String get voiceJoinSpeakerMuted;

  /// No description provided for @voiceJoinMicMuted.
  ///
  /// In ja, this message translates to:
  /// **'マイクミュート'**
  String get voiceJoinMicMuted;

  /// No description provided for @voiceJoinNone.
  ///
  /// In ja, this message translates to:
  /// **'ミュートなし'**
  String get voiceJoinNone;

  /// No description provided for @voiceInputModeVad.
  ///
  /// In ja, this message translates to:
  /// **'音声検出 (VAD)'**
  String get voiceInputModeVad;

  /// No description provided for @voiceInputModePtt.
  ///
  /// In ja, this message translates to:
  /// **'プッシュトゥトーク (PTT)'**
  String get voiceInputModePtt;

  /// No description provided for @voiceRnnoiseNotSupported.
  ///
  /// In ja, this message translates to:
  /// **'このプラットフォームでは RNNoise に対応していません'**
  String get voiceRnnoiseNotSupported;

  /// No description provided for @voiceOff.
  ///
  /// In ja, this message translates to:
  /// **'オフ'**
  String get voiceOff;

  /// No description provided for @voiceNoiseSuppressionWebrtc.
  ///
  /// In ja, this message translates to:
  /// **'ノイズ抑制 (WebRTC)'**
  String get voiceNoiseSuppressionWebrtc;

  /// No description provided for @voiceMicGain.
  ///
  /// In ja, this message translates to:
  /// **'マイク入力ゲイン'**
  String get voiceMicGain;

  /// No description provided for @voiceSoundEffectVolume.
  ///
  /// In ja, this message translates to:
  /// **'効果音の音量'**
  String get voiceSoundEffectVolume;

  /// No description provided for @voiceResetGain.
  ///
  /// In ja, this message translates to:
  /// **'0.0 dB にリセット'**
  String get voiceResetGain;

  /// No description provided for @voiceMicGainUnsupported.
  ///
  /// In ja, this message translates to:
  /// **'※ マイク入力ゲインは現在 Linux / Windows のみ対応しています'**
  String get voiceMicGainUnsupported;

  /// No description provided for @voiceCameraSettingsTitle.
  ///
  /// In ja, this message translates to:
  /// **'カメラ設定'**
  String get voiceCameraSettingsTitle;

  /// No description provided for @voiceCameraSettingsDescription.
  ///
  /// In ja, this message translates to:
  /// **'カメラ配信に使用するカメラと画質を設定します。'**
  String get voiceCameraSettingsDescription;

  /// No description provided for @voiceCameraBackTitle.
  ///
  /// In ja, this message translates to:
  /// **'リアカメラ'**
  String get voiceCameraBackTitle;

  /// No description provided for @voiceCameraBackSub.
  ///
  /// In ja, this message translates to:
  /// **'背面カメラでの配信を有効にする'**
  String get voiceCameraBackSub;

  /// No description provided for @voiceCameraFrontTitle.
  ///
  /// In ja, this message translates to:
  /// **'フロントカメラ'**
  String get voiceCameraFrontTitle;

  /// No description provided for @voiceCameraFrontSub.
  ///
  /// In ja, this message translates to:
  /// **'前面カメラでの配信を有効にする'**
  String get voiceCameraFrontSub;

  /// No description provided for @voiceCameraDefaultFacingTitle.
  ///
  /// In ja, this message translates to:
  /// **'初期カメラの向き'**
  String get voiceCameraDefaultFacingTitle;

  /// No description provided for @voiceCameraFacingBack.
  ///
  /// In ja, this message translates to:
  /// **'リア'**
  String get voiceCameraFacingBack;

  /// No description provided for @voiceCameraFacingFront.
  ///
  /// In ja, this message translates to:
  /// **'フロント'**
  String get voiceCameraFacingFront;

  /// No description provided for @voiceCameraAllDisabledHint.
  ///
  /// In ja, this message translates to:
  /// **'すべてのカメラが無効のため配信できません'**
  String get voiceCameraAllDisabledHint;

  /// No description provided for @voiceCameraQualitySectionTitle.
  ///
  /// In ja, this message translates to:
  /// **'配信画質'**
  String get voiceCameraQualitySectionTitle;

  /// No description provided for @voiceCameraNetworkWifi.
  ///
  /// In ja, this message translates to:
  /// **'Wi-Fi（有線を含む）'**
  String get voiceCameraNetworkWifi;

  /// No description provided for @voiceCameraNetworkMobile.
  ///
  /// In ja, this message translates to:
  /// **'モバイル回線'**
  String get voiceCameraNetworkMobile;

  /// No description provided for @voiceCameraResolutionTitle.
  ///
  /// In ja, this message translates to:
  /// **'解像度'**
  String get voiceCameraResolutionTitle;

  /// No description provided for @voiceCameraResolution480.
  ///
  /// In ja, this message translates to:
  /// **'480p'**
  String get voiceCameraResolution480;

  /// No description provided for @voiceCameraResolution720.
  ///
  /// In ja, this message translates to:
  /// **'720p'**
  String get voiceCameraResolution720;

  /// No description provided for @voiceCameraResolution1080.
  ///
  /// In ja, this message translates to:
  /// **'1080p'**
  String get voiceCameraResolution1080;

  /// No description provided for @voiceCameraBitrateTitle.
  ///
  /// In ja, this message translates to:
  /// **'ビットレート'**
  String get voiceCameraBitrateTitle;

  /// ビットレートの表示形式（例: 3000 kbps）
  ///
  /// In ja, this message translates to:
  /// **'{value} kbps'**
  String voiceCameraBitrateValue(int value);

  /// No description provided for @voiceCameraWifiHint.
  ///
  /// In ja, this message translates to:
  /// **'Wi-Fi（有線を含む）接続時の配信に適用されます'**
  String get voiceCameraWifiHint;

  /// No description provided for @voiceCameraMobileHint.
  ///
  /// In ja, this message translates to:
  /// **'モバイル回線（4G / 5G 等）での配信に適用されます'**
  String get voiceCameraMobileHint;

  /// No description provided for @voiceCameraQualityApplyNote.
  ///
  /// In ja, this message translates to:
  /// **'接続中の回線（Wi-Fi / モバイル）に応じて自動切替され、ビットレートは配信中も即時反映されます。解像度の変更は次回カメラ開始時から有効になります。'**
  String get voiceCameraQualityApplyNote;

  /// No description provided for @voiceCameraQualityApplyNoteWifiOnly.
  ///
  /// In ja, this message translates to:
  /// **'ビットレートは配信中も即時反映されます。解像度の変更は次回カメラ開始時から有効になります。'**
  String get voiceCameraQualityApplyNoteWifiOnly;

  /// No description provided for @voiceCameraBackgroundNote.
  ///
  /// In ja, this message translates to:
  /// **'バックグラウンド遷移時はカメラを自動停止し、音声通話のみ継続します。'**
  String get voiceCameraBackgroundNote;

  /// No description provided for @voiceErrorCameraDisabled.
  ///
  /// In ja, this message translates to:
  /// **'設定でカメラが無効になっています'**
  String get voiceErrorCameraDisabled;

  /// No description provided for @voiceErrorCameraPermissionDenied.
  ///
  /// In ja, this message translates to:
  /// **'カメラの権限が許可されていません'**
  String get voiceErrorCameraPermissionDenied;

  /// No description provided for @voiceErrorCameraUnavailable.
  ///
  /// In ja, this message translates to:
  /// **'利用可能なカメラが見つかりません'**
  String get voiceErrorCameraUnavailable;

  /// No description provided for @voiceErrorCameraPublishFailed.
  ///
  /// In ja, this message translates to:
  /// **'カメラ配信の開始に失敗しました'**
  String get voiceErrorCameraPublishFailed;

  /// No description provided for @voiceErrorCameraSwitchFailed.
  ///
  /// In ja, this message translates to:
  /// **'カメラの切り替えに失敗しました'**
  String get voiceErrorCameraSwitchFailed;

  /// No description provided for @voiceErrorScreenShareCancelled.
  ///
  /// In ja, this message translates to:
  /// **'画面共有がキャンセルされました'**
  String get voiceErrorScreenShareCancelled;

  /// No description provided for @voiceErrorScreenSharePermissionDenied.
  ///
  /// In ja, this message translates to:
  /// **'画面共有の権限が許可されていません'**
  String get voiceErrorScreenSharePermissionDenied;

  /// No description provided for @voiceErrorScreenShareSourceNotFound.
  ///
  /// In ja, this message translates to:
  /// **'共有する画面が見つかりません'**
  String get voiceErrorScreenShareSourceNotFound;

  /// No description provided for @voiceErrorScreenShareUnavailable.
  ///
  /// In ja, this message translates to:
  /// **'画面共有を開始できません'**
  String get voiceErrorScreenShareUnavailable;

  /// No description provided for @voiceErrorScreenSharePublishFailed.
  ///
  /// In ja, this message translates to:
  /// **'画面共有の配信に失敗しました'**
  String get voiceErrorScreenSharePublishFailed;

  /// No description provided for @voiceErrorScreenShareCodecUnsupported.
  ///
  /// In ja, this message translates to:
  /// **'配信サーバーがその映像コーデックを許可していないため、そのまま配信できませんでした'**
  String get voiceErrorScreenShareCodecUnsupported;

  /// No description provided for @voiceErrorScreenSharePeerDisconnected.
  ///
  /// In ja, this message translates to:
  /// **'OBS の配信が終わりました'**
  String get voiceErrorScreenSharePeerDisconnected;

  /// No description provided for @voiceScreenSharePickerTitle.
  ///
  /// In ja, this message translates to:
  /// **'画面を共有'**
  String get voiceScreenSharePickerTitle;

  /// No description provided for @voiceScreenShareStart.
  ///
  /// In ja, this message translates to:
  /// **'画面共有を開始'**
  String get voiceScreenShareStart;

  /// No description provided for @voiceScreenShareStop.
  ///
  /// In ja, this message translates to:
  /// **'画面共有を停止'**
  String get voiceScreenShareStop;

  /// 共有中のソース名を含む画面共有停止ボタンのツールチップ
  ///
  /// In ja, this message translates to:
  /// **'画面共有を停止（{source}）'**
  String voiceScreenShareStopWithSource(String source);

  /// No description provided for @voiceScreenShareNotConnected.
  ///
  /// In ja, this message translates to:
  /// **'通話に接続していないため画面共有を開始できません'**
  String get voiceScreenShareNotConnected;

  /// No description provided for @voiceScreenShareSettingsTitle.
  ///
  /// In ja, this message translates to:
  /// **'画面共有設定'**
  String get voiceScreenShareSettingsTitle;

  /// No description provided for @voiceScreenShareSettingsDescription.
  ///
  /// In ja, this message translates to:
  /// **'共有する画面の解像度や画質を設定します'**
  String get voiceScreenShareSettingsDescription;

  /// No description provided for @voiceScreenShareTabScreens.
  ///
  /// In ja, this message translates to:
  /// **'画面'**
  String get voiceScreenShareTabScreens;

  /// No description provided for @voiceScreenShareTabWindows.
  ///
  /// In ja, this message translates to:
  /// **'ウィンドウ'**
  String get voiceScreenShareTabWindows;

  /// No description provided for @voiceScreenShareReload.
  ///
  /// In ja, this message translates to:
  /// **'キャプチャ元を再読み込み'**
  String get voiceScreenShareReload;

  /// No description provided for @voiceScreenShareEmptyScreens.
  ///
  /// In ja, this message translates to:
  /// **'共有できる画面が見つかりません'**
  String get voiceScreenShareEmptyScreens;

  /// No description provided for @voiceScreenShareEmptyWindows.
  ///
  /// In ja, this message translates to:
  /// **'共有できるウィンドウが見つかりません'**
  String get voiceScreenShareEmptyWindows;

  /// No description provided for @voiceScreenShareNativePickerHint.
  ///
  /// In ja, this message translates to:
  /// **'「共有する画面を選択」を押してシステムのダイアログから画面やウィンドウを選んでください'**
  String get voiceScreenShareNativePickerHint;

  /// No description provided for @voiceScreenShareSelectNativeAction.
  ///
  /// In ja, this message translates to:
  /// **'共有する画面を選択'**
  String get voiceScreenShareSelectNativeAction;

  /// No description provided for @voiceScreenShareReselectNativeAction.
  ///
  /// In ja, this message translates to:
  /// **'画面を選び直す'**
  String get voiceScreenShareReselectNativeAction;

  /// No description provided for @voiceScreenShareNativeSelected.
  ///
  /// In ja, this message translates to:
  /// **'共有する画面を選択済みです'**
  String get voiceScreenShareNativeSelected;

  /// No description provided for @voiceScreenShareSourcesError.
  ///
  /// In ja, this message translates to:
  /// **'共有できる画面を取得できません'**
  String get voiceScreenShareSourcesError;

  /// No description provided for @voiceScreenShareStartAction.
  ///
  /// In ja, this message translates to:
  /// **'共有を開始'**
  String get voiceScreenShareStartAction;

  /// No description provided for @voiceScreenShareRetry.
  ///
  /// In ja, this message translates to:
  /// **'再試行'**
  String get voiceScreenShareRetry;

  /// No description provided for @voiceScreenShareQuickSettingsTitle.
  ///
  /// In ja, this message translates to:
  /// **'開始前の設定'**
  String get voiceScreenShareQuickSettingsTitle;

  /// No description provided for @voiceScreenShareResolutionTitle.
  ///
  /// In ja, this message translates to:
  /// **'解像度'**
  String get voiceScreenShareResolutionTitle;

  /// No description provided for @voiceScreenShareResolutionSource.
  ///
  /// In ja, this message translates to:
  /// **'元の解像度'**
  String get voiceScreenShareResolutionSource;

  /// No description provided for @voiceScreenShareResolution720.
  ///
  /// In ja, this message translates to:
  /// **'720p'**
  String get voiceScreenShareResolution720;

  /// No description provided for @voiceScreenShareResolution1080.
  ///
  /// In ja, this message translates to:
  /// **'1080p'**
  String get voiceScreenShareResolution1080;

  /// No description provided for @voiceScreenShareResolution1440.
  ///
  /// In ja, this message translates to:
  /// **'1440p'**
  String get voiceScreenShareResolution1440;

  /// No description provided for @voiceScreenShareResolution480.
  ///
  /// In ja, this message translates to:
  /// **'480p'**
  String get voiceScreenShareResolution480;

  /// No description provided for @voiceScreenShareResolution2160.
  ///
  /// In ja, this message translates to:
  /// **'2160p（4K）'**
  String get voiceScreenShareResolution2160;

  /// No description provided for @voiceScreenShareFpsTitle.
  ///
  /// In ja, this message translates to:
  /// **'フレームレート'**
  String get voiceScreenShareFpsTitle;

  /// 画面共有のフレームレートの現在値（ピッカー・設定画面）
  ///
  /// In ja, this message translates to:
  /// **'{value} fps'**
  String voiceScreenShareFpsValue(int value);

  /// No description provided for @voiceScreenShareBitrateTitle.
  ///
  /// In ja, this message translates to:
  /// **'ビットレート'**
  String get voiceScreenShareBitrateTitle;

  /// 画面共有のビットレートの現在値（ピッカー・設定画面）
  ///
  /// In ja, this message translates to:
  /// **'{value} kbps'**
  String voiceScreenShareBitrateValue(int value);

  /// No description provided for @voiceScreenShareBitrateAutoAction.
  ///
  /// In ja, this message translates to:
  /// **'おまかせ'**
  String get voiceScreenShareBitrateAutoAction;

  /// 画面共有のビットレートおまかせボタンのツールチップ
  ///
  /// In ja, this message translates to:
  /// **'解像度・フレームレート・コーデックに合わせた推奨値（{value} kbps）に設定します'**
  String voiceScreenShareBitrateAutoTooltip(int value);

  /// No description provided for @voiceScreenShareAudioTitle.
  ///
  /// In ja, this message translates to:
  /// **'システム音声を共有'**
  String get voiceScreenShareAudioTitle;

  /// No description provided for @voiceScreenShareAudioSub.
  ///
  /// In ja, this message translates to:
  /// **'PC で再生している音も一緒に配信します'**
  String get voiceScreenShareAudioSub;

  /// No description provided for @voiceScreenShareCursorTitle.
  ///
  /// In ja, this message translates to:
  /// **'カーソルを表示'**
  String get voiceScreenShareCursorTitle;

  /// No description provided for @voiceScreenShareCursorSub.
  ///
  /// In ja, this message translates to:
  /// **'共有映像にマウスカーソルを含めます'**
  String get voiceScreenShareCursorSub;

  /// No description provided for @voiceScreenShareApplyNote.
  ///
  /// In ja, this message translates to:
  /// **'解像度・システム音声・カーソル・コーデックとフレームレートの引き上げは次回の共有開始時、ビットレートとフレームレートの引き下げは配信中にも反映されます'**
  String get voiceScreenShareApplyNote;

  /// No description provided for @voiceScreenShareCodecTitle.
  ///
  /// In ja, this message translates to:
  /// **'コーデック'**
  String get voiceScreenShareCodecTitle;

  /// No description provided for @voiceScreenShareCodecNote.
  ///
  /// In ja, this message translates to:
  /// **'どれも CPU でエンコードします。VP9 は同じビットレートでも VP8 よりきれいになりやすい代わりに、CPU の負荷が上がります。サーバーが対応していないコーデックは自動で別のコーデックに切り替わります'**
  String get voiceScreenShareCodecNote;

  /// No description provided for @voiceWhipTab.
  ///
  /// In ja, this message translates to:
  /// **'OBS (WHIP)'**
  String get voiceWhipTab;

  /// No description provided for @voiceWhipIdle.
  ///
  /// In ja, this message translates to:
  /// **'OBS の配信開始を待っています'**
  String get voiceWhipIdle;

  /// No description provided for @voiceWhipConnecting.
  ///
  /// In ja, this message translates to:
  /// **'OBS に接続しています'**
  String get voiceWhipConnecting;

  /// No description provided for @voiceWhipConnected.
  ///
  /// In ja, this message translates to:
  /// **'接続済み。最初のキーフレームを待機中です'**
  String get voiceWhipConnected;

  /// No description provided for @voiceWhipStreaming.
  ///
  /// In ja, this message translates to:
  /// **'OBS から映像を受信中'**
  String get voiceWhipStreaming;

  /// No description provided for @voiceWhipStatResolution.
  ///
  /// In ja, this message translates to:
  /// **'解像度'**
  String get voiceWhipStatResolution;

  /// WHIP リレーが転送した受信フレーム数
  ///
  /// In ja, this message translates to:
  /// **'受信フレーム'**
  String get voiceWhipStatFrames;

  /// WHIP リレーが転送したキーフレーム数
  ///
  /// In ja, this message translates to:
  /// **'キーフレーム'**
  String get voiceWhipStatKeyFrames;

  /// No description provided for @voiceWhipStatCodec.
  ///
  /// In ja, this message translates to:
  /// **'コーデック'**
  String get voiceWhipStatCodec;

  /// No description provided for @voiceWhipStatAudio.
  ///
  /// In ja, this message translates to:
  /// **'音声'**
  String get voiceWhipStatAudio;

  /// LiveKit への配信で実際に使われているコーデック
  ///
  /// In ja, this message translates to:
  /// **'配信コーデック'**
  String get voiceWhipStatSendCodec;

  /// LiveKit 配信側の libwebrtc エンコーダー実装名
  ///
  /// In ja, this message translates to:
  /// **'配信エンコーダー'**
  String get voiceWhipStatSendEncoder;

  /// LiveKit へ送信済みの映像フレーム数
  ///
  /// In ja, this message translates to:
  /// **'送信フレーム'**
  String get voiceWhipStatSendFrames;

  /// LiveKit 配信側の直近フレームレート
  ///
  /// In ja, this message translates to:
  /// **'配信 FPS'**
  String get voiceWhipStatSendFps;

  /// リレーが受信したが配信側に送信されなかったフレーム数 (受信 - 送信)
  ///
  /// In ja, this message translates to:
  /// **'未送信フレーム'**
  String get voiceWhipStatSendGap;

  /// 配信側が視聴側 (SFU 経由) から受けた PLI 数
  ///
  /// In ja, this message translates to:
  /// **'PLI 受信'**
  String get voiceWhipStatSendPli;

  /// 配信側が視聴側 (SFU 経由) から受けた FIR 数
  ///
  /// In ja, this message translates to:
  /// **'FIR 受信'**
  String get voiceWhipStatSendFir;

  /// 配信側が視聴側 (SFU 経由) から受けた NACK 数
  ///
  /// In ja, this message translates to:
  /// **'NACK 受信'**
  String get voiceWhipStatSendNack;

  /// RTX で再送したパケット数
  ///
  /// In ja, this message translates to:
  /// **'再送パケット'**
  String get voiceWhipStatSendRetx;

  /// 単一フレームとして異常に大きく送信されたフレーム数
  ///
  /// In ja, this message translates to:
  /// **'超大型フレーム'**
  String get voiceWhipStatSendHugeFrames;

  /// 配信側のエンコーダーへ提示されている目標ビットレート
  ///
  /// In ja, this message translates to:
  /// **'目標ビットレート'**
  String get voiceWhipStatSendTargetBitrate;

  /// LiveKit 配信側の統計 (outbound-rtp) が読めないときの補足
  ///
  /// In ja, this message translates to:
  /// **'配信側の統計が読めません (共有が開始されていないか、停止中です)'**
  String get voiceWhipSendStatsMissing;

  /// No description provided for @voiceWhipAudioYes.
  ///
  /// In ja, this message translates to:
  /// **'あり'**
  String get voiceWhipAudioYes;

  /// No description provided for @voiceWhipAudioNo.
  ///
  /// In ja, this message translates to:
  /// **'なし'**
  String get voiceWhipAudioNo;

  /// No description provided for @voiceWhipNoAudioNote.
  ///
  /// In ja, this message translates to:
  /// **'音声なしで共有します（OBS が音声を送っていないか、音声のリレーを作れませんでした）'**
  String get voiceWhipNoAudioNote;

  /// OBS にキーフレームを要求するボタン
  ///
  /// In ja, this message translates to:
  /// **'キーフレームを要求'**
  String get voiceWhipRequestKeyFrame;

  /// WHIP パススルーのリレーでフレームが捨てられている警告
  ///
  /// In ja, this message translates to:
  /// **'リレーで {dropped} フレームが破棄されています'**
  String voiceWhipDroppedWarning(int dropped);

  /// No description provided for @voiceWhipEndedStopped.
  ///
  /// In ja, this message translates to:
  /// **'OBS 入力を終了しました'**
  String get voiceWhipEndedStopped;

  /// No description provided for @voiceWhipEndedConnectionFailed.
  ///
  /// In ja, this message translates to:
  /// **'OBS との接続が切れました'**
  String get voiceWhipEndedConnectionFailed;

  /// No description provided for @voiceWhipEndedAudioFailed.
  ///
  /// In ja, this message translates to:
  /// **'OBS の音声を中継できませんでした。音声なしで共有します'**
  String get voiceWhipEndedAudioFailed;

  /// No description provided for @voiceWhipEndedSetupFailed.
  ///
  /// In ja, this message translates to:
  /// **'OBS とのセッション確立に失敗しました'**
  String get voiceWhipEndedSetupFailed;

  /// WHIP サーバーのポート競合エラー
  ///
  /// In ja, this message translates to:
  /// **'ポート {port} はすでに使われています'**
  String voiceWhipErrorPortInUse(int port);

  /// No description provided for @voiceWhipSettingsTitle.
  ///
  /// In ja, this message translates to:
  /// **'OBS 入力 (WHIP)'**
  String get voiceWhipSettingsTitle;

  /// No description provided for @voiceWhipSettingsDescription.
  ///
  /// In ja, this message translates to:
  /// **'OBS の WHIP 配信を受け取り、再エンコードせずに画面共有として中継します'**
  String get voiceWhipSettingsDescription;

  /// No description provided for @voiceWhipUrlTitle.
  ///
  /// In ja, this message translates to:
  /// **'WHIP URL'**
  String get voiceWhipUrlTitle;

  /// No description provided for @voiceWhipTokenTitle.
  ///
  /// In ja, this message translates to:
  /// **'ベアラートークン'**
  String get voiceWhipTokenTitle;

  /// No description provided for @voiceWhipTokenRegenerate.
  ///
  /// In ja, this message translates to:
  /// **'トークンを作り直す'**
  String get voiceWhipTokenRegenerate;

  /// No description provided for @voiceWhipTokenRegenerateNote.
  ///
  /// In ja, this message translates to:
  /// **'作り直したあとは OBS 側にも貼り直しが必要です'**
  String get voiceWhipTokenRegenerateNote;

  /// No description provided for @voiceWhipTokenCopied.
  ///
  /// In ja, this message translates to:
  /// **'トークンをコピーしました'**
  String get voiceWhipTokenCopied;

  /// No description provided for @voiceWhipPortTitle.
  ///
  /// In ja, this message translates to:
  /// **'ポート'**
  String get voiceWhipPortTitle;

  /// No description provided for @voiceWhipPortSave.
  ///
  /// In ja, this message translates to:
  /// **'ポートを保存'**
  String get voiceWhipPortSave;

  /// WHIP の待受けを 0.0.0.0 へ広げるチェックボックス
  ///
  /// In ja, this message translates to:
  /// **'他のPCからの接続を受け入れる'**
  String get voiceWhipAllowRemote;

  /// WHIP サーバーの待受け中表示
  ///
  /// In ja, this message translates to:
  /// **'{host}:{port} で待ち受けています'**
  String voiceWhipListening(String host, int port);

  /// No description provided for @voiceWhipNotListening.
  ///
  /// In ja, this message translates to:
  /// **'WHIP サーバーは待機していません。通話中に OBS (WHIP) タブを開いている間だけ待ち受けます'**
  String get voiceWhipNotListening;

  /// No description provided for @voiceWhipRecommendedTitle.
  ///
  /// In ja, this message translates to:
  /// **'OBS の推奨設定'**
  String get voiceWhipRecommendedTitle;

  /// No description provided for @voiceWhipRecommendedBody.
  ///
  /// In ja, this message translates to:
  /// **'配信サービス: WHIP / 映像: H.264 か AV1 (CBR、キーフレーム間隔 1〜2 秒、ビットレートとフレームレートは OBS に準拠) / 音声: Opus'**
  String get voiceWhipRecommendedBody;

  /// No description provided for @voiceWhipPreviewTitle.
  ///
  /// In ja, this message translates to:
  /// **'OBS 入力のプレビュー'**
  String get voiceWhipPreviewTitle;

  /// No description provided for @voiceWhipPreviewSub.
  ///
  /// In ja, this message translates to:
  /// **'OBS の配信開始待ちと共有中の自分のタイルで受信映像を表示します。表示中はデコードするため CPU を使います'**
  String get voiceWhipPreviewSub;

  /// No description provided for @voiceWhipPreviewOff.
  ///
  /// In ja, this message translates to:
  /// **'プレビューは設定でオフになっています'**
  String get voiceWhipPreviewOff;

  /// No description provided for @voiceWhipPreviewWaiting.
  ///
  /// In ja, this message translates to:
  /// **'OBS の配信を待っています'**
  String get voiceWhipPreviewWaiting;

  /// No description provided for @voiceWhipPreviewStarting.
  ///
  /// In ja, this message translates to:
  /// **'最初のフレームを待機中'**
  String get voiceWhipPreviewStarting;

  /// No description provided for @voiceWhipPreviewFailed.
  ///
  /// In ja, this message translates to:
  /// **'プレビューを開始できませんでした'**
  String get voiceWhipPreviewFailed;

  /// 画面共有設定の WHIP 統計節
  ///
  /// In ja, this message translates to:
  /// **'統計'**
  String get voiceWhipStatsTitle;

  /// WHIP 統計節の説明
  ///
  /// In ja, this message translates to:
  /// **'WHIP セッション中は受信と配信のカウンタを定期的に読み直します'**
  String get voiceWhipStatsDescription;

  /// WHIP 統計がまだ取得できないときの表示
  ///
  /// In ja, this message translates to:
  /// **'統計はまだありません'**
  String get voiceWhipNoStats;

  /// No description provided for @voicePttShortcut.
  ///
  /// In ja, this message translates to:
  /// **'PTT ショートカット'**
  String get voicePttShortcut;

  /// No description provided for @voicePttPressKey.
  ///
  /// In ja, this message translates to:
  /// **'キーを押してください…'**
  String get voicePttPressKey;

  /// No description provided for @voicePttAndroidNote.
  ///
  /// In ja, this message translates to:
  /// **'※ Android では通話画面の PTT ボタンを使います'**
  String get voicePttAndroidNote;

  /// No description provided for @voicePttWaylandNote.
  ///
  /// In ja, this message translates to:
  /// **'※ Wayland ではアプリにフォーカスがあるときのみ動作します'**
  String get voicePttWaylandNote;

  /// No description provided for @voicePttGlobalNote.
  ///
  /// In ja, this message translates to:
  /// **'※ 他のアプリを使っていても動作します（グローバルホットキー）'**
  String get voicePttGlobalNote;

  /// 通話中のトレイアイコンのツールチップ
  ///
  /// In ja, this message translates to:
  /// **'{appName} — 通話中: {roomName}'**
  String trayTooltipInCall(String appName, String roomName);

  /// トレイメニューのウィンドウ表示項目
  ///
  /// In ja, this message translates to:
  /// **'{appName} を表示'**
  String trayShowApp(String appName);

  /// トレイメニューに出す通話中のルーム名
  ///
  /// In ja, this message translates to:
  /// **'通話中: {roomName}'**
  String trayInCall(String roomName);

  /// No description provided for @trayMuteMic.
  ///
  /// In ja, this message translates to:
  /// **'マイクをミュート'**
  String get trayMuteMic;

  /// No description provided for @trayDisconnect.
  ///
  /// In ja, this message translates to:
  /// **'通話を切断'**
  String get trayDisconnect;

  /// No description provided for @trayQuit.
  ///
  /// In ja, this message translates to:
  /// **'終了'**
  String get trayQuit;

  /// Linux 通知の既定アクション名
  ///
  /// In ja, this message translates to:
  /// **'開く'**
  String get notificationLinuxOpenAction;

  /// 暗号化メッセージの通知本文
  ///
  /// In ja, this message translates to:
  /// **'暗号化されたメッセージ'**
  String get notificationEncryptedBody;

  /// Android の DM 通知チャンネル名
  ///
  /// In ja, this message translates to:
  /// **'ダイレクトメッセージ'**
  String get notificationChannelDirect;

  /// Android のグループ通知チャンネル名
  ///
  /// In ja, this message translates to:
  /// **'メッセージ'**
  String get notificationChannelMessages;

  /// グループの通知タイトル
  ///
  /// In ja, this message translates to:
  /// **'{sender}（#{roomName}）'**
  String notificationGroupTitle(String sender, String roomName);

  /// Android 通話中フォアグラウンドサービス通知のタイトル
  ///
  /// In ja, this message translates to:
  /// **'通話中'**
  String get callNotificationTitle;

  /// Android 通話通知チャンネル名
  ///
  /// In ja, this message translates to:
  /// **'通話'**
  String get callNotificationChannelName;

  /// Android 通話通知チャンネルの説明
  ///
  /// In ja, this message translates to:
  /// **'通話中に表示されます'**
  String get callNotificationChannelDescription;

  /// No description provided for @callNotificationUnmute.
  ///
  /// In ja, this message translates to:
  /// **'ミュート解除'**
  String get callNotificationUnmute;

  /// No description provided for @callNotificationMute.
  ///
  /// In ja, this message translates to:
  /// **'ミュート'**
  String get callNotificationMute;

  /// No description provided for @callNotificationDisconnect.
  ///
  /// In ja, this message translates to:
  /// **'切断'**
  String get callNotificationDisconnect;

  /// 通話通知の本文（ルーム名）
  ///
  /// In ja, this message translates to:
  /// **'#{roomName}'**
  String callNotificationRoom(String roomName);

  /// 通話通知の本文（ルーム名・ミュート中）
  ///
  /// In ja, this message translates to:
  /// **'#{roomName}（ミュート中）'**
  String callNotificationRoomMuted(String roomName);

  /// ボイスルームの通話への参加をタイムラインに表示する
  ///
  /// In ja, this message translates to:
  /// **'{who} がボイスチャットに参加しました'**
  String chatVoiceChatJoined(String who);

  /// ボイスルームの通話からの退出をタイムラインに表示する
  ///
  /// In ja, this message translates to:
  /// **'{who} がボイスチャットから退出しました'**
  String chatVoiceChatLeft(String who);

  /// DM などの通話への参加をタイムラインに表示する
  ///
  /// In ja, this message translates to:
  /// **'{who} が通話に参加しました'**
  String chatCallJoined(String who);

  /// DM などの通話からの退出をタイムラインに表示する
  ///
  /// In ja, this message translates to:
  /// **'{who} が通話から退出しました'**
  String chatCallLeft(String who);

  /// No description provided for @voiceSettingsBackgroundCallTitle.
  ///
  /// In ja, this message translates to:
  /// **'バックグラウンド・スリープ中の通話'**
  String get voiceSettingsBackgroundCallTitle;

  /// No description provided for @voiceSettingsBatteryExempt.
  ///
  /// In ja, this message translates to:
  /// **'バッテリーの最適化は除外されています（スリープ中も通話が安定します）'**
  String get voiceSettingsBatteryExempt;

  /// No description provided for @voiceSettingsBatteryNotExempt.
  ///
  /// In ja, this message translates to:
  /// **'バッテリーの最適化が有効です。長時間のスリープ中に通話が切れる場合は「制限なし」に設定してください'**
  String get voiceSettingsBatteryNotExempt;

  /// No description provided for @voiceSettingsBatteryChecking.
  ///
  /// In ja, this message translates to:
  /// **'確認中…'**
  String get voiceSettingsBatteryChecking;

  /// No description provided for @voiceSettingsOpenBatterySettings.
  ///
  /// In ja, this message translates to:
  /// **'バッテリー設定を開く'**
  String get voiceSettingsOpenBatterySettings;

  /// No description provided for @updateBuildDev.
  ///
  /// In ja, this message translates to:
  /// **'開発ビルド'**
  String get updateBuildDev;

  /// CI ビルド番号のみの表示
  ///
  /// In ja, this message translates to:
  /// **'ビルド {number}'**
  String updateBuildNumber(int number);

  /// CI ビルド番号と短縮コミットハッシュの表示
  ///
  /// In ja, this message translates to:
  /// **'ビルド {number}（{sha}）'**
  String updateBuildNumberWithSha(int number, String sha);

  /// 画面上部のアップデート通知バナーの本文
  ///
  /// In ja, this message translates to:
  /// **'新しい Nightly ビルドがあります: {buildNumber}'**
  String updateBannerAvailable(int buildNumber);

  /// No description provided for @updateBannerOpenCompact.
  ///
  /// In ja, this message translates to:
  /// **'開く'**
  String get updateBannerOpenCompact;

  /// No description provided for @updateOpenDownloadPage.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロードページを開く'**
  String get updateOpenDownloadPage;

  /// No description provided for @updateBannerDismissTooltip.
  ///
  /// In ja, this message translates to:
  /// **'このビルドの通知を閉じる'**
  String get updateBannerDismissTooltip;

  /// No description provided for @settingsUpdateDescription.
  ///
  /// In ja, this message translates to:
  /// **'GitHub Releases の Nightly ビルドを確かめて、新しければ知らせます'**
  String get settingsUpdateDescription;

  /// No description provided for @settingsUpdateStatusDevBuild.
  ///
  /// In ja, this message translates to:
  /// **'Nightly ビルドではないため、新しいビルドは確かめません。'**
  String get settingsUpdateStatusDevBuild;

  /// No description provided for @settingsUpdateStatusDisabled.
  ///
  /// In ja, this message translates to:
  /// **'新しいビルドを確かめない設定になっています。'**
  String get settingsUpdateStatusDisabled;

  /// No description provided for @settingsUpdateStatusChecking.
  ///
  /// In ja, this message translates to:
  /// **'確かめています…'**
  String get settingsUpdateStatusChecking;

  /// 設定画面でのアップデート確認失敗メッセージ
  ///
  /// In ja, this message translates to:
  /// **'確かめられませんでした: {error}'**
  String settingsUpdateStatusFailed(String error);

  /// No description provided for @settingsUpdateStatusUnchecked.
  ///
  /// In ja, this message translates to:
  /// **'まだ確かめていません。'**
  String get settingsUpdateStatusUnchecked;

  /// 設定画面で新しい Nightly ビルドが見つかったときのメッセージ
  ///
  /// In ja, this message translates to:
  /// **'新しい Nightly ビルドがあります: {buildNumber}（{sha}）'**
  String settingsUpdateStatusAvailable(int buildNumber, String sha);

  /// No description provided for @settingsUpdateStatusUpToDate.
  ///
  /// In ja, this message translates to:
  /// **'最新のビルドです。'**
  String get settingsUpdateStatusUpToDate;

  /// No description provided for @settingsUpdateCheckNow.
  ///
  /// In ja, this message translates to:
  /// **'今すぐ確認'**
  String get settingsUpdateCheckNow;

  /// No description provided for @updateErrorRateLimited.
  ///
  /// In ja, this message translates to:
  /// **'GitHub の利用制限に達しました。しばらくしてから確かめてください'**
  String get updateErrorRateLimited;

  /// Nightly マニフェスト取得時の HTTP エラー
  ///
  /// In ja, this message translates to:
  /// **'GitHub から応答がありません（HTTP {statusCode}）'**
  String updateErrorHttp(int statusCode);

  /// No description provided for @updateErrorInvalidManifest.
  ///
  /// In ja, this message translates to:
  /// **'Nightly の情報を読めません'**
  String get updateErrorInvalidManifest;

  /// No description provided for @updateErrorConnectionFailed.
  ///
  /// In ja, this message translates to:
  /// **'GitHub に接続できません'**
  String get updateErrorConnectionFailed;

  /// No description provided for @settingsThemeModeTitle.
  ///
  /// In ja, this message translates to:
  /// **'外観モード'**
  String get settingsThemeModeTitle;

  /// No description provided for @settingsThemeModeSystem.
  ///
  /// In ja, this message translates to:
  /// **'システムに従う'**
  String get settingsThemeModeSystem;

  /// No description provided for @settingsThemeModeLight.
  ///
  /// In ja, this message translates to:
  /// **'ライト'**
  String get settingsThemeModeLight;

  /// No description provided for @settingsThemeModeDark.
  ///
  /// In ja, this message translates to:
  /// **'ダーク'**
  String get settingsThemeModeDark;

  /// No description provided for @settingsThemeColorTitle.
  ///
  /// In ja, this message translates to:
  /// **'カラーテーマ'**
  String get settingsThemeColorTitle;

  /// No description provided for @settingsThemeBuiltinGreen.
  ///
  /// In ja, this message translates to:
  /// **'グリーン'**
  String get settingsThemeBuiltinGreen;

  /// No description provided for @settingsThemeBuiltinPink.
  ///
  /// In ja, this message translates to:
  /// **'ピンク'**
  String get settingsThemeBuiltinPink;

  /// No description provided for @settingsThemeBuiltinBlue.
  ///
  /// In ja, this message translates to:
  /// **'ブルー'**
  String get settingsThemeBuiltinBlue;

  /// No description provided for @settingsThemeBuiltinOrange.
  ///
  /// In ja, this message translates to:
  /// **'オレンジ'**
  String get settingsThemeBuiltinOrange;

  /// No description provided for @settingsThemeBuiltinPurple.
  ///
  /// In ja, this message translates to:
  /// **'パープル'**
  String get settingsThemeBuiltinPurple;

  /// No description provided for @settingsThemeBuiltinGray.
  ///
  /// In ja, this message translates to:
  /// **'グレー'**
  String get settingsThemeBuiltinGray;

  /// No description provided for @settingsThemeCustomTitle.
  ///
  /// In ja, this message translates to:
  /// **'カスタムテーマ'**
  String get settingsThemeCustomTitle;

  /// No description provided for @settingsThemeCustomEmpty.
  ///
  /// In ja, this message translates to:
  /// **'カスタムテーマはまだありません。'**
  String get settingsThemeCustomEmpty;

  /// No description provided for @settingsThemeCustomMeta.
  ///
  /// In ja, this message translates to:
  /// **'ダーク / ライト ・ カスタム'**
  String get settingsThemeCustomMeta;

  /// No description provided for @settingsThemeCustomNote.
  ///
  /// In ja, this message translates to:
  /// **'カスタムテーマは JSON ファイルとして書き出し・読み込みできます。'**
  String get settingsThemeCustomNote;

  /// No description provided for @settingsThemeCreate.
  ///
  /// In ja, this message translates to:
  /// **'新規作成'**
  String get settingsThemeCreate;

  /// No description provided for @settingsThemeImport.
  ///
  /// In ja, this message translates to:
  /// **'ファイルから読み込む'**
  String get settingsThemeImport;

  /// No description provided for @settingsThemeEdit.
  ///
  /// In ja, this message translates to:
  /// **'編集'**
  String get settingsThemeEdit;

  /// No description provided for @settingsThemeExport.
  ///
  /// In ja, this message translates to:
  /// **'書き出す'**
  String get settingsThemeExport;

  /// No description provided for @settingsThemeDuplicate.
  ///
  /// In ja, this message translates to:
  /// **'複製'**
  String get settingsThemeDuplicate;

  /// No description provided for @settingsThemeDelete.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get settingsThemeDelete;

  /// No description provided for @settingsThemeDeleteConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'テーマを削除しますか？'**
  String get settingsThemeDeleteConfirmTitle;

  /// カスタムテーマ削除確認ダイアログの本文
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を削除します。この操作は取り消せません。'**
  String settingsThemeDeleteConfirmBody(String name);

  /// カスタムテーマを複製したときの名前
  ///
  /// In ja, this message translates to:
  /// **'{name}のコピー'**
  String settingsThemeCopyName(String name);

  /// No description provided for @settingsThemeEditorTitleNew.
  ///
  /// In ja, this message translates to:
  /// **'テーマを新規作成'**
  String get settingsThemeEditorTitleNew;

  /// No description provided for @settingsThemeEditorTitleEdit.
  ///
  /// In ja, this message translates to:
  /// **'テーマを編集'**
  String get settingsThemeEditorTitleEdit;

  /// No description provided for @settingsThemeEditorUntitled.
  ///
  /// In ja, this message translates to:
  /// **'新しいテーマ'**
  String get settingsThemeEditorUntitled;

  /// No description provided for @settingsThemeEditorNameLabel.
  ///
  /// In ja, this message translates to:
  /// **'テーマ名'**
  String get settingsThemeEditorNameLabel;

  /// テーマエディタに表示するテーマ ID
  ///
  /// In ja, this message translates to:
  /// **'ID: {id}'**
  String settingsThemeEditorId(String id);

  /// No description provided for @settingsThemeEditorMainColorsTitle.
  ///
  /// In ja, this message translates to:
  /// **'主要カラー'**
  String get settingsThemeEditorMainColorsTitle;

  /// No description provided for @settingsThemeEditorMainColorsHint.
  ///
  /// In ja, this message translates to:
  /// **'色をタップして編集'**
  String get settingsThemeEditorMainColorsHint;

  /// No description provided for @settingsThemeEditorDetailsOpen.
  ///
  /// In ja, this message translates to:
  /// **'詳細設定を開く'**
  String get settingsThemeEditorDetailsOpen;

  /// No description provided for @settingsThemeEditorDetailsClose.
  ///
  /// In ja, this message translates to:
  /// **'詳細設定を閉じる'**
  String get settingsThemeEditorDetailsClose;

  /// No description provided for @settingsThemeEditorDetailsTitle.
  ///
  /// In ja, this message translates to:
  /// **'詳細カラー（28 トークン）'**
  String get settingsThemeEditorDetailsTitle;

  /// No description provided for @settingsThemeEditorSaveNote.
  ///
  /// In ja, this message translates to:
  /// **'保存するとダーク・ライト両方のパレットが保存されます。'**
  String get settingsThemeEditorSaveNote;

  /// No description provided for @settingsThemeEditorNameInvalid.
  ///
  /// In ja, this message translates to:
  /// **'テーマ名は 1〜40 文字で入力してください'**
  String get settingsThemeEditorNameInvalid;

  /// テーマエディタのライブプレビュー見出し
  ///
  /// In ja, this message translates to:
  /// **'ライブプレビュー（{name}・{mode}）'**
  String settingsThemeEditorPreviewTitle(String name, String mode);

  /// No description provided for @settingsThemeEditorPreviewRoomGeneral.
  ///
  /// In ja, this message translates to:
  /// **'一般'**
  String get settingsThemeEditorPreviewRoomGeneral;

  /// No description provided for @settingsThemeEditorPreviewRoomRandom.
  ///
  /// In ja, this message translates to:
  /// **'雑談'**
  String get settingsThemeEditorPreviewRoomRandom;

  /// No description provided for @settingsThemeEditorPreviewRoomNotice.
  ///
  /// In ja, this message translates to:
  /// **'お知らせ'**
  String get settingsThemeEditorPreviewRoomNotice;

  /// No description provided for @settingsThemeEditorPreviewRoomVoice.
  ///
  /// In ja, this message translates to:
  /// **'ボイス'**
  String get settingsThemeEditorPreviewRoomVoice;

  /// No description provided for @settingsThemeEditorPreviewUser.
  ///
  /// In ja, this message translates to:
  /// **'ユーザー'**
  String get settingsThemeEditorPreviewUser;

  /// No description provided for @settingsThemeEditorPreviewMessage.
  ///
  /// In ja, this message translates to:
  /// **'こんにちは、サンプルメッセージです'**
  String get settingsThemeEditorPreviewMessage;

  /// No description provided for @settingsThemeEditorPreviewInput.
  ///
  /// In ja, this message translates to:
  /// **'メッセージを送信'**
  String get settingsThemeEditorPreviewInput;

  /// No description provided for @settingsThemeEditorPreviewButton.
  ///
  /// In ja, this message translates to:
  /// **'送信'**
  String get settingsThemeEditorPreviewButton;

  /// No description provided for @settingsThemeTokenBackground.
  ///
  /// In ja, this message translates to:
  /// **'背景'**
  String get settingsThemeTokenBackground;

  /// No description provided for @settingsThemeTokenBase.
  ///
  /// In ja, this message translates to:
  /// **'下地'**
  String get settingsThemeTokenBase;

  /// No description provided for @settingsThemeTokenCard.
  ///
  /// In ja, this message translates to:
  /// **'カード'**
  String get settingsThemeTokenCard;

  /// No description provided for @settingsThemeTokenCardRaised.
  ///
  /// In ja, this message translates to:
  /// **'カード内パネル'**
  String get settingsThemeTokenCardRaised;

  /// No description provided for @settingsThemeTokenInput.
  ///
  /// In ja, this message translates to:
  /// **'入力欄'**
  String get settingsThemeTokenInput;

  /// No description provided for @settingsThemeTokenHover.
  ///
  /// In ja, this message translates to:
  /// **'ホバー'**
  String get settingsThemeTokenHover;

  /// No description provided for @settingsThemeTokenBorder.
  ///
  /// In ja, this message translates to:
  /// **'境界線'**
  String get settingsThemeTokenBorder;

  /// No description provided for @settingsThemeTokenBorderStrong.
  ///
  /// In ja, this message translates to:
  /// **'強い境界線'**
  String get settingsThemeTokenBorderStrong;

  /// No description provided for @settingsThemeTokenTextStrong.
  ///
  /// In ja, this message translates to:
  /// **'強調テキスト'**
  String get settingsThemeTokenTextStrong;

  /// No description provided for @settingsThemeTokenText.
  ///
  /// In ja, this message translates to:
  /// **'テキスト'**
  String get settingsThemeTokenText;

  /// No description provided for @settingsThemeTokenTextSoft.
  ///
  /// In ja, this message translates to:
  /// **'ソフトテキスト'**
  String get settingsThemeTokenTextSoft;

  /// No description provided for @settingsThemeTokenTextMuted.
  ///
  /// In ja, this message translates to:
  /// **'補助テキスト'**
  String get settingsThemeTokenTextMuted;

  /// No description provided for @settingsThemeTokenTextDim.
  ///
  /// In ja, this message translates to:
  /// **'淡いテキスト'**
  String get settingsThemeTokenTextDim;

  /// No description provided for @settingsThemeTokenAccent.
  ///
  /// In ja, this message translates to:
  /// **'アクセント'**
  String get settingsThemeTokenAccent;

  /// No description provided for @settingsThemeTokenAccentBright.
  ///
  /// In ja, this message translates to:
  /// **'明るいアクセント'**
  String get settingsThemeTokenAccentBright;

  /// No description provided for @settingsThemeTokenAccentGradientEnd.
  ///
  /// In ja, this message translates to:
  /// **'グラデーション終端'**
  String get settingsThemeTokenAccentGradientEnd;

  /// No description provided for @settingsThemeTokenAccentText.
  ///
  /// In ja, this message translates to:
  /// **'アクセント文字'**
  String get settingsThemeTokenAccentText;

  /// No description provided for @settingsThemeTokenAccentCode.
  ///
  /// In ja, this message translates to:
  /// **'コード文字'**
  String get settingsThemeTokenAccentCode;

  /// No description provided for @settingsThemeTokenAccentSurface.
  ///
  /// In ja, this message translates to:
  /// **'アクセント面'**
  String get settingsThemeTokenAccentSurface;

  /// No description provided for @settingsThemeTokenAccentSurfaceDeep.
  ///
  /// In ja, this message translates to:
  /// **'アクセント面（濃）'**
  String get settingsThemeTokenAccentSurfaceDeep;

  /// No description provided for @settingsThemeTokenOnAccent.
  ///
  /// In ja, this message translates to:
  /// **'アクセント上の文字'**
  String get settingsThemeTokenOnAccent;

  /// No description provided for @settingsThemeTokenDanger.
  ///
  /// In ja, this message translates to:
  /// **'危険'**
  String get settingsThemeTokenDanger;

  /// No description provided for @settingsThemeTokenDangerSurface.
  ///
  /// In ja, this message translates to:
  /// **'危険の面'**
  String get settingsThemeTokenDangerSurface;

  /// No description provided for @settingsThemeTokenWarning.
  ///
  /// In ja, this message translates to:
  /// **'警告'**
  String get settingsThemeTokenWarning;

  /// No description provided for @settingsThemeTokenInfo.
  ///
  /// In ja, this message translates to:
  /// **'情報'**
  String get settingsThemeTokenInfo;

  /// No description provided for @settingsThemeTokenOnline.
  ///
  /// In ja, this message translates to:
  /// **'オンライン'**
  String get settingsThemeTokenOnline;

  /// No description provided for @settingsThemeTokenIdle.
  ///
  /// In ja, this message translates to:
  /// **'離席'**
  String get settingsThemeTokenIdle;

  /// No description provided for @settingsThemeTokenShadow.
  ///
  /// In ja, this message translates to:
  /// **'影'**
  String get settingsThemeTokenShadow;

  /// No description provided for @settingsThemeTokenGroupSurfaces.
  ///
  /// In ja, this message translates to:
  /// **'面'**
  String get settingsThemeTokenGroupSurfaces;

  /// No description provided for @settingsThemeTokenGroupText.
  ///
  /// In ja, this message translates to:
  /// **'テキスト'**
  String get settingsThemeTokenGroupText;

  /// No description provided for @settingsThemeTokenGroupAccent.
  ///
  /// In ja, this message translates to:
  /// **'アクセント'**
  String get settingsThemeTokenGroupAccent;

  /// No description provided for @settingsThemeTokenGroupStatus.
  ///
  /// In ja, this message translates to:
  /// **'ステータス'**
  String get settingsThemeTokenGroupStatus;

  /// No description provided for @settingsThemeTokenGroupEffect.
  ///
  /// In ja, this message translates to:
  /// **'効果'**
  String get settingsThemeTokenGroupEffect;

  /// カラーピッカーダイアログのタイトル
  ///
  /// In ja, this message translates to:
  /// **'{label}を選択'**
  String settingsThemePickerTitle(String label);

  /// No description provided for @settingsThemePickerPresets.
  ///
  /// In ja, this message translates to:
  /// **'プリセット'**
  String get settingsThemePickerPresets;

  /// カラーピッカーに表示するコントラスト比
  ///
  /// In ja, this message translates to:
  /// **'コントラスト: {ratio}:1'**
  String settingsThemePickerContrast(String ratio);

  /// No description provided for @settingsThemeContrastTitle.
  ///
  /// In ja, this message translates to:
  /// **'コントラスト'**
  String get settingsThemeContrastTitle;

  /// No description provided for @settingsThemeContrastBodyCard.
  ///
  /// In ja, this message translates to:
  /// **'本文 / カード'**
  String get settingsThemeContrastBodyCard;

  /// No description provided for @settingsThemeContrastAccentTextCard.
  ///
  /// In ja, this message translates to:
  /// **'アクセント文字 / カード'**
  String get settingsThemeContrastAccentTextCard;

  /// No description provided for @settingsThemeContrastAccentTextSurface.
  ///
  /// In ja, this message translates to:
  /// **'アクセント文字 / アクセント面'**
  String get settingsThemeContrastAccentTextSurface;

  /// No description provided for @settingsThemeContrastOnAccent.
  ///
  /// In ja, this message translates to:
  /// **'アクセント上の文字 / 明るいアクセント'**
  String get settingsThemeContrastOnAccent;

  /// No description provided for @settingsThemeContrastGood.
  ///
  /// In ja, this message translates to:
  /// **'良好'**
  String get settingsThemeContrastGood;

  /// No description provided for @settingsThemeContrastLow.
  ///
  /// In ja, this message translates to:
  /// **'不足'**
  String get settingsThemeContrastLow;

  /// コントラスト不足の詳細表示
  ///
  /// In ja, this message translates to:
  /// **'コントラスト不足 ({ratio}:1)'**
  String settingsThemeContrastLowDetail(String ratio);

  /// No description provided for @settingsThemeEditorExport.
  ///
  /// In ja, this message translates to:
  /// **'ファイルに書き出す'**
  String get settingsThemeEditorExport;

  /// No description provided for @settingsThemeEditorPreviewRoomLounge.
  ///
  /// In ja, this message translates to:
  /// **'ラウンジ'**
  String get settingsThemeEditorPreviewRoomLounge;

  /// No description provided for @settingsThemeExportDialogTitle.
  ///
  /// In ja, this message translates to:
  /// **'テーマを書き出す'**
  String get settingsThemeExportDialogTitle;

  /// テーマ書き出し成功のスナックバー
  ///
  /// In ja, this message translates to:
  /// **'{fileName} を書き出しました'**
  String settingsThemeExportSuccess(String fileName);

  /// テーマ書き出し失敗のスナックバー
  ///
  /// In ja, this message translates to:
  /// **'書き出しに失敗しました: {error}'**
  String settingsThemeExportFailed(String error);

  /// No description provided for @settingsThemeImportDialogTitle.
  ///
  /// In ja, this message translates to:
  /// **'テーマファイルを読み込む'**
  String get settingsThemeImportDialogTitle;

  /// テーマ読み込み成功のスナックバー
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を読み込みました'**
  String settingsThemeImportSuccess(String name);

  /// テーマ読み込み失敗のスナックバー
  ///
  /// In ja, this message translates to:
  /// **'読み込みに失敗しました: {error}'**
  String settingsThemeImportFailed(String error);

  /// No description provided for @settingsThemeErrorReadFailed.
  ///
  /// In ja, this message translates to:
  /// **'ファイルを読み込めませんでした'**
  String get settingsThemeErrorReadFailed;

  /// No description provided for @settingsThemeErrorInvalidJson.
  ///
  /// In ja, this message translates to:
  /// **'JSON ファイルとして読み込めませんでした'**
  String get settingsThemeErrorInvalidJson;

  /// No description provided for @settingsThemeErrorSchema.
  ///
  /// In ja, this message translates to:
  /// **'テーマファイルの形式（schema）が一致しません'**
  String get settingsThemeErrorSchema;

  /// No description provided for @settingsThemeErrorVersion.
  ///
  /// In ja, this message translates to:
  /// **'対応していないテーマファイルのバージョンです'**
  String get settingsThemeErrorVersion;

  /// No description provided for @settingsThemeErrorMissingToken.
  ///
  /// In ja, this message translates to:
  /// **'テーマの色設定が不足しています'**
  String get settingsThemeErrorMissingToken;

  /// No description provided for @settingsThemeErrorInvalidColor.
  ///
  /// In ja, this message translates to:
  /// **'色の形式が正しくありません（#RRGGBB または #AARRGGBB）'**
  String get settingsThemeErrorInvalidColor;

  /// No description provided for @settingsThemeErrorInvalidName.
  ///
  /// In ja, this message translates to:
  /// **'テーマ名が正しくありません（1〜40 文字）'**
  String get settingsThemeErrorInvalidName;

  /// No description provided for @settingsThemeErrorInvalidId.
  ///
  /// In ja, this message translates to:
  /// **'テーマ ID が正しくありません'**
  String get settingsThemeErrorInvalidId;

  /// No description provided for @settingsThemeErrorInvalidStructure.
  ///
  /// In ja, this message translates to:
  /// **'テーマファイルの構造が正しくありません'**
  String get settingsThemeErrorInvalidStructure;

  /// No description provided for @settingsThemeErrorWriteFailed.
  ///
  /// In ja, this message translates to:
  /// **'ファイルを書き出せませんでした'**
  String get settingsThemeErrorWriteFailed;

  /// No description provided for @settingsThemeErrorSaveFailed.
  ///
  /// In ja, this message translates to:
  /// **'テーマ設定を保存できませんでした'**
  String get settingsThemeErrorSaveFailed;

  /// No description provided for @settingsThemeEditorPreviewMessage2.
  ///
  /// In ja, this message translates to:
  /// **'ここにメッセージが表示されます'**
  String get settingsThemeEditorPreviewMessage2;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ja'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ja':
      return AppLocalizationsJa();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
