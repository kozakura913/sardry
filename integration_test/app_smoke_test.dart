// スモークテスト: デモサーバーにログインした状態から、ルーム表示・メッセージ送信まで。
//   xvfb-run -a flutter test integration_test/app_smoke_test.dart -d linux

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/e2ee/bootstrap_wizard.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'support/demo_server.dart';

Future<void> pumpUntil(
  WidgetTester t,
  Finder f, {
  Duration timeout = const Duration(seconds: 20),
}) => pumpUntilTrue(
  t,
  () => f.evaluate().isNotEmpty,
  '見つかりません: $f',
  timeout: timeout,
);

Future<void> pumpUntilTrue(
  WidgetTester t,
  bool Function() condition,
  String message, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 100));
    if (condition()) return;
  }
  throw TestFailure(message);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('スペース・ルーム・ボイス参加者を表示し、メッセージを送れる', (t) async {
    ffi.sqfliteFfiInit();
    sqflite.databaseFactory = ffi.databaseFactoryFfi;
    await ClientManager.initVodozemac();
    final (client, _) = await createDemoClient();

    final container = ProviderContainer(
      overrides: [clientProvider.overrideWithValue(client)],
    );
    addTearDown(container.dispose);
    container.read(e2eeSetupSkippedProvider.notifier).skip();
    container.read(navProvider.notifier).selectSpace(spaceId);

    await t.binding.setSurfaceSize(const Size(1600, 1000));
    await t.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );

    // サイドバー: カテゴリ・ルーム・未参加でも見えるボイス参加者
    await pumpUntil(t, find.text('開発チーム'));
    // 階層取得が完了してからルーム一覧が描画されるため、カテゴリ表示まで待つ。
    await pumpUntil(t, find.text('▼ テキストルーム'));
    expect(find.text('▼ テキストルーム'), findsOneWidget);
    expect(find.text('▼ ボイスルーム'), findsOneWidget);
    expect(find.text('一般'), findsWidgets);
    expect(find.text('作業通話'), findsOneWidget);
    await pumpUntil(t, find.text('3人'));
    expect(find.text('Dave'), findsWidgets);

    // ルームを開く
    await t.tap(find.text('一般').first);
    await pumpUntil(t, find.textContaining('MatrixRTC の LiveKit 接続テスト完了'));
    expect(find.text('4件の返信'), findsOneWidget);

    // メッセージを送る（Markdown・空白・記号を含む）
    await t.enterText(
      find.byKey(const Key('composer.input')),
      'Hello **demo** :)',
    );
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    // 画面にはローカルエコーが先に出る。サーバーに届くのは暗号化の準備のあと。
    await pumpUntil(
      t,
      find.textContaining('Hello demo :)', findRichText: true),
    );
    await pumpUntilTrue(
      t,
      () => sentEvents.any((e) => e.roomId == generalId),
      'メッセージがサーバーに送られませんでした',
    );
    final sent = sentEvents.where((e) => e.roomId == generalId).toList();
    // 暗号化ルームなので m.room.encrypted で送られる
    expect(sent.last.type, 'm.room.encrypted');

    // スレッドを開く
    await t.tap(find.text('4件の返信'));
    await pumpUntil(t, find.textContaining('Phase 4b で実装します'));
  });
}
