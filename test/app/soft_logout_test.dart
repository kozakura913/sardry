// ソフトログアウト中のトークン更新でログイン画面を一瞬も出さないことのテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/login_state.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/responsive_shell.dart';
import 'package:sardry/features/auth/login_page.dart';
import 'package:sardry/features/e2ee/bootstrap_wizard.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_gate_test_helpers.dart';

void main() {
  setUpAll(registerAuthGateFallbacks);

  group('loginStateAction', () {
    test('loggedIn と softLoggedOut をログイン中として扱う', () {
      expect(isLoggedInState(LoginState.loggedIn), isTrue);
      expect(isLoggedInState(LoginState.softLoggedOut), isTrue);
      expect(isLoggedInState(LoginState.loggedOut), isFalse);
      expect(isLoggedInState(null), isFalse);
    });

    test('ソフトログアウトの開始・復帰では何もしない', () {
      expect(
        loginStateAction(LoginState.loggedIn, LoginState.softLoggedOut),
        LoginStateAction.none,
      );
      expect(
        loginStateAction(LoginState.softLoggedOut, LoginState.loggedIn),
        LoginStateAction.none,
      );
    });

    test('ログイン中またはソフトログアウト中から loggedOut でセッションをリセットする', () {
      expect(
        loginStateAction(LoginState.loggedIn, LoginState.loggedOut),
        LoginStateAction.resetSession,
      );
      expect(
        loginStateAction(LoginState.softLoggedOut, LoginState.loggedOut),
        LoginStateAction.resetSession,
      );
    });

    test('未ログインまたは初期状態から loggedIn は新規ログインとして暗号化情報を再取得する', () {
      expect(
        loginStateAction(LoginState.loggedOut, LoginState.loggedIn),
        LoginStateAction.refreshCryptoSetup,
      );
      expect(
        loginStateAction(null, LoginState.loggedIn),
        LoginStateAction.refreshCryptoSetup,
      );
    });
  });

  testWidgets(
    'loggedIn → softLoggedOut → loggedIn でシェルを維持し、LoginPage と暗号化情報の再取得を起こさない',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final loginCtrl = StreamController<LoginState>();
      addTearDown(loginCtrl.close);

      final realClient = Client('test_soft_logout_shell', database: FakeDb());
      final client = mockClient(realClient);

      var cryptoLoads = 0;
      final container = createAuthGateContainer(
        client: client,
        initialLoginState: LoginState.loggedIn,
        loginController: loginCtrl,
        loadCrypto: () async {
          cryptoLoads++;
          return readyCrypto;
        },
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SardryApp(),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(ResponsiveShell), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
      expect(cryptoLoads, 1);

      // ソフトログアウト中もシェルを維持し、ログイン画面を出さない。
      loginCtrl.add(LoginState.softLoggedOut);
      await tester.pump();
      await tester.pump();

      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(ResponsiveShell), findsOneWidget);
      expect(find.byType(BootstrapWizard), findsNothing);
      expect(cryptoLoads, 1);

      // トークン更新成功で loggedIn に戻っても同じセッションなので再取得しない。
      loginCtrl.add(LoginState.loggedIn);
      await tester.pump();
      await tester.pump();

      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(ResponsiveShell), findsOneWidget);
      expect(find.byType(BootstrapWizard), findsNothing);
      expect(cryptoLoads, 1);
    },
  );

  testWidgets('loggedOut → loggedIn の新規ログインでは暗号化情報を再取得する', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final loginCtrl = StreamController<LoginState>();
    addTearDown(loginCtrl.close);

    final realClient = Client(
      'test_relogin_crypto_refresh',
      database: FakeDb(),
    );
    final client = mockClient(realClient);

    var cryptoLoads = 0;
    final container = createAuthGateContainer(
      client: client,
      initialLoginState: LoginState.loggedOut,
      loginController: loginCtrl,
      loadCrypto: () async {
        cryptoLoads++;
        return readyCrypto;
      },
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(LoginPage), findsOneWidget);
    expect(cryptoLoads, 0);

    loginCtrl.add(LoginState.loggedIn);
    await tester.pump();
    await tester.pump();

    expect(find.byType(LoginPage), findsNothing);
    expect(find.byType(ResponsiveShell), findsOneWidget);
    expect(cryptoLoads, 1);
  });

  testWidgets('loggedOut では LoginPage を表示する', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final realClient = Client('test_logged_out_page', database: FakeDb());
    final client = mockClient(realClient);
    final container = createAuthGateContainer(
      client: client,
      initialLoginState: LoginState.loggedOut,
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('softLoggedOut → loggedOut でルートを閉じセッションをリセットし、LoginPage を表示する', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final loginCtrl = StreamController<LoginState>();
    addTearDown(loginCtrl.close);

    final realClient = Client('test_soft_logout_reset', database: FakeDb());
    final client = mockClient(realClient);

    final voices = <MockVoiceController>[];
    final container = createAuthGateContainer(
      client: client,
      initialLoginState: LoginState.loggedIn,
      loginController: loginCtrl,
      createVoice: () {
        final v = mockVoice();
        voices.add(v);
        return v;
      },
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );
    await tester.pump();
    await tester.pump();

    rootNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('pushed-settings')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('pushed-settings'), findsOneWidget);

    container.read(e2eeSetupSkippedProvider.notifier).skip();
    container.read(navProvider.notifier).openRoom('!room:example.org');

    // ソフトログアウト中はルートもセッション状態も維持する。
    loginCtrl.add(LoginState.softLoggedOut);
    await tester.pump();
    await tester.pump();
    expect(find.text('pushed-settings'), findsOneWidget);
    expect(find.byType(LoginPage), findsNothing);
    expect(container.read(e2eeSetupSkippedProvider), isTrue);
    expect(container.read(navProvider).roomId, '!room:example.org');
    expect(voices.length, 1);

    // トークン更新に失敗して loggedOut になったらリセットする。
    loginCtrl.add(LoginState.loggedOut);
    await tester.pumpAndSettle();

    expect(find.text('pushed-settings'), findsNothing);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(container.read(e2eeSetupSkippedProvider), isFalse);
    expect(container.read(navProvider).roomId, isNull);
    verify(() => voices.first.dispose()).called(1);
  });
}
