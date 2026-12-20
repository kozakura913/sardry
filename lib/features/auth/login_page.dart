// ログイン画面。
//
// 1. ホームサーバーを入力 → 2. 使える方式を表示（OAuth 2.0 → SSO → パスワード）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/app_config.dart';
import '../../core/client_manager.dart';
import '../../core/logging.dart';
import '../../l10n/generated/app_localizations.dart';
import 'homeserver_discovery.dart';
import 'oidc_login.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _homeserver = TextEditingController(text: AppConfig.defaultHomeserver);
  final _user = TextEditingController();
  final _password = TextEditingController();

  HomeserverInfo? _info;
  bool _busy = false;
  String? _busyLabel;
  String? _error;
  bool _showPassword = false;

  @override
  void dispose() {
    _homeserver.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Client get _client => ref.read(clientProvider);

  Future<void> _run(String label, Future<void> Function() action) async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _busyLabel = label;
      _error = null;
    });
    try {
      await action();
    } on LoginCancelled catch (e) {
      _error = e.message;
    } on HomeserverFormatException catch (e) {
      _error = switch (e.reason) {
        HomeserverFormatError.empty => l10n.authHomeserverRequired,
        HomeserverFormatError.invalidUrl => l10n.authHomeserverInvalidUrl(
          e.input ?? '',
        ),
      };
    } on MatrixException catch (e) {
      _error = _describeMatrixError(e, l10n);
    } catch (e, s) {
      log('auth').warning('ログインに失敗しました', e, s);
      _error = e.toString();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = null;
        });
      }
    }
  }

  String _describeMatrixError(MatrixException e, AppLocalizations l10n) =>
      switch (e.error) {
        MatrixError.M_FORBIDDEN => l10n.authErrorForbidden,
        MatrixError.M_USER_DEACTIVATED => l10n.authErrorUserDeactivated,
        MatrixError.M_LIMIT_EXCEEDED => l10n.authErrorLimitExceeded,
        _ => e.errorMessage,
      };

  Future<void> _discover() {
    final l10n = context.l10n;
    return _run(l10n.authCheckingServer, () async {
      final info = await discoverHomeserver(_client, _homeserver.text);
      if (info.methods.isEmpty) {
        throw LoginCancelled(l10n.authNoLoginMethod);
      }
      setState(() {
        _info = info;
        _showPassword = info.preferred == LoginMethod.password;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MvColors.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.9, -0.9),
            radius: 1.4,
            colors: [Color(0x2286B300), Color(0x0838BDF8), Color(0x00111215)],
            stops: [0, 0.45, 1],
          ),
        ),
        // グラデーションは画面全体に敷き、操作要素だけをセーフエリア内に置く。
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: MvCard(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Logo(),
                      const SizedBox(height: 24),
                      if (_info == null)
                        ..._buildServerStep()
                      else
                        ..._buildMethodStep(_info!),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        _ErrorBox(message: _error!),
                      ],
                      if (_busy) ...[
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Text(_busyLabel ?? '', style: MvText.dim),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildServerStep() => [
    Text(context.l10n.authHomeserverLabel, style: MvText.section),
    const SizedBox(height: 8),
    TextField(
      key: const Key('login.homeserver'),
      controller: _homeserver,
      enabled: !_busy,
      autofocus: true,
      decoration: const InputDecoration(
        hintText: 'matrix.org',
        prefixIcon: Icon(Icons.dns_outlined, size: 18),
      ),
      onSubmitted: (_) => _discover(),
    ),
    const SizedBox(height: 6),
    Text(context.l10n.authHomeserverHelp, style: MvText.dim),
    const SizedBox(height: 20),
    FilledButton(
      key: const Key('login.continue'),
      onPressed: _busy ? null : _discover,
      child: Text(context.l10n.authContinue),
    ),
  ];

  List<Widget> _buildMethodStep(HomeserverInfo info) {
    final client = _client;
    final l10n = context.l10n;
    return [
      Row(
        children: [
          const Icon(
            Icons.dns_outlined,
            size: 16,
            color: MvColors.accentBright,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              info.baseUrl.host,
              style: MvText.code.copyWith(fontSize: 12.5),
            ),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _info = null;
                    _error = null;
                  }),
            child: Text(l10n.authChange),
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (info.methods.contains(LoginMethod.oauth)) ...[
        FilledButton.icon(
          key: const Key('login.oauth'),
          onPressed: _busy
              ? null
              : () => _run(
                  l10n.authCompleteBrowserLogin,
                  () => loginWithOAuth(client, l10n),
                ),
          icon: const Icon(Icons.open_in_browser, size: 18),
          label: Text(l10n.authBrowserLogin),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.authOauthDescription,
          style: MvText.dim,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
      ],
      if (!info.methods.contains(LoginMethod.oauth) &&
          info.methods.contains(LoginMethod.sso)) ...[
        if (info.ssoProviders.isEmpty)
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () => _run(
                    l10n.authCompleteBrowserLogin,
                    () => loginWithSso(client, l10n),
                  ),
            icon: const Icon(Icons.open_in_browser, size: 18),
            label: Text(l10n.authSsoLogin),
          )
        else
          for (final idp in info.ssoProviders)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(
                        l10n.authCompleteBrowserLogin,
                        () => loginWithSso(
                          client,
                          l10n,
                          identityProviderId: idp.id,
                        ),
                      ),
                child: Text(l10n.authSsoProviderLogin(idp.name)),
              ),
            ),
        const SizedBox(height: 12),
      ],
      if (info.methods.contains(LoginMethod.password)) ...[
        if (!_showPassword)
          TextButton(
            onPressed: () => setState(() => _showPassword = true),
            child: Text(l10n.authPasswordLogin),
          )
        else
          ..._buildPasswordForm(client),
      ],
    ];
  }

  List<Widget> _buildPasswordForm(Client client) {
    final l10n = context.l10n;
    Future<void> submit() => _run(
      l10n.authLoggingIn,
      () => loginWithPassword(client, _user.text, _password.text),
    );
    return [
      const Divider(height: 24),
      TextField(
        key: const Key('login.user'),
        controller: _user,
        enabled: !_busy,
        decoration: InputDecoration(
          hintText: l10n.authUsernameHint,
          prefixIcon: const Icon(Icons.alternate_email, size: 18),
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        key: const Key('login.password'),
        controller: _password,
        enabled: !_busy,
        obscureText: true,
        decoration: InputDecoration(
          hintText: l10n.authPasswordHint,
          prefixIcon: const Icon(Icons.lock_outline, size: 18),
        ),
        onSubmitted: (_) => submit(),
      ),
      const SizedBox(height: 14),
      FilledButton(
        key: const Key('login.submit'),
        onPressed: _busy ? null : submit,
        child: Text(l10n.authLoginAction),
      ),
    ];
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(
            gradient: MvColors.accentGradient,
            borderRadius: MvRadius.brXl,
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.graphic_eq,
            color: MvColors.onAccent,
            size: 30,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          AppConfig.appName,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: MvColors.textStrong,
          ),
        ),
        const SizedBox(height: 4),
        Text(context.l10n.authTagline, style: MvText.dim),
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: const BoxDecoration(
      color: MvColors.dangerSurface,
      borderRadius: MvRadius.brLg,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.error_outline, size: 18, color: MvColors.danger),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(color: MvColors.text, fontSize: 12.5),
          ),
        ),
      ],
    ),
  );
}
