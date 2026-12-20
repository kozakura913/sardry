// runUiAction（UI 操作の失敗をスナックバーで知らせる、Issue #20）のテスト。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/ui_action.dart';

void main() {
  Future<BuildContext> pump(WidgetTester tester, {Widget? child}) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              ctx = context;
              return child ?? const SizedBox();
            },
          ),
        ),
      ),
    );
    return ctx;
  }

  testWidgets('失敗したらメッセージをスナックバーで表示し、例外は外へ投げない', (tester) async {
    final ctx = await pump(tester);
    await runUiAction(
      ctx,
      () async => throw Exception('boom'),
      errorMessage: 'リアクションを送れませんでした',
    );
    await tester.pump();
    expect(find.widgetWithText(SnackBar, 'リアクションを送れませんでした'), findsOneWidget);
  });

  testWidgets('同期的に投げた例外も捕まえる', (tester) async {
    final ctx = await pump(tester);
    await runUiAction(
      ctx,
      () => throw StateError('sync'),
      errorMessage: '削除できませんでした',
    );
    await tester.pump();
    expect(find.text('削除できませんでした'), findsOneWidget);
  });

  testWidgets('成功したらスナックバーを出さない', (tester) async {
    final ctx = await pump(tester);
    var called = false;
    await runUiAction(ctx, () async => called = true, errorMessage: '失敗');
    await tester.pump();
    expect(called, isTrue);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('呼び出し元のウィジェットが破棄されても、ScaffoldMessenger が残っていれば表示する', (
    tester,
  ) async {
    late BuildContext inner;
    await pump(
      tester,
      child: Builder(
        builder: (context) {
          inner = context;
          return const SizedBox();
        },
      ),
    );
    final completer = Completer<void>();
    final done = runUiAction(
      inner,
      () => completer.future,
      errorMessage: '参加できませんでした',
    );
    // ボトムシートを閉じたときのように、呼び出し元だけを破棄する。
    await pump(tester);
    expect(inner.mounted, isFalse);
    completer.completeError(Exception('failed'));
    await done;
    await tester.pump();
    expect(find.text('参加できませんでした'), findsOneWidget);
  });

  testWidgets('ScaffoldMessenger ごと破棄されていたら何もしない', (tester) async {
    final ctx = await pump(tester);
    final completer = Completer<void>();
    final done = runUiAction(ctx, () => completer.future, errorMessage: '失敗');
    await tester.pumpWidget(const SizedBox());
    completer.completeError(Exception('failed'));
    await done;
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
  });
}
