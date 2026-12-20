// _E2eeGate の表示切り替え（再取得中の維持・ログアウト後のリセット・エラー時フォールバック）のテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/responsive_shell.dart';
import 'package:sardry/features/auth/login_page.dart';
import 'package:sardry/features/e2ee/bootstrap_wizard.dart';
import 'package:sardry/features/e2ee/key_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_gate_test_helpers.dart';

void main() {
  setUpAll(registerAuthGateFallbacks);

  testWidgets('cryptoSetupInfoProvider の再取得中も ResponsiveShell を維持する', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final realClient = Client('test_e2ee_gate_keep_shell', database: FakeDb());
    final client = mockClient(realClient);

    var loadCount = 0;
    final reloadCompleter = Completer<CryptoSetupInfo>();
    final container = createAuthGateContainer(
      client: client,
      initialLoginState: LoginState.loggedIn,
      loadCrypto: () {
        loadCount++;
        if (loadCount == 1) return Future.value(readyCrypto);
        return reloadCompleter.future;
      },
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(ResponsiveShell), findsOneWidget);
    expect(find.text('同期しています…'), findsNothing);

    // 再取得が始まっても前回の ready 状態を維持し、同期中スプラッシュへ戻らない。
    container.invalidate(cryptoSetupInfoProvider);
    await tester.pump();

    expect(find.byType(ResponsiveShell), findsOneWidget);
    expect(find.text('同期しています…'), findsNothing);

    reloadCompleter.complete(readyCrypto);
    await tester.pump();
    expect(find.byType(ResponsiveShell), findsOneWidget);
  });

  testWidgets('ログアウト後に別アカウントで再ログインした場合、前アカウントの ready 状態を引き継がない', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final loginCtrl = StreamController<LoginState>();
    addTearDown(loginCtrl.close);

    final realClient = Client('test_e2ee_gate_relogin', database: FakeDb());
    final client = mockClient(realClient);

    var loadCount = 0;
    final secondAccountCompleter = Completer<CryptoSetupInfo>();
    final container = createAuthGateContainer(
      client: client,
      initialLoginState: LoginState.loggedIn,
      loginController: loginCtrl,
      loadCrypto: () {
        loadCount++;
        if (loadCount == 1) return Future.value(readyCrypto);
        return secondAccountCompleter.future;
      },
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(ResponsiveShell), findsOneWidget);

    // ログアウトで LoginPage に遷移し、cryptoSetupInfoProvider は autoDispose で破棄される。
    loginCtrl.add(LoginState.loggedOut);
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);

    // 未検証の別アカウントで再ログイン。読み込み中は前アカウントのシェルを出さず同期中を表示する。
    loginCtrl.add(LoginState.loggedIn);
    await tester.pump();
    await tester.pump();

    expect(find.byType(ResponsiveShell), findsNothing);
    expect(find.text('同期しています…'), findsOneWidget);

    secondAccountCompleter.complete(
      const CryptoSetupInfo(
        status: CryptoSetupStatus.needsRestore,
        hasSsss: true,
        hasKeyBackup: true,
        hasOtherDevices: true,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(BootstrapWizard), findsOneWidget);
  });

  testWidgets('初回暗号化状態の取得に失敗した場合は ResponsiveShell へフォールバックする', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final realClient = Client('test_e2ee_gate_error', database: FakeDb());
    final client = mockClient(realClient);

    final container = createAuthGateContainer(
      client: client,
      initialLoginState: LoginState.loggedIn,
      loadCrypto: () => Future<CryptoSetupInfo>.error(Exception('network')),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(ResponsiveShell), findsOneWidget);
  });
}
