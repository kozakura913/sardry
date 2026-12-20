// pickEmoji（絵文字ピッカーダイアログ）の Widget テスト。

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/features/chat/reactions.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await EmojiPickerUtils().clearRecentEmojis(
      key: GlobalKey<EmojiPickerState>(),
    );
  });

  Widget buildTestApp({required ValueChanged<String?> onPicked}) {
    return MaterialApp(
      locale: const Locale('ja'),
      supportedLocales: AppLocalizations.supportedLocales,
      // material_ui 側の delegate のみ登録された環境でも pickEmoji が動作することを検証する。
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              final result = await pickEmoji(context);
              onPicked(result);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
  }

  testWidgets('カテゴリタブが正常に描画され、履歴が空のときはローカライズ文言が表示される', (tester) async {
    await tester.pumpWidget(buildTestApp(onPicked: (_) {}));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    // カテゴリタブのアイコンが表示されていること。
    expect(find.byIcon(Icons.access_time), findsOneWidget);
    expect(find.byIcon(Icons.tag_faces), findsOneWidget);
    // 初期表示は顔文字カテゴリであり、絵文字グリッドが表示されていること。
    expect(find.byKey(const Key('emojiScrollView')), findsOneWidget);
    expect(find.text('😀'), findsOneWidget);

    // 履歴タブへ切り替えるとローカライズされた空表示が出ること。
    await tester.tap(find.byIcon(Icons.access_time));
    await tester.pumpAndSettle();
    expect(find.text('最近使った絵文字はありません'), findsOneWidget);
    expect(find.text('No Recents'), findsNothing);
  });

  testWidgets('絵文字をタップするとダイアログが閉じて選択結果が返る', (tester) async {
    String? picked;
    await tester.pumpWidget(buildTestApp(onPicked: (v) => picked = v));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('😀'), findsOneWidget);

    await tester.tap(find.text('😀'));
    await tester.pumpAndSettle();

    expect(picked, '😀');
    expect(find.byType(Dialog), findsNothing);
  });
}
