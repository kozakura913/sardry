// 添付キャッシュ・カスタム絵文字キャッシュ・画像キャッシュを使うテスト用のヘルパー。

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/image_disk_cache.dart';
import 'package:sardry/features/chat/attachment_cache.dart';
import 'package:sardry/features/chat/custom_emoji_cache.dart';

class _NoopCacheManager extends Fake implements CacheManager {
  @override
  Future<void> emptyCache() async {}

  @override
  Future<void> dispose() async {}
}

/// path_provider を使わずに空のカスタム絵文字キャッシュへ差し替える。
void useFakeCustomEmojiCache() {
  CustomEmojiCache.instance = CustomEmojiCache(
    cacheManagerFactory: _NoopCacheManager.new,
    deleteCacheDirectory: () async {},
  );
}

/// path_provider を使わずに空の画像キャッシュへ差し替える。
void useFakeImageDiskCache() {
  ImageDiskCache.instance = ImageDiskCache(
    cacheManagerFactory: _NoopCacheManager.new,
  );
}

/// path_provider を使わずに空の添付・カスタム絵文字・画像キャッシュへ差し替える。
void useFakeAttachmentCache() {
  AttachmentCache.instance = AttachmentCache(
    cacheManagerFactory: _NoopCacheManager.new,
    deleteCacheDirectory: () async {},
  );
  useFakeCustomEmojiCache();
  useFakeImageDiskCache();
}
