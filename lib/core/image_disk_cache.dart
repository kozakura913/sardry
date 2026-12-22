// 画像キャッシュの専用ディスクキャッシュ。

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:meta/meta.dart';

import 'lazy_cache_file_system.dart';

/// 画像キャッシュのメタデータ DB / JSON 名。
const imageCacheKey = 'sardryImages';

/// 画像キャッシュを保存するサブディレクトリ名。
const imageCacheDirectoryName = 'images';

const _stalePeriod = Duration(days: 30);
const _maxNrOfCacheObjects = 200;

/// 画像キャッシュの設定を生成する。
@visibleForTesting
Config createImageCacheConfig({FileSystem? fileSystem}) => Config(
  imageCacheKey,
  stalePeriod: _stalePeriod,
  maxNrOfCacheObjects: _maxNrOfCacheObjects,
  fileSystem: fileSystem ?? LazyCacheFileSystem(imageCacheDirectoryName),
);

CacheManager _createCacheManager() => CacheManager(createImageCacheConfig());

/// 画像（MxcImage）用の専用ディスクキャッシュ。
class ImageDiskCache {
  ImageDiskCache({CacheManager Function()? cacheManagerFactory})
    : _cacheManagerFactory = cacheManagerFactory ?? _createCacheManager;

  static ImageDiskCache instance = ImageDiskCache();

  final CacheManager Function() _cacheManagerFactory;

  CacheManager? _cacheManager;
  CacheManager get manager => _cacheManager ??= _cacheManagerFactory();

  /// ディスクとメモリ上の画像キャッシュを破棄する。
  ///
  /// `emptyCache()` に失敗したマネージャは再利用せず破棄し、次回呼び出しで
  /// 作り直す。
  Future<void> clear() async {
    final manager = this.manager;
    Object? error;
    StackTrace? stack;
    try {
      await manager.emptyCache();
    } catch (e, s) {
      error = e;
      stack = s;
    } finally {
      manager.store.emptyMemoryCache();
    }
    if (error == null) return;

    if (identical(_cacheManager, manager)) _cacheManager = null;
    try {
      await manager.dispose();
    } catch (_) {
      // 破棄時の失敗は無視する。
    }
    Error.throwWithStackTrace(error, stack!);
  }
}

/// テスト用にシングルトンを元の状態へ戻す。
@visibleForTesting
void resetImageDiskCacheForTest() {
  ImageDiskCache.instance = ImageDiskCache();
}
