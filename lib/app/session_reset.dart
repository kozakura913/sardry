// ログアウト / アカウント切り替え時のセッション状態リセット。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';

import '../core/logging.dart';
import '../features/chat/attachment_cache.dart';
import '../features/chat/composer_state.dart';
import '../features/chat/composer_ui_state.dart';
import '../features/chat/custom_emoji_cache.dart';
import '../features/e2ee/bootstrap_wizard.dart';
import '../features/e2ee/key_backup.dart';
import '../features/spaces/space_hierarchy_cache.dart';
import '../features/voice/voice_providers.dart';
import 'navigation.dart';
import 'widgets/mv_avatar.dart';
import 'widgets/mxc_image.dart';

class _SessionResetState {
  Future<void>? pending;
  bool resetDoneWhileLoggedOut = false;
}

final _resetStates = Expando<_SessionResetState>('sessionReset');

_SessionResetState _stateFor(ProviderContainer container) =>
    _resetStates[container] ??= _SessionResetState();

/// ログイン状態がログイン中に戻ったとき、ログアウト時のリセット済み状態を解除する。
void markSessionActive(ProviderContainer container) {
  _stateFor(container).resetDoneWhileLoggedOut = false;
}

/// ログアウト / アカウント切り替え時にセッション依存の Provider 状態をすべて初期化する。
///
/// 言語設定（localeSettingsProvider）はアカウントではなく端末の設定なので、
/// ここではリセットしない（別アカウントでログインし直しても表示言語を維持する）。
///
/// [fromLoginStateChange] が true の場合、同じログアウトに対して
/// [performLogout] 側で既にリセット済みなら何もしない。
Future<void> resetSessionProviders(
  ProviderContainer container, {
  bool fromLoginStateChange = false,
}) {
  final state = _stateFor(container);
  final pending = state.pending;
  if (pending != null) return pending;
  if (fromLoginStateChange && state.resetDoneWhileLoggedOut) {
    return Future<void>.value();
  }
  late final Future<void> future;
  future = _resetSessionProviders(container)
      .then((_) {
        state.resetDoneWhileLoggedOut = true;
      })
      .whenComplete(() {
        if (identical(state.pending, future)) state.pending = null;
      });
  state.pending = future;
  return future;
}

Future<void> _resetSessionProviders(ProviderContainer container) async {
  clearMxcThumbCache();
  // 前アカウントの画面位置が次回起動時に復元されないよう消す。
  // navProvider は invalidate せずリセットする（空状態の保存で clear を
  // 上書きしないようにするため）。
  container.read(navProvider.notifier).resetForLogout();
  await container.read(spaceHierarchyCacheProvider.notifier).resetForLogout();
  unawaited(container.read(navLocationStoreProvider).clear());
  container
    ..invalidate(e2eeSetupSkippedProvider)
    ..invalidate(cryptoSetupInfoProvider)
    ..invalidate(cryptoSetupStatusProvider)
    ..invalidate(composerTargetProvider)
    ..invalidate(composerUiProvider)
    ..invalidate(userAvatarFallbackProvider)
    ..invalidate(voiceControllerProvider);
  await Future.wait([clearAttachmentCache(), clearCustomEmojiCache()]);
}

/// ログイン状態リスナー経由のリセット。失敗してもアプリを落とさずログに残す。
Future<void> resetSessionForLoginState(ProviderContainer container) async {
  try {
    await resetSessionProviders(container, fromLoginStateChange: true);
  } catch (e, s) {
    log('auth').warning('ログアウト後のセッション初期化に失敗しました', e, s);
  }
}

Future<void> _resetSessionAfterLogout(ProviderContainer container) {
  if (_stateFor(container).resetDoneWhileLoggedOut) {
    return Future<void>.value();
  }
  return resetSessionProviders(container);
}

/// 通話中であれば先に退出してからログアウトし、必要に応じてセッション依存の状態を初期化する。
Future<void> performLogout({
  required ProviderContainer container,
  required Client client,
  bool resetProviders = true,
}) async {
  final voice = container.read(voiceControllerProvider);
  if (voice.state.isActive) {
    try {
      await voice.leave();
    } catch (e, s) {
      log('voice').warning('ログアウト前の通話退出に失敗しました', e, s);
    }
  }
  try {
    await client.logout();
  } finally {
    if (resetProviders && !client.isLogged()) {
      await _resetSessionAfterLogout(container);
    }
  }
}
