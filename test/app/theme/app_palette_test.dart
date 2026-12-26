// AppPalette / AppThemeDefinition の JSON 変換・検証、テーマファイルデコード、
// ThemeData 組み立てのテスト。

import 'dart:convert';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';

AppThemeDefinition _withId(AppThemeDefinition base, String id) =>
    base.copyWith(id: id, name: 'テスト');

void main() {
  group('色文字列の変換', () {
    test('#RRGGBB は不透明として読み込み、書き出しは 6 桁になる', () {
      final c = parseAppColor('#86b300');
      expect(c, const Color(0xFF86B300));
      expect(formatAppColor(c), '#86B300');
    });

    test('#AARRGGBB はアルファ付きで読み書きできる', () {
      final c = parseAppColor('#52000000');
      expect(c, const Color(0x52000000));
      expect(formatAppColor(c), '#52000000');
    });

    test('不正な形式は FormatException', () {
      for (final raw in [
        '',
        '#',
        '#123',
        '#12345',
        '#1234567',
        '86B300',
        '#GGGGGG',
        ' #86B300',
      ]) {
        expect(() => parseAppColor(raw), throwsFormatException, reason: raw);
      }
    });
  });

  group('AppPalette JSON', () {
    test('組み込み全パレットが往復し、JSON キー数が 28 で固定される', () {
      for (final def in AppBuiltinThemes.all) {
        for (final p in [def.dark, def.light]) {
          final json = p.toJson();
          expect(json.keys.toList(), appPaletteTokenKeys);
          expect(json, hasLength(28));
          final restored = AppPalette.fromJson(json, brightness: p.brightness);
          expect(restored, p, reason: '${def.id} ${p.brightness}');
          expect(restored.brightness, p.brightness);
        }
      }
    });

    test('未知キーは無視し、8 桁の shadow を保持する', () {
      final json = {
        ...AppBuiltinThemes.green.dark.toJson(),
        'futureToken': '#123456',
      };
      final p = AppPalette.fromJson(json, brightness: Brightness.dark);
      expect(p, AppBuiltinThemes.green.dark);
      expect(p.toJson()['shadow'], '#52000000');
    });

    test('欠落キーはキー名を含む FormatException', () {
      final json = {...AppBuiltinThemes.green.dark.toJson()}..remove('accent');
      expect(
        () => AppPalette.fromJson(json, brightness: Brightness.dark),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('accent'),
          ),
        ),
      );
    });

    test('型不正・色形式不正は FormatException', () {
      final wrongType = {...AppBuiltinThemes.green.dark.toJson(), 'card': 123};
      expect(
        () => AppPalette.fromJson(wrongType, brightness: Brightness.dark),
        throwsFormatException,
      );
      final badColor = {
        ...AppBuiltinThemes.green.dark.toJson(),
        'danger': '#RGB',
      };
      expect(
        () => AppPalette.fromJson(badColor, brightness: Brightness.dark),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('danger'),
          ),
        ),
      );
    });
  });

  group('AppThemeDefinition JSON', () {
    test('組み込み全テーマが定義 JSON として往復する', () {
      for (final def in AppBuiltinThemes.all) {
        final json = def.toJson();
        expect(json['schema'], 'sardry.theme');
        expect(json['version'], 1);
        expect(json['id'], def.id);
        expect(json['name'], def.name);
        final restored = AppThemeDefinition.fromJson(json);
        expect(restored, def);
        expect(restored.isBuiltin, isTrue);
      }
    });

    test('未知キーはルート・パレットとも無視する', () {
      final json = {
        ...AppBuiltinThemes.pink.toJson(),
        'extra': true,
        'palettes': {
          'dark': {...AppBuiltinThemes.pink.dark.toJson(), 'future': '#000000'},
          'light': AppBuiltinThemes.pink.light.toJson(),
        },
      };
      final restored = AppThemeDefinition.fromJson(json);
      expect(restored, AppBuiltinThemes.pink);
    });

    test('schema / version / id / name / palettes の不正を拒否する', () {
      final base = AppBuiltinThemes.pink.toJson();

      Map<String, Object?> mutated(
        void Function(Map<String, Object?> j) change,
      ) {
        final copy = {...base};
        change(copy);
        return copy;
      }

      expect(
        () => AppThemeDefinition.fromJson(mutated((j) => j['schema'] = 'x')),
        throwsFormatException,
      );
      expect(
        () => AppThemeDefinition.fromJson(mutated((j) => j['version'] = 2)),
        throwsFormatException,
      );
      expect(
        () => AppThemeDefinition.fromJson(mutated((j) => j['version'] = '1')),
        throwsFormatException,
      );
      for (final badId in ['', 'Upper', '-start', 'a b', 'a' * 65]) {
        expect(
          () => AppThemeDefinition.fromJson(mutated((j) => j['id'] = badId)),
          throwsFormatException,
          reason: badId,
        );
      }
      for (final badName in ['', '   ', 'あ' * 41]) {
        expect(
          () =>
              AppThemeDefinition.fromJson(mutated((j) => j['name'] = badName)),
          throwsFormatException,
          reason: badName,
        );
      }
      expect(
        () =>
            AppThemeDefinition.fromJson(mutated((j) => j['palettes'] = 'nope')),
        throwsFormatException,
      );
      expect(
        () => AppThemeDefinition.fromJson(
          mutated((j) => j['palettes'] = {'dark': base['palettes']}),
        ),
        throwsFormatException,
      );
      final dark = AppBuiltinThemes.pink.dark.toJson()..remove('text');
      expect(
        () => AppThemeDefinition.fromJson(
          mutated(
            (j) => j['palettes'] = {'dark': dark, 'light': base['palettes']},
          ),
        ),
        throwsFormatException,
      );
    });

    test('カスタム ID（英小文字・数字・記号）は受理される', () {
      final def = _withId(AppBuiltinThemes.pink, 'custom-sakura-1a2b3c');
      expect(AppThemeDefinition.fromJson(def.toJson()), def);
      expect(def.isBuiltin, isFalse);
    });

    test('テーマ名は書記素クラスタ単位で 1〜40 文字まで', () {
      const family = '👨‍👩‍👧‍👦';
      final base = AppBuiltinThemes.pink.toJson();
      final ok = {...base, 'name': family * 40};
      expect(AppThemeDefinition.fromJson(ok).name, family * 40);
      final tooLong = {...base, 'name': family * 41};
      expect(() => AppThemeDefinition.fromJson(tooLong), throwsFormatException);
    });
  });

  group('テーマファイルのデコード', () {
    Map<String, Object?> baseJson() => AppBuiltinThemes.pink.toJson();

    Map<String, Object?> mutate(void Function(Map<String, Object?> j) change) {
      final json = baseJson();
      change(json);
      return json;
    }

    test('不正 JSON は invalidJson、構造不正は invalidStructure', () {
      expect(
        decodeThemeDefinition('{broken').errorKind,
        ThemeFileErrorKind.invalidJson,
      );
      for (final source in ['[]', '"text"', '42', 'null']) {
        expect(
          decodeThemeDefinition(source).errorKind,
          ThemeFileErrorKind.invalidStructure,
          reason: source,
        );
      }
      final json = baseJson();
      final palettes = json['palettes']! as Map<String, Object?>;
      json['palettes'] = {'dark': palettes['dark']};
      expect(
        decodeThemeDefinition(jsonEncode(json)).errorKind,
        ThemeFileErrorKind.invalidStructure,
      );
    });

    test('schema / version / id / name の不一致を種別で返す', () {
      expect(
        decodeThemeDefinition(jsonEncode(mutate((j) => j['schema'] = 'other')))
            .errorKind,
        ThemeFileErrorKind.schemaMismatch,
      );
      expect(
        decodeThemeDefinition(jsonEncode(mutate((j) => j['version'] = 2)))
            .errorKind,
        ThemeFileErrorKind.versionMismatch,
      );
      expect(
        decodeThemeDefinition(jsonEncode(mutate((j) => j['version'] = '1')))
            .errorKind,
        ThemeFileErrorKind.versionMismatch,
      );
      expect(
        decodeThemeDefinition(jsonEncode(mutate((j) => j['id'] = 'Bad ID')))
            .errorKind,
        ThemeFileErrorKind.invalidId,
      );
      expect(
        decodeThemeDefinition(jsonEncode(mutate((j) => j['name'] = '')))
            .errorKind,
        ThemeFileErrorKind.invalidName,
      );
      expect(
        decodeThemeDefinition(jsonEncode(mutate((j) => j['name'] = 'あ' * 41)))
            .errorKind,
        ThemeFileErrorKind.invalidName,
      );
    });

    test('トークン欠落は missingToken、色形式・型不正は invalidColor', () {
      Map<String, Object?> editDark(
        void Function(Map<String, Object?> dark) change,
      ) {
        final json = baseJson();
        final palettes = json['palettes']! as Map<String, Object?>;
        final dark = Map<String, Object?>.from(
          palettes['dark']! as Map<String, Object?>,
        );
        change(dark);
        palettes['dark'] = dark;
        return json;
      }

      final missing = decodeThemeDefinition(
        jsonEncode(editDark((d) => d.remove('accent'))),
      );
      expect(missing.errorKind, ThemeFileErrorKind.missingToken);
      expect(missing.message, contains('accent'));

      expect(
        decodeThemeDefinition(jsonEncode(editDark((d) => d['danger'] = '#RGB')))
            .errorKind,
        ThemeFileErrorKind.invalidColor,
      );
      expect(
        decodeThemeDefinition(jsonEncode(editDark((d) => d['card'] = 123)))
            .errorKind,
        ThemeFileErrorKind.invalidColor,
      );
    });
  });

  group('派生ヘルパー', () {
    test('accentGradient / meterGradient はパレットの色を使う', () {
      final p = AppBuiltinThemes.blue.dark;
      expect(p.accentGradient.colors, [p.accent, p.accentGradientEnd]);
      expect(p.meterGradient.colors, [
        p.accent,
        p.accentGradientEnd,
        p.warning,
        p.danger,
      ]);
      expect(p.meterGradient.stops, [0, 0.68, 0.86, 1]);
    });

    test('avatarColorFor は同じ種で安定し、固定 8 色から選ぶ', () {
      expect(AppPalette.avatarPalette, hasLength(8));
      for (final seed in ['@alice:example.org', '@bob:example.org', 'room']) {
        final c = AppPalette.avatarColorFor(seed);
        expect(AppPalette.avatarPalette, contains(c));
        expect(AppPalette.avatarColorFor(seed), c);
      }
    });

    test('readableForegroundOn は全アバター色で 4.5 以上のコントラストを確保する', () {
      for (final background in AppPalette.avatarPalette) {
        final foreground = readableForegroundOn(background);
        expect(
          contrastRatio(foreground, background),
          greaterThanOrEqualTo(4.5),
          reason: 'background: $background',
        );
      }
      expect(readableForegroundOn(Colors.white), isNot(Colors.white));
      expect(readableForegroundOn(Colors.black), Colors.white);
    });

    test('AppTypography は全スタイルが等しければ等価', () {
      final p = AppBuiltinThemes.green.dark;
      final a = AppTypography.fromPalette(p);
      final b = AppTypography.fromPalette(p);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(AppTypography.fromPalette(AppBuiltinThemes.green.light)));
      final themeA = buildAppTheme(p).extension<AppThemeData>();
      final themeB = buildAppTheme(p).extension<AppThemeData>();
      expect(themeA, themeB);
      expect(themeA.hashCode, themeB.hashCode);
    });

    test('AppTypography はパレットの色を使う', () {
      final p = AppBuiltinThemes.pink.light;
      final t = AppTypography.fromPalette(p);
      expect(t.header.color, p.textStrong);
      expect(t.room.color, p.textMuted);
      expect(t.message.color, p.text);
      expect(t.time.color, p.textDim);
      expect(t.handle.color, p.textDim);
      expect(t.code.color, p.accentCode);
      expect(t.handle.fontFamily, MvFonts.mono);
      expect(t.code.fontFamily, MvFonts.mono);
    });
  });

  group('buildAppTheme', () {
    test('buildAppTheme は明暗に応じた ThemeData と拡張を返す', () {
      for (final p in [
        AppBuiltinThemes.green.dark,
        AppBuiltinThemes.green.light,
      ]) {
        final theme = buildAppTheme(p);
        expect(theme.brightness, p.brightness);
        expect(theme.scaffoldBackgroundColor, p.base);
        expect(theme.colorScheme.primary, p.accentBright);
        expect(theme.colorScheme.onPrimary, p.onAccent);
        expect(theme.colorScheme.surface, p.card);
        expect(theme.colorScheme.onSurface, p.text);
        expect(theme.colorScheme.error, p.danger);
        expect(
          theme.appBarTheme.systemOverlayStyle,
          p.brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
        );
        expect(
          theme.textButtonTheme.style?.foregroundColor?.resolve({}),
          p.accentText,
        );
        expect(theme.sliderTheme.thumbColor, p.accentText);
        expect(theme.sliderTheme.thumbShape, isNotNull);
        final ext = theme.extension<AppThemeData>();
        expect(ext, isNotNull);
        expect(ext!.palette, p);
        expect(ext.text.header.color, p.textStrong);
        expect(ext.text.code.color, p.accentCode);
      }
    });

    test('AppThemeData.lerp はパレットと文字スタイルを補間する', () {
      final a = buildAppTheme(AppBuiltinThemes.green.dark)
          .extension<AppThemeData>()!;
      final b = buildAppTheme(AppBuiltinThemes.green.light)
          .extension<AppThemeData>()!;
      final mid = a.lerp(b, 0.5);
      expect(
        mid.palette.accent,
        Color.lerp(a.palette.accent, b.palette.accent, 0.5),
      );
      expect(mid.palette.brightness, Brightness.light);
      expect(a.lerp(b, 0.4).palette.brightness, Brightness.dark);
      final end = a.lerp(b, 1.0);
      expect(end.palette.brightness, Brightness.light);
      expect(end.palette.card, b.palette.card);
      expect(end.text.header.color, b.text.header.color);
      expect(a.copyWith(palette: b.palette).palette, b.palette);
    });
  });
}
