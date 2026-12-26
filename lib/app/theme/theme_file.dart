// テーマ定義の JSON エンコード / デコードとファイル入出力。

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../l10n/generated/app_localizations.dart';
import 'app_palette.dart';
import 'theme_ids.dart';

part 'theme_file.freezed.dart';

/// テーマファイル入出力のエラー種別。
enum ThemeFileErrorKind {
  readFailed,
  invalidJson,
  schemaMismatch,
  versionMismatch,
  missingToken,
  invalidColor,
  invalidName,
  invalidId,
  invalidStructure,
  writeFailed,
}

/// テーマのインポート結果。
@freezed
sealed class ThemeImportResult with _$ThemeImportResult {
  const factory ThemeImportResult.success(AppThemeDefinition definition) =
      ThemeImportSuccess;

  const factory ThemeImportResult.cancelled() = ThemeImportCancelled;

  const factory ThemeImportResult.failure(
    ThemeFileErrorKind errorKind, [
    String? message,
  ]) = ThemeImportFailure;
}

extension ThemeImportResultX on ThemeImportResult {
  bool get isSuccess => this is ThemeImportSuccess;

  bool get isCancelled => this is ThemeImportCancelled;

  bool get canceled => this is ThemeImportCancelled;

  AppThemeDefinition? get definition => switch (this) {
    ThemeImportSuccess(:final definition) => definition,
    _ => null,
  };

  ThemeFileErrorKind? get errorKind => switch (this) {
    ThemeImportFailure(:final errorKind) => errorKind,
    _ => null,
  };

  String? get message => switch (this) {
    ThemeImportFailure(:final message) => message,
    _ => null,
  };
}

/// テーマのエクスポート結果。
@freezed
sealed class ThemeExportResult with _$ThemeExportResult {
  const factory ThemeExportResult.success() = ThemeExportSuccess;

  const factory ThemeExportResult.cancelled() = ThemeExportCancelled;

  const factory ThemeExportResult.failure(
    ThemeFileErrorKind errorKind, [
    String? message,
  ]) = ThemeExportFailure;
}

extension ThemeExportResultX on ThemeExportResult {
  bool get isSuccess => this is ThemeExportSuccess;

  bool get isCancelled => this is ThemeExportCancelled;

  bool get canceled => this is ThemeExportCancelled;

  ThemeFileErrorKind? get errorKind => switch (this) {
    ThemeExportFailure(:final errorKind) => errorKind,
    _ => null,
  };

  String? get message => switch (this) {
    ThemeExportFailure(:final message) => message,
    _ => null,
  };
}

/// テーマ定義を整形済み JSON 文字列へエンコードする。
String encodeThemeDefinition(AppThemeDefinition definition) =>
    '${const JsonEncoder.withIndent('  ').convert(definition.toJson())}\n';

/// JSON 文字列を検証してテーマ定義へデコードする。
ThemeImportResult decodeThemeDefinition(String source) {
  Object? decoded;
  try {
    decoded = jsonDecode(source);
  } on FormatException catch (e) {
    return ThemeImportResult.failure(ThemeFileErrorKind.invalidJson, e.message);
  }
  if (decoded is! Map) {
    return const ThemeImportResult.failure(
      ThemeFileErrorKind.invalidStructure,
      'root must be a JSON object',
    );
  }
  final map = <String, Object?>{};
  for (final entry in decoded.entries) {
    if (entry.key is! String) {
      return const ThemeImportResult.failure(
        ThemeFileErrorKind.invalidStructure,
        'keys must be strings',
      );
    }
    map[entry.key as String] = entry.value;
  }
  try {
    return ThemeImportResult.success(AppThemeDefinition.fromJson(map));
  } on AppThemeValidationException catch (e) {
    return ThemeImportResult.failure(_mapValidationKind(e.kind), e.message);
  } on FormatException catch (e) {
    return ThemeImportResult.failure(
      ThemeFileErrorKind.invalidStructure,
      e.message,
    );
  }
}

ThemeFileErrorKind _mapValidationKind(AppThemeValidationKind kind) =>
    switch (kind) {
      AppThemeValidationKind.structure => ThemeFileErrorKind.invalidStructure,
      AppThemeValidationKind.schema => ThemeFileErrorKind.schemaMismatch,
      AppThemeValidationKind.version => ThemeFileErrorKind.versionMismatch,
      AppThemeValidationKind.id => ThemeFileErrorKind.invalidId,
      AppThemeValidationKind.name => ThemeFileErrorKind.invalidName,
      AppThemeValidationKind.missingToken => ThemeFileErrorKind.missingToken,
      AppThemeValidationKind.invalidColor => ThemeFileErrorKind.invalidColor,
    };

