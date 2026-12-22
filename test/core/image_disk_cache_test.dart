// 画像キャッシュの専用ディスクキャッシュのテスト。

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/core/image_disk_cache.dart';
import 'package:sardry/core/lazy_cache_file_system.dart';

class _FakeCacheInfoRepository implements CacheInfoRepository {
  final objects = <String, CacheObject>{};
  int _nextId = 1;
  Object? getAllObjectsError;

  @override
  Future<bool> exists() async => true;

  @override
  Future<bool> open() async => true;

  CacheObject _withId(CacheObject object) =>
      object.id != null ? object : object.copyWith(id: _nextId++);

  @override
  Future<dynamic> updateOrInsert(CacheObject cacheObject) async {
    final stored = _withId(cacheObject);
    objects[stored.key] = stored;
    return stored;
  }

  @override
  Future<CacheObject> insert(
    CacheObject cacheObject, {
    bool setTouchedToNow = true,
  }) async {
    final stored = _withId(cacheObject);
    objects[stored.key] = stored;
    return stored;
  }

  @override
  Future<CacheObject?> get(String key) async => objects[key];

  @override
  Future<int> delete(int id) async {
    final before = objects.length;
    objects.removeWhere((_, object) => object.id == id);
    return before - objects.length;
  }

  @override
  Future<int> deleteAll(Iterable<int> ids) async {
    var count = 0;
    for (final id in ids) {
      count += await delete(id);
    }
    return count;
  }

  @override
  Future<int> update(
    CacheObject cacheObject, {
    bool setTouchedToNow = true,
  }) async {
    objects[cacheObject.key] = cacheObject;
    return 1;
  }

  @override
  Future<List<CacheObject>> getAllObjects() async {
    final error = getAllObjectsError;
    if (error != null) throw error;
    return objects.values.toList();
  }

  @override
  Future<List<CacheObject>> getObjectsOverCapacity(int capacity) async => [];

  @override
  Future<List<CacheObject>> getOldObjects(Duration maxAge) async => [];

  @override
  Future<bool> close() async => true;

  @override
  Future<void> deleteDataFile() async {}
}

/// Config にテスト用 repo を差し込んだ CacheManager。
class _TestCacheManager extends CacheManager {
  _TestCacheManager(Config config, CacheInfoRepository repo)
    : super(
        Config(
          config.cacheKey,
          stalePeriod: config.stalePeriod,
          maxNrOfCacheObjects: config.maxNrOfCacheObjects,
          repo: repo,
          fileSystem: config.fileSystem,
        ),
      );
}

Config _testConfig(Directory tempDir) => createImageCacheConfig(
  fileSystem: LazyCacheFileSystem(
    imageCacheDirectoryName,
    baseDirectory: () async => tempDir,
  ),
);

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('sardry_image_cache_test_');
  });

  tearDown(() {
    resetImageDiskCacheForTest();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('Config キーは sardryImages で DefaultCacheManager と分離されている', () {
    final config = createImageCacheConfig();

    expect(imageCacheKey, 'sardryImages');
    expect(imageCacheKey, isNot(DefaultCacheManager.key));
    expect(config.cacheKey, imageCacheKey);
    expect(config.cacheKey, isNot('libCachedImageData'));
    expect(config.stalePeriod, const Duration(days: 30));
    expect(config.maxNrOfCacheObjects, 200);
    expect(config.fileSystem, isA<LazyCacheFileSystem>());
  });

  test('LazyCacheFileSystem は SardryCachedData/images 配下にファイルを作る', () async {
    final fs = LazyCacheFileSystem(
      imageCacheDirectoryName,
      baseDirectory: () async => tempDir,
    );

    final file = await fs.createFile('image.png');
    final normalized = file.path.replaceAll('\\', '/');
    expect(normalized, contains('SardryCachedData/images/image.png'));
    expect(await file.parent.exists(), isTrue);
  });

  test('manager は遅延生成され、同じインスタンスを返す', () {
    var calls = 0;
    final cache = ImageDiskCache(
      cacheManagerFactory: () {
        calls++;
        return _TestCacheManager(
          _testConfig(tempDir),
          _FakeCacheInfoRepository(),
        );
      },
    );

    expect(calls, 0);
    expect(identical(cache.manager, cache.manager), isTrue);
    expect(calls, 1);
  });

  test('clear は emptyCache でディスクを消し、メモリキャッシュもクリアする', () async {
    final repo = _FakeCacheInfoRepository();
    final actual = _TestCacheManager(_testConfig(tempDir), repo);
    final cache = ImageDiskCache(cacheManagerFactory: () => actual);
    final file = await actual.config.fileSystem.createFile('image.png');
    await file.writeAsBytes(Uint8List.fromList([1, 2, 3]));
    await actual.store.putFile(
      CacheObject(
        'https://example.org/image.png',
        key: 'image-key',
        relativePath: 'image.png',
        validTill: DateTime.now().add(const Duration(days: 1)),
      ),
    );
    expect(actual.store.memoryCacheContainsKey('image-key'), isTrue);
    expect(await file.exists(), isTrue);

    await cache.clear();

    expect(actual.store.memoryCacheContainsKey('image-key'), isFalse);
    expect(await file.exists(), isFalse);
    expect(repo.objects, isEmpty);
  });

  test('emptyCache が失敗してもメモリキャッシュをクリアし、マネージャを作り直す', () async {
    final repo = _FakeCacheInfoRepository();
    final actual = _TestCacheManager(_testConfig(tempDir), repo);
    var calls = 0;
    final cache = ImageDiskCache(
      cacheManagerFactory: () {
        calls++;
        return calls == 1
            ? actual
            : _TestCacheManager(
                _testConfig(tempDir),
                _FakeCacheInfoRepository(),
              );
      },
    );
    expect(identical(cache.manager, actual), isTrue);
    final file = await actual.config.fileSystem.createFile('image.png');
    await file.writeAsBytes(Uint8List.fromList([1, 2, 3]));
    await actual.store.putFile(
      CacheObject(
        'https://example.org/image.png',
        key: 'image-key',
        relativePath: 'image.png',
        validTill: DateTime.now().add(const Duration(days: 1)),
      ),
    );
    expect(actual.store.memoryCacheContainsKey('image-key'), isTrue);
    final error = StateError('empty failed');
    repo.getAllObjectsError = error;

    await expectLater(cache.clear(), throwsA(same(error)));
    expect(actual.store.memoryCacheContainsKey('image-key'), isFalse);

    final next = cache.manager;
    expect(identical(next, actual), isFalse);
    expect(calls, 2);
  });
}
