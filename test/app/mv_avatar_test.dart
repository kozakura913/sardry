// MvAvatar の発話中リングがレイアウトサイズを変えないことのテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_avatar.dart';

Future<void> _pump(WidgetTester tester, MvAvatar avatar) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(AppBuiltinThemes.green.dark),
      home: Scaffold(body: Center(child: avatar)),
    ),
  );
}

Finder _speakingRingFinder() => find.byWidgetPredicate((widget) {
  if (widget is! DecoratedBox) return false;
  final decoration = widget.decoration;
  if (decoration is! ShapeDecoration) return false;
  final shape = decoration.shape;
  final side = switch (shape) {
    CircleBorder(:final side) => side,
    RoundedRectangleBorder(:final side) => side,
    _ => null,
  };
  return side?.color == AppBuiltinThemes.green.dark.accentBright &&
      side?.width == 2;
});

bool _hasSpeakingRing(WidgetTester tester) =>
    _speakingRingFinder().evaluate().isNotEmpty;

void main() {
  testWidgets('発話中リングはアバターの描画サイズを変えない', (tester) async {
    await _pump(tester, const MvAvatar(name: 'Alice', seed: 'alice', size: 22));
    final idleSize = tester.getSize(find.byType(MvAvatar));
    expect(idleSize, const Size(22, 22));
    expect(_hasSpeakingRing(tester), isFalse);

    await _pump(
      tester,
      const MvAvatar(name: 'Alice', seed: 'alice', size: 22, speaking: true),
    );
    expect(tester.getSize(find.byType(MvAvatar)), idleSize);
    expect(_hasSpeakingRing(tester), isTrue);
    final ringRect = tester.getRect(_speakingRingFinder());
    expect(ringRect, tester.getRect(find.byType(MvAvatar)).inflate(4));
  });

  testWidgets('角丸四角・ステータスドットと併用してもサイズが変わらない', (tester) async {
    await _pump(
      tester,
      const MvAvatar(
        name: 'General',
        seed: '!room:example.org',
        size: 32,
        square: true,
        presence: PresenceDot.online,
      ),
    );
    final idleSize = tester.getSize(find.byType(MvAvatar));
    expect(idleSize, const Size(32, 32));

    await _pump(
      tester,
      const MvAvatar(
        name: 'General',
        seed: '!room:example.org',
        size: 32,
        square: true,
        speaking: true,
        presence: PresenceDot.online,
      ),
    );
    expect(tester.getSize(find.byType(MvAvatar)), idleSize);
    expect(_hasSpeakingRing(tester), isTrue);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).color ==
                AppBuiltinThemes.green.dark.online,
      ),
      findsOneWidget,
    );
  });
}
