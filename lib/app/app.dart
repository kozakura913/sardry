// アプリのルート。ログイン状態と暗号化の設定状態で画面を切り替える。

import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart'
    as legacy_l10n;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../core/app_config.dart';
import '../core/client_manager.dart';
import '../features/auth/login_page.dart';
import '../features/e2ee/bootstrap_wizard.dart';
import '../features/e2ee/key_backup.dart';
import '../features/e2ee/uia_handler.dart';
import '../features/e2ee/verification_dialog.dart';
import '../features/voice/voice_providers.dart';
import '../l10n/generated/app_localizations.dart';
import 'l10n.dart';
import 'login_state.dart';
import 'responsive_shell.dart';
import 'session_reset.dart';
import 'theme.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

class SardryApp extends ConsumerWidget {
  const SardryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ロケール設定の変更で再構築する（実際のロケールは下の provider で解決）。
    ref.watch(localeSettingsProvider);
    final locale = ref.watch(effectiveLocaleProvider);
    final settings =
        ref.watch(themeSettingsProvider).value ?? const ThemeSettings();
    final definition = resolveThemeDefinition(settings);
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(definition.light),
      darkTheme: buildAppTheme(definition.dark),
      themeMode: settings.mode.toThemeMode(),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        // emoji_picker_flutter など package:flutter/material.dart 依存パッケージ向け。
        // ignore: deprecated_member_use
        legacy_l10n.GlobalMaterialLocalizations.delegate,
      ],
      navigatorKey: rootNavigatorKey,
      scaffoldMessengerKey: rootMessengerKey,
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(loginStateProvider, (prev, next) {
      final action = loginStateAction(prev?.value, next.value);
      if (action == LoginStateAction.resetSession) {
        rootNavigatorKey.currentState?.popUntil((r) => r.isFirst);
        unawaited(resetSessionForLoginState(ref.container));
      } else if (action == LoginStateAction.refreshCryptoSetup) {
        markSessionActive(ref.container);
        ref.invalidate(cryptoSetupInfoProvider);
      }
    });
    final login = ref.watch(loginStateProvider);
    return switch (login) {
      // ソフトログアウト中のトークン更新では画面を切り替えず、シェルを維持する。
      AsyncData(value: final state) when isLoggedInState(state) =>
        const _ClientListeners(child: _E2eeGate()),
      AsyncData(value: LoginState.loggedOut) => const LoginPage(),
      AsyncError(:final error) => Scaffold(
        body: SafeArea(child: Center(child: Text('$error'))),
      ),
      _ => const _Splash(),
    };
  }
}

/// ログイン直後、このデバイスの暗号化が未設定なら設定ウィザードを出す。
class _E2eeGate extends ConsumerWidget {
  const _E2eeGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skipped = ref.watch(e2eeSetupSkippedProvider);
    if (skipped) return const ResponsiveShell();
    final info = ref.watch(cryptoSetupInfoProvider);
    if (info.hasError && !info.hasValue) {
      // 状態の取得に失敗してもチャットは使えるようにする。
      return const ResponsiveShell();
    }
    // invalidate 後の再取得中も直前の状態（value）を維持し、スプラッシュへ戻さない。
    final value = info.value;
    if (value == null) {
      return _Splash(label: context.l10n.appSyncing);
    }
    return switch (value.status) {
      CryptoSetupStatus.ready ||
      CryptoSetupStatus.unavailable => const ResponsiveShell(),
      CryptoSetupStatus.notInitialized ||
      CryptoSetupStatus.needsRestore => BootstrapWizard(info: value),
    };
  }
}

/// UIA と、他デバイスからの検証リクエストを受け付ける。
class _ClientListeners extends ConsumerStatefulWidget {
  const _ClientListeners({required this.child});
  final Widget child;

  @override
  ConsumerState<_ClientListeners> createState() => _ClientListenersState();
}

class _ClientListenersState extends ConsumerState<_ClientListeners> {
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _cryptoRefreshTimer;
  bool _loadedBackupKeys = false;

  Future<void> _maybeLoadBackupKeys(Client client) async {
    if (_loadedBackupKeys) return;
    final keyManager = client.encryption?.keyManager;
    if (keyManager == null || !keyManager.enabled) return;
    if (!await keyManager.isCached()) return;
    _loadedBackupKeys = true;
    try {
      await keyManager.loadAllKeys();
    } catch (_) {
      _loadedBackupKeys = false;
    }
  }

  void _scheduleCryptoRefresh() {
    _cryptoRefreshTimer?.cancel();
    _cryptoRefreshTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      ref.invalidate(cryptoSetupInfoProvider);
      unawaited(_maybeLoadBackupKeys(ref.read(clientProvider)));
    });
  }

  @override
  void initState() {
    super.initState();
    final client = ref.read(clientProvider);
    _subs.add(
      client.onUiaRequest.stream.listen((uia) {
        final ctx = rootNavigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          unawaited(handleUiaRequest(ctx, client, uia));
        }
      }),
    );
    _subs.add(
      client.onKeyVerificationRequest.stream.listen((request) {
        final ctx = rootNavigatorKey.currentContext;
        if (ctx == null || !ctx.mounted) return;
        unawaited(
          showVerificationDialog(ctx, request).then((ok) {
            if (!ok) return;
            ref.invalidate(cryptoSetupInfoProvider);
            final keyManager = client.encryption?.keyManager;
            if (keyManager != null) {
              unawaited(keyManager.loadAllKeys().catchError((Object _) {}));
            }
          }),
        );
      }),
    );
    _subs.add(
      cryptoStateChanges(client).listen((change) {
        final current = ref.read(cryptoSetupInfoProvider).value?.status;
        if (shouldRefreshCryptoState(change, current)) {
          _scheduleCryptoRefresh();
        } else {
          unawaited(_maybeLoadBackupKeys(client));
        }
      }),
    );
  }

  @override
  void dispose() {
    _cryptoRefreshTimer?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 音声・配信設定の読み込みと PTT の登録を常駐させる。
    ref.watch(voiceRuntimeProvider);
    return widget.child;
  }
}

class _Splash extends StatelessWidget {
  const _Splash({this.label});
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;
    return Scaffold(
      backgroundColor: colors.background,
      // AppBar がないため status bar / ナビゲーションバーの両方を避ける。
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              if (label != null) ...[
                const SizedBox(height: 14),
                Text(label!, style: text.dim),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
