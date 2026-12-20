// カスタム絵文字画像キャッシュのテスト。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file/file.dart' as pfile;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/app/session_reset.dart';
import 'package:sardry/features/chat/attachment_cache.dart';
import 'package:sardry/features/chat/custom_emoji_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attachment_cache_test_helpers.dart';

class _FakeCacheManager extends Fake implements BaseCacheManager {
  _FakeCacheManager(this.directory);

  final Directory directory;
  final entries = <String, FileInfo>{};
  int emptyCacheCalls = 0;
  Object? emptyCacheError;
  bool disposed = false;

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) async => entries[key];

  @override
  Future<pfile.File> putFile(
    String url,
    Uint8List fileBytes, {
    String? key,
    String? eTag,
    Duration maxAge = const Duration(days: 30),
    String fileExtension = 'file',
  }) async {
    final cacheKey = key ?? url;
    final safeName = cacheKey.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File('${directory.path}/$safeName.$fileExtension');
    file.writeAsBytesSync(fileBytes, flush: true);
    final cached = const LocalFileSystem().file(file.path);
    entries[cacheKey] = FileInfo(
      cached,
      FileSource.Cache,
      DateTime.now().add(maxAge),
      url,
    );
    return cached;
  }

  @override
  Future<void> removeFile(String key) async {
    entries.remove(key);
  }

  @override
  Future<void> emptyCache() async {
    emptyCacheCalls++;
    final error = emptyCacheError;
    if (error != null) throw error;
    entries.clear();
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _SlowEmptyCacheManager extends _FakeCacheManager {
  _SlowEmptyCacheManager(super.directory, this.gate);

  final Future<void> gate;
  bool emptyStarted = false;

  @override
  Future<void> emptyCache() async {
    emptyStarted = true;
    await gate;
    await super.emptyCache();
  }
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('sardry_emoji_cache_test_');
  });

  tearDown(() {
    resetAttachmentCacheForTest();
    resetCustomEmojiCacheForTest();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('manager は遅延生成され、同じインスタンスを返す', () {
    var calls = 0;
    final manager = _FakeCacheManager(tempDir);
    final cache = CustomEmojiCache(
      cacheManagerFactory: () {
        calls++;
        return manager;
      },
      deleteCacheDirectory: () async {},
    );

    expect(calls, 0);
    expect(identical(cache.manager, cache.manager), isTrue);
    expect(calls, 1);
  });

  test('保存した画像を再利用でき、clear で消去してマネージャを破棄する', () async {
    final managers = <_FakeCacheManager>[];
    final cache = CustomEmojiCache(
      cacheManagerFactory: () {
        final manager = _FakeCacheManager(tempDir);
        managers.add(manager);
        return manager;
      },
      deleteCacheDirectory: () async {},
    );
    final bytes = Uint8List.fromList([1, 2, 3, 4]);

    final first = cache.manager as _FakeCacheManager;
    await first.putFile(
      'mxc://example.org/emoji',
      bytes,
      key: 'emoji',
      fileExtension: 'png',
    );
    final cached = await cache.manager.getFileFromCache('emoji');
    expect(cached, isNotNull);
    expect(cached!.file.readAsBytesSync(), bytes);
    expect(managers, hasLength(1));

    await cache.clear();
    expect(first.emptyCacheCalls, 1);
    expect(first.disposed, isTrue);
    expect(first.entries, isEmpty);

    final second = cache.manager;
    expect(identical(first, second), isFalse);
    expect(managers, hasLength(2));
  });

  test('manager 未生成の clear でもマネージャを作ってキャッシュを空にする', () async {
    final existing = _FakeCacheManager(tempDir);
    await existing.putFile(
      'mxc://example.org/emoji',
      Uint8List.fromList([1, 2, 3]),
      key: 'emoji',
    );
    expect(existing.entries, isNotEmpty);
    var calls = 0;
    final cache = CustomEmojiCache(
      cacheManagerFactory: () {
        calls++;
        return existing;
      },
      deleteCacheDirectory: () async {},
    );

    expect(calls, 0);
    await cache.clear();
    expect(calls, 1);
    expect(existing.emptyCacheCalls, 1);
    expect(existing.disposed, isTrue);
    expect(existing.entries, isEmpty);
  });

  test('clear 中は元の manager を返し、完了後に新しいマネージャを生成する', () async {
    final gate = Completer<void>();
    final first = _SlowEmptyCacheManager(tempDir, gate.future);
    final second = _FakeCacheManager(tempDir);
    final managers = <_FakeCacheManager>[first, second];
    var calls = 0;
    final cache = CustomEmojiCache(
      cacheManagerFactory: () => managers[calls++],
      deleteCacheDirectory: () async {},
    );
    expect(cache.manager, same(first));

    final clearing = cache.clear();
    for (var i = 0; i < 20 && !first.emptyStarted; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(first.emptyStarted, isTrue);
    expect(calls, 1);
    expect(cache.manager, same(first));
    expect(calls, 1);

    gate.complete();
    await clearing;
    expect(first.disposed, isTrue);
    expect(cache.manager, same(second));
    expect(calls, 2);
  });

  test('clear の並行呼び出しは直列化される', () async {
    final gate = Completer<void>();
    final slow = _SlowEmptyCacheManager(tempDir, gate.future);
    final second = _FakeCacheManager(tempDir);
    final managers = <_FakeCacheManager>[slow, second];
    var calls = 0;
    final cache = CustomEmojiCache(
      cacheManagerFactory: () => managers[calls++],
      deleteCacheDirectory: () async {},
    );
    expect(cache.manager, same(slow));

    final first = cache.clear();
    final secondClear = cache.clear();
    for (var i = 0; i < 20 && !slow.emptyStarted; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(slow.emptyStarted, isTrue);
    expect(calls, 1);
    expect(second.emptyCacheCalls, 0);

    gate.complete();
    await Future.wait([first, secondClear]);
    expect(slow.emptyCacheCalls, 1);
    expect(second.emptyCacheCalls, 1);
    expect(slow.disposed, isTrue);
    expect(second.disposed, isTrue);
  });

  test('emptyCache 失敗時は破棄とディレクトリ削除を行い、例外を投げない', () async {
    final managers = <_FakeCacheManager>[];
    var deletes = 0;
    final cache = CustomEmojiCache(
      cacheManagerFactory: () {
        final manager = _FakeCacheManager(tempDir);
        managers.add(manager);
        return manager;
      },
      deleteCacheDirectory: () async {
        deletes++;
        managers.last.entries.clear();
      },
    );
    final manager = cache.manager as _FakeCacheManager;
    manager.emptyCacheError = Exception('db error');
    await manager.putFile(
      'mxc://example.org/emoji',
      Uint8List.fromList([1, 2, 3]),
      key: 'emoji',
    );

    await cache.clear();
    expect(manager.emptyCacheCalls, 1);
    expect(manager.disposed, isTrue);
    expect(deletes, 1);
    expect(manager.entries, isEmpty);
    expect(identical(cache.manager, manager), isFalse);
    expect(managers, hasLength(2));
  });

  test('emptyCache とディレクトリ削除の両方が失敗したら元の emptyCache 例外を投げる', () async {
    final manager = _FakeCacheManager(tempDir);
    manager.emptyCacheError = Exception('db error');
    final cache = CustomEmojiCache(
      cacheManagerFactory: () => manager,
      deleteCacheDirectory: () async {
        throw const FileSystemException('delete failed');
      },
    );
    expect(cache.manager, same(manager));

    await expectLater(
      cache.clear(),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('db error'),
        ),
      ),
    );
    expect(manager.emptyCacheCalls, 1);
    expect(manager.disposed, isTrue);
  });

  test('resetSessionProviders でカスタム絵文字キャッシュが消去される', () async {
    SharedPreferences.setMockInitialValues({});
    useFakeAttachmentCache();
    final manager = _FakeCacheManager(tempDir);
    final cache = CustomEmojiCache(
      cacheManagerFactory: () => manager,
      deleteCacheDirectory: () async {},
    );
    CustomEmojiCache.instance = cache;
    expect(cache.manager, same(manager));
    await manager.putFile(
      'mxc://example.org/emoji',
      Uint8List.fromList([1, 2, 3]),
      key: 'emoji',
    );
    expect(manager.entries, isNotEmpty);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await resetSessionProviders(container);

    expect(manager.emptyCacheCalls, 1);
    expect(manager.disposed, isTrue);
    expect(manager.entries, isEmpty);
  });

  test('resetSessionProviders は添付キャッシュの消去が失敗してもカスタム絵文字キャッシュを消去する', () async {
    SharedPreferences.setMockInitialValues({});
    final attachmentManager = _FakeCacheManager(tempDir);
    attachmentManager.emptyCacheError = Exception('attachment db error');
    AttachmentCache.instance = AttachmentCache(
      cacheManagerFactory: () => attachmentManager,
      deleteCacheDirectory: () async {
        throw const FileSystemException('attachment delete failed');
      },
    );
    final emojiManager = _FakeCacheManager(tempDir);
    final emojiCache = CustomEmojiCache(
      cacheManagerFactory: () => emojiManager,
      deleteCacheDirectory: () async {},
    );
    CustomEmojiCache.instance = emojiCache;
    expect(emojiCache.manager, same(emojiManager));
    await emojiManager.putFile(
      'mxc://example.org/emoji',
      Uint8List.fromList([1, 2, 3]),
      key: 'emoji',
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await expectLater(
      resetSessionProviders(container),
      throwsA(isA<Exception>()),
    );

    expect(emojiManager.emptyCacheCalls, 1);
    expect(emojiManager.disposed, isTrue);
    expect(emojiManager.entries, isEmpty);
  });
}
