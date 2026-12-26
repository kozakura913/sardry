// 添付ファイルの前処理（HEIC 変換・メタデータ除去・確認ダイアログ）と送信時の画像リサイズ・WebP 変換。

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart'
    show
        PreparedAttachment,
        RawAttachment,
        prepareAttachments,
        prepareImageForUpload,
        replaceExtensionWithWebp;

import '../../app/l10n.dart';
import '../../core/logging.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/heic_converter.dart' show HeicToJpegConverter;

export 'package:sardry_image_tools/sardry_image_tools.dart'
    show PreparedAttachment, RawAttachment, kDefaultMaxImageDimension;

/// 添付ファイルの前処理関数の型。
typedef ComposerAttachmentPreprocessor =
    Future<List<PreparedAttachment>> Function(
      List<RawAttachment> files, {
      required BuildContext context,
      required HeicToJpegConverter heicConverter,
    });

/// テストで差し替え可能な添付ファイルの前処理。
final attachmentPreprocessorProvider = Provider<ComposerAttachmentPreprocessor>(
  (ref) => prepareAttachmentsForComposer,
);

/// 送信時に前処理された添付ファイル（バイト列とファイル名）。
typedef PreparedUploadFile = ({Uint8List bytes, String name});

/// 送信時の 1 パス画像変換（縮小・WebP 変換）関数の型。
typedef UploadImageProcessor = Future<PreparedUploadFile> Function(
  Uint8List bytes, {
  required String name,
  required int? maxDimension,
  required bool convertJpegAndPngToWebp,
});

/// テストで差し替え可能な送信時の画像前処理。
final uploadImageProcessorProvider = Provider<UploadImageProcessor>(
  (ref) =>
      (
        bytes, {
        required name,
        required maxDimension,
        required convertJpegAndPngToWebp,
      }) async {
        final result = await prepareImageForUpload(
          bytes,
          maxDimension: maxDimension,
          convertJpegAndPngToWebp: convertJpegAndPngToWebp,
          onWarning: (message, [error, stackTrace]) =>
              log('chat').warning(message, error, stackTrace),
        );
        final nextName = result.convertedToWebp
            ? replaceExtensionWithWebp(name)
            : name;
        return (bytes: result.bytes, name: nextName);
      },
);

/// 未変換 HEIC の添付確認ダイアログ。承認なら `true`、拒否・外側タップなら `false` または `null`。
Future<bool?> showHeicAttachConfirmDialog(
  BuildContext context, {
  required List<String> heicFileNames,
  required bool hasOtherFiles,
}) {
  final l10n = context.l10n;
  final count = heicFileNames.length;
  final message = count == 1
      ? l10n.chatHeicAttachConfirmMessageSingle(heicFileNames.first)
      : l10n.chatHeicAttachConfirmMessageMultiple(
          count,
          _summarizeNames(heicFileNames, l10n),
        );
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.chatHeicAttachConfirmTitle),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            hasOtherFiles
                ? l10n.chatHeicAttachExcludeAction
                : l10n.commonCancel,
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.chatAttachConfirmAction),
        ),
      ],
    ),
  );
}

/// メタデータ除去に失敗した画像の添付確認ダイアログ。
/// 承認なら `true`、拒否・外側タップなら `false` または `null`。
Future<bool?> showMetadataStripFailedConfirmDialog(
  BuildContext context, {
  required List<String> fileNames,
  required bool hasOtherFiles,
}) {
  final l10n = context.l10n;
  final count = fileNames.length;
  final message = count == 1
      ? l10n.chatMetadataStripConfirmMessageSingle(fileNames.first)
      : l10n.chatMetadataStripConfirmMessageMultiple(
          count,
          _summarizeNames(fileNames, l10n),
        );
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.chatMetadataStripConfirmTitle),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            hasOtherFiles
                ? l10n.chatMetadataStripExcludeAction
                : l10n.commonCancel,
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.chatAttachConfirmAction),
        ),
      ],
    ),
  );
}

String _summarizeNames(List<String> names, AppLocalizations l10n) {
  final separator = l10n.chatAttachConfirmNamesSeparator;
  if (names.length > 3) {
    return l10n.chatAttachConfirmNamesOverflow(
      names.take(3).join(separator),
      names.length - 3,
    );
  }
  return names.join(separator);
}

/// 添付ファイルを前処理して返す。
///
/// 対応画像（JPEG / PNG / WebP / TIFF / SVG）はメタデータを除去し、
/// 非対応ファイルはそのまま返す。HEIC は [heicConverter] で JPEG 変換を試み、
/// 成功すればメタデータ除去 + `.jpg` リネーム、失敗すれば未変換 HEIC として扱う。
/// 未変換 HEIC が 1 件以上ある場合のみ確認ダイアログを 1 回表示し、承認なら
/// 元の順序で全件、拒否なら未変換 HEIC を除いたリストを返す。
/// メタデータ除去に失敗した画像がある場合も確認ダイアログを 1 回表示し、
/// 承認なら未サニタイズのまま元の順序で含め、拒否なら除外する。
Future<List<PreparedAttachment>> prepareAttachmentsForComposer(
  List<RawAttachment> files, {
  required BuildContext context,
  required HeicToJpegConverter heicConverter,
}) {
  return prepareAttachments(
    files,
    heicConverter: heicConverter,
    confirmUnconvertedHeic: (heicFileNames, {required hasOtherFiles}) async {
      if (!context.mounted) return false;
      final result = await showHeicAttachConfirmDialog(
        context,
        heicFileNames: heicFileNames,
        hasOtherFiles: hasOtherFiles,
      );
      return result == true;
    },
    confirmMetadataStripFailed: (fileNames, {required hasOtherFiles}) async {
      if (!context.mounted) return false;
      final result = await showMetadataStripFailedConfirmDialog(
        context,
        fileNames: fileNames,
        hasOtherFiles: hasOtherFiles,
      );
      return result == true;
    },
    onWarning: (message, [error, stackTrace]) =>
        log('chat').warning(message, error, stackTrace),
  );
}
