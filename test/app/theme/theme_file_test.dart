// テーマファイルのエンコード / デコード整形・ファイル名・ID 採番・サービスのテスト。
// JSON デコードの異常系は app_palette_test.dart に集約する。

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

import 'theme_test_support.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  group('encode / decode', () {
    test('組み込みテーマを往復でき、schema/version を含む整形 JSON になる', () {
      final def = AppBuiltinThemes.pink;
      final encoded = encodeThemeDefinition(def);
      expect(encoded, contains('"schema": "sardry.theme"'));
      expect(encoded, contains('"version": 1'));
      expect(encoded, endsWith('\n'));
      final decoded = decodeThemeDefinition(encoded);
      expect(decoded, isA<ThemeImportSuccess>());
      expect(decoded.isSuccess, isTrue);
      expect(decoded.definition, def);
      expect(decoded.errorKind, isNull);
    });
  });

  group('ファイル名・ID 衝突', () {
    test('themeFileName は安全な文字だけの sardry-theme-<id>.json になる', () {
      expect(
        themeFileName('custom-sakura-1a2b3c'),
        'sardry-theme-custom-sakura-1a2b3c.json',
      );
      final unsafe = themeFileName('../../Evil Theme!?');
      expect(unsafe, startsWith('sardry-theme-'));
      expect(unsafe, endsWith('.json'));
      expect(unsafe, isNot(contains('/')));
      expect(unsafe, isNot(contains(' ')));
      expect(themeFileName('!!!'), 'sardry-theme-theme.json');
    });

    test('prepareImportedTheme は空き ID を維持し、衝突・組み込み ID を採番する', () {
      final def = AppBuiltinThemes.pink.copyWith(
        id: 'custom-sakura',
        name: '夜桜',
      );
      expect(prepareImportedTheme(def, ['builtin.green']).id, 'custom-sakura');
      final collided = prepareImportedTheme(def, ['custom-sakura']);
      expect(collided.id, 'custom-sakura-2');
      expect(collided.name, '夜桜');
      final builtin = prepareImportedTheme(AppBuiltinThemes.pink, [
        'builtin.pink',
      ]);
      expect(builtin.id, isNot(startsWith('builtin.')));
      expect(appThemeIdPattern.hasMatch(builtin.id), isTrue);
    });

    test('formatThemeFileError は全種別を非空の文言へ変換する', () {
      for (final kind in ThemeFileErrorKind.values) {
        expect(formatThemeFileError(l10n, kind), isNotEmpty, reason: kind.name);
      }
    });
  });

  group('ThemeFileService', () {
    test('exportTheme は JSON バイト列を正しいファイル名・MIME で保存する', () async {
      final picker = FakeThemeFilePicker();
      final service = ThemeFileService(picker: picker);
      final def = AppBuiltinThemes.green.copyWith(
        id: 'custom-test',
        name: 'テスト',
      );
      final result = await service.exportTheme(def, dialogTitle: '書き出し');
      expect(result.isSuccess, isTrue);
      expect(picker.saveCalls, 1);
      expect(picker.dialogTitle, '書き出し');
      expect(picker.fileName, 'sardry-theme-custom-test.json');
      expect(picker.mimeType, 'application/json');
      expect(decodeThemeDefinition(utf8.decode(picker.bytes!)).definition, def);
    });

    test('exportTheme はキャンセルと失敗を区別する', () async {
      final picker = FakeThemeFilePicker()..saveResult = false;
      final service = ThemeFileService(picker: picker);
      final canceled = await service.exportTheme(
        AppBuiltinThemes.green,
        dialogTitle: 'd',
      );
      expect(canceled, isA<ThemeExportCancelled>());
      expect(canceled.isCancelled, isTrue);
      expect(canceled.canceled, isTrue);
      expect(canceled.isSuccess, isFalse);

      final failing = FakeThemeFilePicker()
        ..saveError = StateError('disk full');
      final failed = await ThemeFileService(picker: failing)
          .exportTheme(AppBuiltinThemes.green, dialogTitle: 'd');
      expect(failed, isA<ThemeExportFailure>());
      expect(failed.errorKind, ThemeFileErrorKind.writeFailed);
      expect(failed.canceled, isFalse);
    });

    test(
      'importTheme は success / cancelled / failure の sealed union を返す',
      () async {
        final def = AppBuiltinThemes.blue.copyWith(
          id: 'custom-ocean',
          name: '深海',
        );
        final picker = FakeThemeFilePicker()
          ..pickResult = ThemePickedFile(
            name: 'theme.json',
            bytes: Uint8List.fromList(utf8.encode(encodeThemeDefinition(def))),
          );
        final service = ThemeFileService(picker: picker);
        final ok = await service.importTheme(dialogTitle: '読み込み');
        expect(ok, isA<ThemeImportSuccess>());
        expect(ok.isSuccess, isTrue);
        expect(ok.definition, def);
        expect(picker.dialogTitle, '読み込み');

        picker.pickResult = null;
        final cancelled = await service.importTheme();
        expect(cancelled, isA<ThemeImportCancelled>());
        expect(cancelled.isCancelled, isTrue);
        expect(cancelled.canceled, isTrue);

        picker.pickError = StateError('permission');
        final failed = await service.importTheme();
        expect(failed, isA<ThemeImportFailure>());
        expect(failed.errorKind, ThemeFileErrorKind.readFailed);

        picker.pickError = null;
        picker.pickResult = ThemePickedFile(
          name: 'bad.json',
          bytes: Uint8List.fromList(utf8.encode('{broken')),
        );
        expect(
          (await service.importTheme()).errorKind,
          ThemeFileErrorKind.invalidJson,
        );

        picker.pickResult = ThemePickedFile(
          name: 'binary.json',
          bytes: Uint8List.fromList([0xff, 0xfe, 0xfd]),
        );
        expect(
          (await service.importTheme()).errorKind,
          ThemeFileErrorKind.invalidJson,
        );
      },
    );
  });
}
