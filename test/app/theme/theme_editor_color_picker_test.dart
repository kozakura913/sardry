// テーマエディタのカラーピッカー・スウォッチの Widget テスト。

import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

import 'theme_test_support.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  testWidgets('カラーピッカーを開いて色変更・プリセットを即時反映できる', (tester) async {
    await pumpThemeEditor(tester);
    await tester.tap(find.byKey(const Key('themeEditor.color.accent.picker')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('themeEditor.picker')), findsOneWidget);
    expect(find.byType(ColorPicker), findsOneWidget);
    final picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.hexInputBar, isFalse);
    expect(picker.labelTypes, isEmpty);
    expect(picker.enableAlpha, isFalse);
    expect(picker.colorPickerWidth, equals(280));
    expect(find.byKey(const Key('themeEditor.color.accent.hex')), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      findsNothing,
    );

    picker.onColorChanged(const Color(0xFF123456));
    await tester.pump();
    expect(
      tester
          .widget<ColorPicker>(find.byKey(const Key('themeEditor.picker')))
          .pickerColor,
      const Color(0xFF123456),
    );
    expect(previewPalette(tester).accent, const Color(0xFF123456));

    await tester.tap(find.byKey(const Key('themeEditor.picker.preset.11')));
    await tester.pump();
    expect(
      tester
          .widget<ColorPicker>(find.byKey(const Key('themeEditor.picker')))
          .pickerColor,
      const Color(0xFFC95B84),
    );
    expect(previewPalette(tester).accent, const Color(0xFFC95B84));

    await tester.tap(find.text(l10n.commonClose));
    await tester.pumpAndSettle();
    expect(previewPalette(tester).accent, const Color(0xFFC95B84));
  });

  testWidgets('無彩色でも色相が保持され、彩度を戻すと元の色相に戻る', (tester) async {
    await pumpThemeEditor(tester);
    await tester.tap(find.byKey(const Key('themeEditor.color.accent.picker')));
    await tester.pumpAndSettle();

    final initial = HSVColor.fromColor(const Color(0xFF86B300));
    var picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.pickerHsvColor!.hue, closeTo(initial.hue, 0.01));

    // HSV 彩度 0 でも色相を保持する。
    picker.onHsvColorChanged!(picker.pickerHsvColor!.withSaturation(0));
    await tester.pump();
    picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.pickerHsvColor!.saturation, 0);
    expect(picker.pickerHsvColor!.hue, closeTo(initial.hue, 0.01));

    picker.onHsvColorChanged!(
      picker.pickerHsvColor!.withSaturation(initial.saturation),
    );
    await tester.pump();
    picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.pickerHsvColor!.hue, closeTo(initial.hue, 0.01));
    expect(picker.pickerColor, const Color(0xFF86B300));

    // グレー・白・黒の選択でも直前の色相を保持する。
    for (final achromatic in [
      const Color(0xFF808080),
      Colors.white,
      Colors.black,
    ]) {
      picker.onColorChanged(achromatic);
      await tester.pump();
      picker = tester.widget<ColorPicker>(
        find.byKey(const Key('themeEditor.picker')),
      );
      expect(picker.pickerColor, achromatic);
      expect(picker.pickerHsvColor!.hue, closeTo(initial.hue, 0.01));
    }

    picker.onColorChanged(Colors.white);
    await tester.pump();
    picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    picker.onHsvColorChanged!(
      picker.pickerHsvColor!.withSaturation(initial.saturation),
    );
    await tester.pump();
    picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.pickerHsvColor!.hue, closeTo(initial.hue, 0.01));
    expect(
      HSVColor.fromColor(picker.pickerColor).hue,
      closeTo(initial.hue, 0.1),
    );
  });

  testWidgets('shadow は alpha を保持し非 shadow は不透明に正規化される', (tester) async {
    final container = await pumpThemeEditor(tester);
    await enterThemeName(tester, 'Alpha');

    await tester.tap(find.byKey(const Key('themeEditor.color.accent.picker')));
    await tester.pumpAndSettle();
    var picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.enableAlpha, isFalse);
    picker.onColorChanged(const Color(0x80123456));
    await tester.pump();
    picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.pickerColor, const Color(0xFF123456));
    await tester.tap(find.text(l10n.commonClose));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('themeEditor.detailsToggle')));
    await tester.pumpAndSettle();
    final shadowPicker = find.byKey(
      const Key('themeEditor.detailColor.shadow.picker'),
    );
    await tester.ensureVisible(shadowPicker);
    await tester.pumpAndSettle();
    await tester.tap(shadowPicker);
    await tester.pumpAndSettle();
    picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.enableAlpha, isTrue);
    picker.onColorChanged(const Color(0x80123456));
    await tester.pump();
    picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect((picker.pickerColor.a * 255).round(), 0x80);
    await tester.tap(find.text(l10n.commonClose));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();
    final def = container
        .read(themeSettingsProvider)
        .value!
        .customThemes
        .single;
    expect(def.dark.accent, const Color(0xFF123456));
    expect((def.dark.accent.a * 255).round(), 0xFF);
    expect((def.dark.shadow.a * 255).round(), 0x80);
  });

  testWidgets('ライトテーマでも暗いスウォッチ上の色変更アイコンが視認できる', (tester) async {
    const darkSwatch = Color(0xFF111215);
    final palette = AppBuiltinThemes.green.light.withColor(
      AppColorToken.accent,
      darkSwatch,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.light),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ThemeColorField(
            token: AppColorToken.accent,
            palette: palette,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    final icon = tester.widget<Icon>(find.byIcon(Icons.colorize));
    expect(icon.color, readableForegroundOn(darkSwatch));
    expect(contrastRatio(icon.color!, darkSwatch), greaterThanOrEqualTo(4.5));
    expect(icon.color, isNot(AppBuiltinThemes.green.light.textStrong));
    expect(icon.color, isNot(AppBuiltinThemes.green.light.text));
  });

  testWidgets('360px 幅でもカラーピッカーがはみ出さずに開ける', (tester) async {
    await pumpThemeEditor(tester, size: const Size(360, 800));
    await tester.tap(find.byKey(const Key('themeEditor.color.accent.picker')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final picker = tester.widget<ColorPicker>(
      find.byKey(const Key('themeEditor.picker')),
    );
    expect(picker.colorPickerWidth, greaterThan(0));
    expect(picker.colorPickerWidth, lessThanOrEqualTo(232.0));
    final dialogRect = tester.getRect(find.byType(AlertDialog));
    expect(dialogRect.left, greaterThanOrEqualTo(0));
    expect(dialogRect.right, lessThanOrEqualTo(360));
  });

  testWidgets('コントラスト不足を警告し、ライブプレビューへ即時反映する', (tester) async {
    await pumpThemeEditor(tester);
    await tester.tap(find.byKey(const Key('themeEditor.color.text.picker')));
    await tester.pumpAndSettle();
    tester
        .widget<ColorPicker>(find.byKey(const Key('themeEditor.picker')))
        .onColorChanged(const Color(0xFF111111));
    await tester.pump();
    await tester.tap(find.text(l10n.commonClose));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('themeEditor.color.text.warning')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('themeEditor.color.accent.picker')));
    await tester.pumpAndSettle();
    tester
        .widget<ColorPicker>(find.byKey(const Key('themeEditor.picker')))
        .onColorChanged(const Color(0xFF123456));
    await tester.pump();
    await tester.tap(find.text(l10n.commonClose));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('themeEditor.preview')), findsOneWidget);
    expect(previewPalette(tester).accent, const Color(0xFF123456));
    expect(
      find.byKey(const Key('themeEditor.contrastSummary')),
      findsOneWidget,
    );
  });
}
