// アプリのキャッシュ使用量計算とクリアのテスト。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/core/app_cache.dart';
import 'package:sardry/core/image_disk_cache.dart';
import 'package:sardry/core/lazy_cache_file_system.dart';
import 'package:sardry/features/chat/attachment_cache.dart';
import 'package:sardry/features/chat/custom_emoji_cache.dart';

void main() {
  late Directory tempDir;
  late Directory cacheRoot;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('sardry_app_cache_test_');
    cacheRoot = Directory(appCacheRootDirectoryPath(tempDir));
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  AppCache createCache({
    Future<void> Function()? clearAttachmentCache,
    Future<void> Function()? clearImageCache,
    Future<void> Function()? clearCustomEmojiCache,
    void Function()? clearMemoryImageCache,
  }) => AppCache(
    cacheDirectory: () async => tempDir,
    clearAttachmentCache: clearAttachmentCache ?? () async {},
    clearImageCache: clearImageCache ?? () async {},
    clearCustomEmojiCache: clearCustomEmojiCache ?? () async {},
    clearMemoryImageCache: clearMemoryImageCache ?? () {},
  );

  Directory subdir(String name) =>
      Directory('${cacheRoot.path}/$name')..createSync(recursive: true);

  test('SardryCachedData 配下の添付・画像・カスタム絵文字キャッシュを再帰的に合算する', () async {
    final cache = createCache();
    expect(await cache.usageBytes(), 0);

    final attachments = subdir(attachmentCacheDirectoryName);
    final nested = Directory('${attachments.path}/nested')
      ..createSync(recursive: true);
    File('${attachments.path}/a.bin').writeAsBytesSync(List.filled(10, 1));
    File('${nested.path}/b.bin').writeAsBytesSync(List.filled(20, 2));

    final images = subdir(imageCacheDirectoryName);
    File('${images.path}/c.bin').writeAsBytesSync(List.filled(30, 3));

    final customEmojis = subdir(customEmojiCacheDirectoryName);
    File('${customEmojis.path}/emoji.bin').writeAsBytesSync(List.filled(40, 5));

    // 将来追加されるサブディレクトリやルート直下のファイルも対象にする。
    final videos = subdir('videos');
    File('${videos.path}/video.bin').writeAsBytesSync(List.filled(5, 6));
    File('${cacheRoot.path}/root.bin').writeAsBytesSync(List.filled(7, 7));

    // キャッシュルート外のファイルは数えない。
    File('${tempDir.path}/other.bin').writeAsBytesSync(List.filled(100, 4));

    expect(await cache.usageBytes(), 10 + 20 + 30 + 40 + 5 + 7);
  });

  test('シンボリックリンクは追わない', () async {
    final cache = createCache();
    final outsideDir = Directory('${tempDir.path}/outside')..createSync();
    File('${outsideDir.path}/big.bin').writeAsBytesSync(List.filled(1000, 1));
    final attachments = subdir(attachmentCacheDirectoryName);
    Link('${attachments.path}/link_dir').createSync(outsideDir.path);
    Link('${attachments.path}/link_file')
        .createSync('${outsideDir.path}/big.bin');

    expect(await cache.usageBytes(), 0);

    // キャッシュルート自体がシンボリックリンクでも追わない。
    cacheRoot.deleteSync(recursive: true);
    Link(cacheRoot.path).createSync(outsideDir.path);
    expect(await cache.usageBytes(), 0);
  });

  test('キャッシュルートがディレクトリでない場合は 0 として扱い、clear でファイルごと消す', () async {
    final cache = createCache();
    File(cacheRoot.path).writeAsBytesSync(List.filled(100, 1));

    expect(await cache.usageBytes(), 0);
    await cache.clear();
    expect(cacheRoot.existsSync(), isFalse);
  });

  test('clear は添付・画像・カスタム絵文字・メモリ画像キャッシュを順にクリアする', () async {
    final calls = <String>[];
    final cache = createCache(
      clearAttachmentCache: () async => calls.add('attachment'),
      clearImageCache: () async => calls.add('image'),
      clearCustomEmojiCache: () async => calls.add('customEmoji'),
      clearMemoryImageCache: () => calls.add('memory'),
    );

    await cache.clear();

    expect(calls, ['attachment', 'image', 'customEmoji', 'memory']);
  });

  test('clear は管理外の孤児ファイルも含めて SardryCachedData ルートごと削除する', () async {
    final cache = createCache();
    for (final name in [
      attachmentCacheDirectoryName,
      imageCacheDirectoryName,
      customEmojiCacheDirectoryName,
    ]) {
      final dir = subdir(name);
      File('${dir.path}/orphan.bin').writeAsBytesSync(List.filled(10, 1));
    }
    final orphanRoot = File('${cacheRoot.path}/orphan.bin')
      ..writeAsBytesSync(List.filled(10, 1));
    final other = File('${tempDir.path}/other.bin')
      ..writeAsBytesSync(List.filled(10, 1));

    expect(await cache.usageBytes(), 40);
    await cache.clear();

    expect(cacheRoot.existsSync(), isFalse);
    expect(orphanRoot.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
    expect(await cache.usageBytes(), 0);
  });

  test('clear はキャッシュルートがシンボリックリンクでもリンクだけを消す', () async {
    final cache = createCache();
    final outsideDir = Directory('${tempDir.path}/outside')..createSync();
    final outsideFile = File('${outsideDir.path}/keep.bin')
      ..writeAsBytesSync(List.filled(10, 1));
    Link(cacheRoot.path).createSync(outsideDir.path);

    await cache.clear();

    expect(
      FileSystemEntity.typeSync(cacheRoot.path, followLinks: false),
      FileSystemEntityType.notFound,
    );
    expect(outsideFile.existsSync(), isTrue);
  });

  test('clear はサブディレクトリがシンボリックリンクでもリンク先を消さない', () async {
    final cache = createCache();
    final outsideDir = Directory('${tempDir.path}/outside')..createSync();
    final outsideFile = File('${outsideDir.path}/keep.bin')
      ..writeAsBytesSync(List.filled(10, 1));
    cacheRoot.createSync(recursive: true);
    Link('${cacheRoot.path}/$imageCacheDirectoryName')
        .createSync(outsideDir.path);

    await cache.clear();

    expect(cacheRoot.existsSync(), isFalse);
    expect(outsideFile.existsSync(), isTrue);
  });

  test('キャッシュ管理のクリアが失敗しても孤児ファイルは削除し、最初の例外を伝播する', () async {
    final error = StateError('empty failed');
    final cache = createCache(clearImageCache: () async => throw error);
    final dir = subdir(imageCacheDirectoryName);
    File('${dir.path}/orphan.bin').writeAsBytesSync(List.filled(10, 1));

    await expectLater(cache.clear(), throwsA(same(error)));
    expect(cacheRoot.existsSync(), isFalse);
  });

  test('クリアの途中失敗でも残りを続行し、最初の例外を伝播する', () async {
    final firstError = StateError('attachment failed');
    final secondError = StateError('custom emoji failed');
    final calls = <String>[];
    final cache = createCache(
      clearAttachmentCache: () async {
        calls.add('attachment');
        throw firstError;
      },
      clearImageCache: () async => calls.add('image'),
      clearCustomEmojiCache: () async {
        calls.add('customEmoji');
        throw secondError;
      },
      clearMemoryImageCache: () => calls.add('memory'),
    );

    await expectLater(cache.clear(), throwsA(same(firstError)));
    expect(calls, ['attachment', 'image', 'customEmoji', 'memory']);
  });

  test('ディスククリアが失敗してもメモリ画像キャッシュはクリアされる', () async {
    final error = StateError('image failed');
    var memoryCleared = false;
    final cache = createCache(
      clearImageCache: () async => throw error,
      clearMemoryImageCache: () => memoryCleared = true,
    );

    await expectLater(cache.clear(), throwsA(same(error)));
    expect(memoryCleared, isTrue);
  });

  test('キャッシュディレクトリの取得に失敗すると usageBytes は例外を伝播する', () async {
    final error = StateError('no cache dir');
    final cache = AppCache(
      cacheDirectory: () async => throw error,
      clearAttachmentCache: () async {},
      clearImageCache: () async {},
      clearCustomEmojiCache: () async {},
      clearMemoryImageCache: () {},
    );

    await expectLater(cache.usageBytes(), throwsA(same(error)));
  });

  test('キャッシュディレクトリの取得に失敗しても clear は各クリアとメモリクリアを続行し、例外を伝播する', () async {
    final error = StateError('no cache dir');
    final calls = <String>[];
    final cache = AppCache(
      cacheDirectory: () async => throw error,
      clearAttachmentCache: () async => calls.add('attachment'),
      clearImageCache: () async => calls.add('image'),
      clearCustomEmojiCache: () async => calls.add('customEmoji'),
      clearMemoryImageCache: () => calls.add('memory'),
    );

    await expectLater(cache.clear(), throwsA(same(error)));
    expect(calls, ['attachment', 'image', 'customEmoji', 'memory']);
  });
}
