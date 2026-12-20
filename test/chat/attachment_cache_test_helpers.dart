// 添付キャッシュとカスタム絵文字キャッシュを使うテスト用のヘルパー。

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/chat/attachment_cache.dart';
import 'package:sardry/features/chat/custom_emoji_cache.dart';

class _NoopCacheManager extends Fake implements BaseCacheManager {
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

/// path_provider を使わずに空の添付キャッシュとカスタム絵文字キャッシュへ差し替える。
void useFakeAttachmentCache() {
  AttachmentCache.instance = AttachmentCache(
    cacheManagerFactory: _NoopCacheManager.new,
    deleteCacheDirectory: () async {},
  );
  useFakeCustomEmojiCache();
}
