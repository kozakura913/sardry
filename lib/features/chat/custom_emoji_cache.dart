// カスタム絵文字画像のディスクキャッシュ。

import 'dart:async';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:meta/meta.dart';

import '../../core/lazy_cache_file_system.dart';
import '../../core/logging.dart';

/// カスタム絵文字キャッシュのメタデータ DB / JSON 名。
const customEmojiCacheKey = 'sardryCustomEmojis';

/// カスタム絵文字キャッシュを保存するサブディレクトリ名。
const customEmojiCacheDirectoryName = 'custom_emojis';
const _stalePeriod = Duration(days: 30);
const _maxNrOfCacheObjects = 500;

BaseCacheManager _createCacheManager() => CacheManager(
  Config(
    customEmojiCacheKey,
    stalePeriod: _stalePeriod,
    maxNrOfCacheObjects: _maxNrOfCacheObjects,
    fileSystem: LazyCacheFileSystem(customEmojiCacheDirectoryName),
  ),
);

Future<void> _deleteCacheDirectoryDefault() async {
  final directory = Directory(
    await appCacheSubdirectory(customEmojiCacheDirectoryName),
  );
  if (await directory.exists()) {
    await directory.delete(recursive: true);
  }
}

/// カスタム絵文字画像の専用キャッシュ。
class CustomEmojiCache {
  CustomEmojiCache({
    BaseCacheManager Function()? cacheManagerFactory,
    Future<void> Function()? deleteCacheDirectory,
  }) : _cacheManagerFactory = cacheManagerFactory ?? _createCacheManager,
       _deleteCacheDirectory =
           deleteCacheDirectory ?? _deleteCacheDirectoryDefault;

  static CustomEmojiCache instance = CustomEmojiCache();

  final BaseCacheManager Function() _cacheManagerFactory;
  final Future<void> Function() _deleteCacheDirectory;

  BaseCacheManager? _cacheManager;
  BaseCacheManager get _manager => _cacheManager ??= _cacheManagerFactory();
  BaseCacheManager get manager => _manager;

  Future<void>? _serial;

  /// キャッシュ管理インスタンスへの操作を直列化する。
  Future<T> _synchronized<T>(Future<T> Function() action) {
    final previous = _serial;
    final completer = Completer<T>();
    Future<void> run() async {
      if (previous != null) await previous;
      try {
        completer.complete(await action());
      } catch (e, s) {
        completer.completeError(e, s);
      }
    }

    _serial = run();
    return completer.future;
  }

  /// キャッシュを空にしてマネージャを破棄する（ログアウト時など）。
  Future<void> clear() async {
    await _synchronized(() async {
      // 前回起動のディスクキャッシュも消すため、未生成でもマネージャを作る。
      final manager = _manager;
      Object? emptyError;
      StackTrace? emptyStack;
      try {
        await manager.emptyCache();
      } catch (e, s) {
        emptyError = e;
        emptyStack = s;
        log('chat').warning('カスタム絵文字キャッシュの管理情報を消去できません', e, s);
      }
      try {
        await manager.dispose();
      } catch (e, s) {
        log('chat').warning('カスタム絵文字キャッシュを破棄できません', e, s);
      }
      if (identical(_cacheManager, manager)) _cacheManager = null;
      if (emptyError == null) return;
      try {
        // 管理情報が残っていても画像ファイルごと確実に消す。
        await _deleteCacheDirectory();
      } catch (e, s) {
        log('chat').warning('カスタム絵文字キャッシュのディレクトリを消去できません', e, s);
        Error.throwWithStackTrace(emptyError, emptyStack!);
      }
    });
  }
}

/// カスタム絵文字キャッシュを消去する（ログアウト時やテスト用）。
Future<void> clearCustomEmojiCache() => CustomEmojiCache.instance.clear();

/// テスト用にシングルトンを元の状態へ戻す。
@visibleForTesting
void resetCustomEmojiCacheForTest() {
  CustomEmojiCache.instance = CustomEmojiCache();
}
