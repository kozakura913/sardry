// AppColorToken / AppColorTokenGroup の定義とパレット操作・コントラストのテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  test('28 トークンを持ち、jsonKey が一意で宣言順のキー一覧と一致する', () {
    expect(AppColorToken.values, hasLength(28));
    final keys = [for (final t in AppColorToken.values) t.jsonKey];
    expect(keys.toSet(), hasLength(28));
    expect(appPaletteTokenKeys, keys);
    for (final token in AppColorToken.values) {
      expect(AppColorToken.fromJsonKey(token.jsonKey), token);
    }
    expect(AppColorToken.fromJsonKey('unknown'), isNull);
  });

  test('グループごとのトークン数と表示名が定義されている', () {
    int count(AppColorTokenGroup group) =>
        AppColorToken.values.where((t) => t.group == group).length;
    expect(count(AppColorTokenGroup.surfaces), 8);
    expect(count(AppColorTokenGroup.text), 5);
    expect(count(AppColorTokenGroup.accent), 8);
    expect(count(AppColorTokenGroup.status), 6);
    expect(count(AppColorTokenGroup.effect), 1);
    for (final group in AppColorTokenGroup.values) {
      expect(group.label(l10n), isNotEmpty, reason: group.name);
    }
  });

  test('全トークンに日本語ラベルがある', () {
    final labels = <String>{};
    for (final token in AppColorToken.values) {
      final label = token.label(l10n);
      expect(label, isNotEmpty, reason: token.jsonKey);
      labels.add(label);
    }
    expect(labels, hasLength(28));
  });

  test('コントラスト基準が全トークンに漏れなく定義されている', () {
    const textTokens = [
      AppColorToken.textStrong,
      AppColorToken.text,
      AppColorToken.textSoft,
      AppColorToken.textMuted,
      AppColorToken.textDim,
    ];
    for (final token in textTokens) {
      final req = token.contrastRequirement!;
      expect(req.backgrounds, [AppColorToken.card, AppColorToken.background]);
      expect(req.minRatio, 4.5);
    }
    expect(AppColorToken.accentText.contrastRequirement!.backgrounds, [
      AppColorToken.card,
      AppColorToken.accentSurface,
    ]);
    expect(AppColorToken.accentText.contrastRequirement!.minRatio, 4.5);
    expect(AppColorToken.onAccent.contrastRequirement!.backgrounds, [
      AppColorToken.accentBright,
    ]);
    expect(AppColorToken.onAccent.contrastRequirement!.minRatio, 4.5);
    const accentTokens = [AppColorToken.accent, AppColorToken.accentBright];
    for (final token in accentTokens) {
      final req = token.contrastRequirement!;
      expect(req.backgrounds, [AppColorToken.background, AppColorToken.card]);
      expect(req.minRatio, 3.0);
    }
    expect(AppColorToken.accentCode.contrastRequirement!.backgrounds, [
      AppColorToken.card,
    ]);
    expect(AppColorToken.accentCode.contrastRequirement!.minRatio, 4.5);
    const statusTokens = [
      AppColorToken.danger,
      AppColorToken.warning,
      AppColorToken.info,
      AppColorToken.online,
      AppColorToken.idle,
    ];
    for (final token in statusTokens) {
      final req = token.contrastRequirement!;
      expect(req.backgrounds, [AppColorToken.card]);
      expect(req.minRatio, 3.0);
    }
    const excludedTokens = [
      AppColorToken.background,
      AppColorToken.base,
      AppColorToken.card,
      AppColorToken.cardRaised,
      AppColorToken.input,
      AppColorToken.hover,
      AppColorToken.border,
      AppColorToken.borderStrong,
      AppColorToken.accentGradientEnd,
      AppColorToken.accentSurface,
      AppColorToken.accentSurfaceDeep,
      AppColorToken.dangerSurface,
      AppColorToken.shadow,
    ];
    for (final token in excludedTokens) {
      expect(token.contrastRequirement, isNull, reason: token.jsonKey);
    }
    final covered = <AppColorToken>{
      ...textTokens,
      AppColorToken.accentText,
      AppColorToken.onAccent,
      ...accentTokens,
      AppColorToken.accentCode,
      ...statusTokens,
      ...excludedTokens,
    };
    expect(covered, AppColorToken.values.toSet());
  });

  test('colorOf / withColor が全トークンで往復する', () {
    final palette = AppBuiltinThemes.green.dark;
    for (final token in AppColorToken.values) {
      expect(
        palette.colorOf(token),
        parseAppColor(palette.toJson()[token.jsonKey]! as String),
      );
      final changed = palette.withColor(token, const Color(0xFF123456));
      expect(changed.colorOf(token), const Color(0xFF123456));
      for (final other in AppColorToken.values) {
        if (other == token) continue;
        expect(
          changed.colorOf(other),
          palette.colorOf(other),
          reason: '${token.jsonKey} の変更が ${other.jsonKey} に影響しない',
        );
      }
    }
  });

  test('contrastRatioForToken は基準の最悪値を返し、対象外は null', () {
    final palette = AppBuiltinThemes.green.dark;
    expect(
      contrastRatioForToken(palette, AppColorToken.shadow, palette.shadow),
      isNull,
    );
    expect(
      contrastRatioForToken(palette, AppColorToken.onAccent, palette.onAccent),
      closeTo(contrastRatio(palette.onAccent, palette.accentBright), 0.001),
    );
    final textRatio = contrastRatioForToken(
      palette,
      AppColorToken.text,
      palette.text,
    )!;
    expect(
      textRatio,
      closeTo(
        [
          contrastRatio(palette.text, palette.card),
          contrastRatio(palette.text, palette.background),
        ].reduce((a, b) => a < b ? a : b),
        0.001,
      ),
    );
  });

  group('コントラスト', () {
    test('contrastRatio は白黒で 21、同色で 1', () {
      expect(contrastRatio(Colors.black, Colors.white), closeTo(21, 0.01));
      expect(
        contrastRatio(const Color(0xFF86B300), const Color(0xFF86B300)),
        closeTo(1, 0.0001),
      );
    });

    test('組み込み 6 テーマ × ダーク/ライトが WCAG の基準を満たす', () {
      const surfaces = ['background', 'base', 'card', 'cardRaised'];
      for (final def in AppBuiltinThemes.all) {
        for (final p in [def.dark, def.light]) {
          final label = '${def.id} ${p.brightness.name}';
          Color surface(String name) => switch (name) {
            'background' => p.background,
            'base' => p.base,
            'card' => p.card,
            'cardRaised' => p.cardRaised,
            _ => throw StateError(name),
          };
          final texts = <String, Color>{
            'textStrong': p.textStrong,
            'text': p.text,
            'textSoft': p.textSoft,
            'textMuted': p.textMuted,
            'textDim': p.textDim,
          };
          for (final entry in texts.entries) {
            for (final s in surfaces) {
              expect(
                contrastRatio(entry.value, surface(s)),
                greaterThanOrEqualTo(4.5),
                reason: '$label: ${entry.key} on $s',
              );
            }
          }
          for (final s in [...surfaces, 'accentSurface']) {
            final bg = s == 'accentSurface' ? p.accentSurface : surface(s);
            expect(
              contrastRatio(p.accentText, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$label: accentText on $s',
            );
          }
          for (final bg in [p.accentBright, p.accent, p.accentGradientEnd]) {
            expect(
              contrastRatio(p.onAccent, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$label: onAccent on accent tokens',
            );
          }
          for (final s in ['input', 'hover', 'accentSurface']) {
            final bg = switch (s) {
              'input' => p.input,
              'hover' => p.hover,
              _ => p.accentSurface,
            };
            expect(
              contrastRatio(p.textDim, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$label: textDim on $s',
            );
          }
          for (final status in [
            p.danger,
            p.warning,
            p.info,
            p.online,
            p.idle,
          ]) {
            for (final bg in [p.card, p.cardRaised]) {
              expect(
                contrastRatio(status, bg),
                greaterThanOrEqualTo(4.5),
                reason: '$label: status color as text',
              );
            }
          }
          final onError = buildAppTheme(p).colorScheme.onError;
          expect(
            contrastRatio(onError, p.danger),
            greaterThanOrEqualTo(4.5),
            reason: '$label: onError on danger',
          );
          expect(
            onError == Colors.white || onError == p.background,
            isTrue,
            reason: '$label: onError should be white or background',
          );
          for (final accent in [p.accent, p.accentBright]) {
            for (final s in surfaces) {
              expect(
                contrastRatio(accent, surface(s)),
                greaterThanOrEqualTo(3.0),
                reason: '$label: $accent on $s',
              );
            }
          }
        }
      }
    });

    test('グレーテーマもステータス色は有色のまま', () {
      for (final p in [
        AppBuiltinThemes.gray.dark,
        AppBuiltinThemes.gray.light,
      ]) {
        for (final c in [p.danger, p.warning, p.info, p.online]) {
          final channels = [
            (c.r * 255).round(),
            (c.g * 255).round(),
            (c.b * 255).round(),
          ];
          final spread =
              channels.reduce((a, b) => a > b ? a : b) -
              channels.reduce((a, b) => a < b ? a : b);
          expect(spread, greaterThan(40));
        }
      }
    });
  });
}
