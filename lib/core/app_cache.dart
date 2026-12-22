// アプリ固有キャッシュの使用量の計算とクリア。

import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../app/widgets/mxc_image.dart';
import '../features/chat/attachment_cache.dart';
import '../features/chat/custom_emoji_cache.dart';
import 'image_disk_cache.dart';
import 'lazy_cache_file_system.dart';

/// アプリのキャッシュ使用量の計算とクリアを行う。
final appCacheProvider = Provider<AppCache>((ref) => AppCache());

void _clearDefaultMemoryImageCache() {
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  clearMxcThumbCache();
}

class AppCache {
  AppCache({
    Future<Directory> Function()? cacheDirectory,
    Future<void> Function()? clearAttachmentCache,
    Future<void> Function()? clearImageCache,
    Future<void> Function()? clearCustomEmojiCache,
    void Function()? clearMemoryImageCache,
  }) : _cacheDirectory = cacheDirectory ?? getApplicationCacheDirectory,
       _clearAttachmentCache =
           clearAttachmentCache ?? (() => AttachmentCache.instance.clear()),
       _clearImageCache =
           clearImageCache ?? (() => ImageDiskCache.instance.clear()),
       _clearCustomEmojiCache =
           clearCustomEmojiCache ?? (() => CustomEmojiCache.instance.clear()),
       _clearMemoryImageCache =
           clearMemoryImageCache ?? _clearDefaultMemoryImageCache;

  final Future<Directory> Function() _cacheDirectory;
  final Future<void> Function() _clearAttachmentCache;
  final Future<void> Function() _clearImageCache;
  final Future<void> Function() _clearCustomEmojiCache;
  final void Function() _clearMemoryImageCache;

  /// `SardryCachedData/` 配下の全キャッシュのディスク使用量（バイト数）を
  /// 合算する。
  ///
  /// ディレクトリやファイルが無ければ 0。シンボリックリンクは追わない。
  Future<int> usageBytes() async {
    final baseDir = await _cacheDirectory();
    return _directoryBytes(appCacheRootDirectoryPath(baseDir));
  }

  Future<int> _directoryBytes(String path) async {
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type != FileSystemEntityType.directory) return 0;
      var total = 0;
      // 走査中にディレクトリが消えた場合などのストリームエラーは無視する。
      final entities = Directory(path)
          .list(recursive: true, followLinks: false)
          .handleError((Object _) {});
      await for (final entity in entities) {
        if (entity is! File) continue;
        try {
          total += await entity.length();
        } on FileSystemException {
          // 走査中に消えたファイルは数えない。
        }
      }
      return total;
    } on FileSystemException {
      return 0;
    }
  }

  /// キャッシュディレクトリごと削除する。
  ///
  /// 各 CacheManager の `emptyCache()` は管理情報に登録されたファイルしか
  /// 消さないため、クラッシュや管理情報の喪失で残った孤児ファイルも含めて
  /// 消す。ディレクトリ自体がシンボリックリンクの場合はリンクだけを消す。
  Future<void> _clearCacheDirectory(String path) async {
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      } else if (type == FileSystemEntityType.link) {
        await Link(path).delete();
      } else if (type == FileSystemEntityType.file) {
        await File(path).delete();
      }
    } on FileSystemException {
      // 走査中に別の処理で消えていた場合は成功扱いにする。
      if (await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.notFound) {
        return;
      }
      rethrow;
    }
  }

  /// 添付画像・画像キャッシュ・カスタム絵文字キャッシュ・メモリ上の画像
  /// キャッシュをすべて破棄する。
  ///
  /// 途中で失敗しても残りのクリアは続行し、最初の例外を最後に再送出する。
  Future<void> clear() async {
    Object? firstError;
    StackTrace? firstStack;

    Future<void> attempt(Future<void> Function() action) async {
      try {
        await action();
      } catch (e, s) {
        firstError ??= e;
        firstStack ??= s;
      }
    }

    try {
      await attempt(_clearAttachmentCache);
      await attempt(_clearImageCache);
      await attempt(_clearCustomEmojiCache);
      try {
        final baseDir = await _cacheDirectory();
        await attempt(
          () => _clearCacheDirectory(appCacheRootDirectoryPath(baseDir)),
        );
      } catch (e, s) {
        firstError ??= e;
        firstStack ??= s;
      }
    } finally {
      try {
        _clearMemoryImageCache();
      } catch (e, s) {
        firstError ??= e;
        firstStack ??= s;
      }
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
  }
}
