// ログイン状態の分類と、状態変化に応じた処理の判定。

import 'package:matrix/matrix.dart';

/// チャット画面を表示し続けるログイン状態か。
///
/// アクセストークン期限切れ時の [LoginState.softLoggedOut] はトークン更新中の
/// 一時状態なので、ログイン中として扱う。
bool isLoggedInState(LoginState? state) =>
    state == LoginState.loggedIn || state == LoginState.softLoggedOut;

/// ログイン状態の変化に応じて _AuthGate が行う処理。
enum LoginStateAction {
  /// 何もしない。
  none,

  /// ルートを先頭まで戻し、セッション依存の Provider をリセットする。
  resetSession,

  /// 暗号化設定情報を再取得する（新規ログイン時）。
  refreshCryptoSetup,
}

/// 直前の状態 [prev] から [next] への変化で必要な処理を返す。
///
/// - ログイン中（[LoginState.softLoggedOut] を含む）から [LoginState.loggedOut] への
///   変化ではセッションをリセットする。
/// - 未ログイン（または初期状態）から [LoginState.loggedIn] への変化は新規ログイン
///   とみなし、暗号化設定情報を再取得する。
/// - ソフトログアウトからの復帰（[LoginState.softLoggedOut] → [LoginState.loggedIn]）は
///   同じセッションの継続なので何もしない。
LoginStateAction loginStateAction(LoginState? prev, LoginState? next) {
  if (isLoggedInState(prev) && next == LoginState.loggedOut) {
    return LoginStateAction.resetSession;
  }
  if (!isLoggedInState(prev) && next == LoginState.loggedIn) {
    return LoginStateAction.refreshCryptoSetup;
  }
  return LoginStateAction.none;
}