/// ファイル名に使える安全な ID 部分へ正規化する。
String sanitizeThemeFileId(String id) {
  var s = id.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]+'), '-');
  s = s.replaceAll(RegExp(r'-+'), '-');
  while (s.isNotEmpty && (s.startsWith('-') || s.startsWith('.'))) {
    s = s.substring(1);
  }
  while (s.isNotEmpty && (s.endsWith('-') || s.endsWith('.'))) {
    s = s.substring(0, s.length - 1);
  }
  if (s.isEmpty) s = 'theme';
  if (s.length > appThemeIdMaxLength) {
    s = s.substring(0, appThemeIdMaxLength);
  }
  return s;
}

/// 書き出しファイル名（`sardry-theme-<id>.json`）。
String themeFileName(String id) =>
    'sardry-theme-${sanitizeThemeFileId(id)}.json';

/// 読み込み時に ID 衝突を解決したテーマ定義を返す。
AppThemeDefinition prepareImportedTheme(
  AppThemeDefinition definition,
  Iterable<String> existingIds,
) {
  final id = resolveImportedThemeId(definition.id, existingIds);
  return id == definition.id ? definition : definition.copyWith(id: id);
}

/// ファイルピッカーから読み取ったファイル。
@immutable
class ThemePickedFile {
  const ThemePickedFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// ファイル選択ダイアログの薄い抽象。テストで差し替えられるようにする。
abstract class ThemeFilePicker {
  Future<bool> saveFile({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  });

  Future<ThemePickedFile?> pickFile({String? dialogTitle});
}

/// `file_picker` を使う既定の実装。
class FilePickerThemeFilePicker implements ThemeFilePicker {
  const FilePickerThemeFilePicker();

  @override
  Future<bool> saveFile({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );
    return saved != null;
  }

  @override
  Future<ThemePickedFile?> pickFile({String? dialogTitle}) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: dialogTitle,
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (files.isEmpty) return null;
    final file = files.first;
    final bytes = await file.readAsBytes();
    return ThemePickedFile(name: file.name, bytes: bytes);
  }
}

/// テーマの書き出し・読み込みサービス。
class ThemeFileService {
  const ThemeFileService({this.picker = const FilePickerThemeFilePicker()});

  final ThemeFilePicker picker;

  Future<ThemeExportResult> exportTheme(
    AppThemeDefinition definition, {
    required String dialogTitle,
    String? fileName,
  }) async {
    final name = fileName ?? themeFileName(definition.id);
    final bytes = Uint8List.fromList(
      utf8.encode(encodeThemeDefinition(definition)),
    );
    try {
      final saved = await picker.saveFile(
        dialogTitle: dialogTitle,
        fileName: name,
        bytes: bytes,
        mimeType: 'application/json',
      );
      return saved
          ? const ThemeExportResult.success()
          : const ThemeExportResult.cancelled();
    } catch (e) {
      return ThemeExportResult.failure(ThemeFileErrorKind.writeFailed, '$e');
    }
  }

  /// ファイルを選択して読み込む。キャンセル時は cancelled。
  Future<ThemeImportResult> importTheme({String? dialogTitle}) async {
    ThemePickedFile? picked;
    try {
      picked = await picker.pickFile(dialogTitle: dialogTitle);
    } catch (e) {
      return ThemeImportResult.failure(ThemeFileErrorKind.readFailed, '$e');
    }
    if (picked == null) return const ThemeImportResult.cancelled();
    String source;
    try {
      source = utf8.decode(picked.bytes);
    } on FormatException catch (e) {
      return ThemeImportResult.failure(
        ThemeFileErrorKind.invalidJson,
        e.message,
      );
    }
    return decodeThemeDefinition(source);
  }
}

/// UI で表示するエラーメッセージへ変換する。
String formatThemeFileError(AppLocalizations l10n, ThemeFileErrorKind kind) =>
    switch (kind) {
      ThemeFileErrorKind.readFailed => l10n.settingsThemeErrorReadFailed,
      ThemeFileErrorKind.invalidJson => l10n.settingsThemeErrorInvalidJson,
      ThemeFileErrorKind.schemaMismatch => l10n.settingsThemeErrorSchema,
      ThemeFileErrorKind.versionMismatch => l10n.settingsThemeErrorVersion,
      ThemeFileErrorKind.missingToken => l10n.settingsThemeErrorMissingToken,
      ThemeFileErrorKind.invalidColor => l10n.settingsThemeErrorInvalidColor,
      ThemeFileErrorKind.invalidName => l10n.settingsThemeErrorInvalidName,
      ThemeFileErrorKind.invalidId => l10n.settingsThemeErrorInvalidId,
      ThemeFileErrorKind.invalidStructure =>
        l10n.settingsThemeErrorInvalidStructure,
      ThemeFileErrorKind.writeFailed => l10n.settingsThemeErrorWriteFailed,
    };

final themeFileServiceProvider = Provider<ThemeFileService>(
  (ref) => const ThemeFileService(),
);
