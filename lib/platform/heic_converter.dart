// Android / iOS の OS 機能で HEIC を JPEG に変換するためのプラットフォーム連携。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart';

import '../core/logging.dart';

export 'package:sardry_image_tools/sardry_image_tools.dart'
    show HeicToJpegConverter;

/// テストで差し替え可能な HEIC コンバータ。
final heicConverterProvider = Provider<HeicToJpegConverter>(
  (ref) => OsHeicToJpegConverter(
    onWarning: (message, [error, stackTrace]) =>
        log('chat').warning(message, error, stackTrace),
  ).call,
);
