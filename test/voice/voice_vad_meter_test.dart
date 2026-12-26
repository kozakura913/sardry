// VAD メーターのしきい値つまみの配色テスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/voice/ui/voice_vad_meter.dart';

void main() {
  Future<void> pump(WidgetTester tester, AppPalette palette) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(palette),
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: VoiceVadMeter(
              level: const Stream<double>.empty(),
              threshold: -40,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('しきい値つまみはダーク・ライト両方でテーマの textStrong を使う', (tester) async {
    for (final palette in [
      AppBuiltinThemes.green.dark,
      AppBuiltinThemes.green.light,
    ]) {
      await pump(tester, palette);
      final thumb = tester.widget<Container>(
        find.byKey(const Key('voiceVadMeter.thumb')),
      );
      final decoration = thumb.decoration! as BoxDecoration;
      expect(decoration.color, palette.textStrong);
      expect((decoration.border! as Border).top.color, palette.accentBright);
    }
  });
}
