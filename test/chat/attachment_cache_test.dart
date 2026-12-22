// 添付画像キャッシュ（Issue #17）のテスト。

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file/file.dart' as pfile;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/session_reset.dart';
import 'package:sardry/features/chat/attachment_cache.dart';
import 'package:sardry/features/chat/attachments.dart';
import 'package:sardry/features/chat/custom_emoji_cache.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attachment_cache_test_helpers.dart';

class _MockEvent extends Mock implements Event {}

final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class _PutRecord {
  _PutRecord(this.key, this.bytes, this.maxAge, this.fileExtension);
  final String key;
  final Uint8List bytes;
  final Duration maxAge;
  final String fileExtension;
}

class _FakeCacheManager extends Fake implements BaseCacheManager {
  _FakeCacheManager(this.directory);

  final Directory directory;
  final entries = <String, FileInfo>{};
  final puts = <_PutRecord>[];
  final removed = <String>[];
  var emptyCacheCalls = 0;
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
    puts.add(_PutRecord(cacheKey, fileBytes, maxAge, fileExtension));
    return cached;
  }

  @override
  Future<void> removeFile(String key) async {
    removed.add(key);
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

class _SlowPutCacheManager extends _FakeCacheManager {
  _SlowPutCacheManager(super.directory, this.gate);

  final Future<void> gate;
  bool putStarted = false;

  @override
  Future<pfile.File> putFile(
    String url,
    Uint8List fileBytes, {
    String? key,
    String? eTag,
    Duration maxAge = const Duration(days: 30),
    String fileExtension = 'file',
  }) async {
    putStarted = true;
    await gate;
    return super.putFile(
      url,
      fileBytes,
      key: key,
      eTag: eTag,
      maxAge: maxAge,
      fileExtension: fileExtension,
    );
  }
}

const _roomId = RoomId('!room:example.org');

_MockEvent _event(String id, {bool hasThumbnail = true}) {
  final event = _MockEvent();
  when(() => event.eventId).thenReturn(EventId(id));
  when(() => event.roomId).thenReturn(_roomId);
  when(() => event.hasThumbnail).thenReturn(hasThumbnail);
  return event;
}

String _key(String id, String variant) => '$_roomId|$id:$variant';

MatrixFile _image(String name) =>
    MatrixFile(bytes: _pngBytes, name: name, mimeType: 'image/png');

Future<void> _pumpUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 50 && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  late Directory tempDir;
  late _FakeCacheManager manager;
  late AttachmentCache cache;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('sardry_attachment_test_');
    manager = _FakeCacheManager(tempDir);
    cache = AttachmentCache(cacheManagerFactory: () => manager);
    useFakeCustomEmojiCache();
  });

  tearDown(() {
    resetAttachmentCacheForTest();
    resetCustomEmojiCacheForTest();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('失敗したダウンロードはキャッシュされず、次の呼び出しで再試行できる', () async {
    final event = _event(r'$fail');
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async {
      downloads++;
      if (downloads == 1) throw Exception('network error');
      return _image('image.png');
    });

    await expectLater(
      cache.load(event, thumbnail: true),
      throwsA(isA<Exception>()),
    );
    expect(manager.entries, isEmpty);
    expect(manager.puts, isEmpty);

    final file = await cache.load(event, thumbnail: true);
    expect(downloads, 2);
    expect(await file.readAsBytes(), _pngBytes);
    expect(manager.entries.keys, [_key(r'$fail', 'thumb')]);
  });

  test('2 回目はキャッシュされたファイルを使い、ダウンロードしない', () async {
    final event = _event(r'$cached');
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async {
      downloads++;
      return _image('image.png');
    });

    final first = await cache.load(event, thumbnail: true);
    final second = await cache.load(event, thumbnail: true);

    expect(downloads, 1);
    expect(manager.puts, hasLength(1));
    expect(manager.puts.single.key, _key(r'$cached', 'thumb'));
    expect(manager.puts.single.fileExtension, 'png');
    expect(manager.puts.single.maxAge, const Duration(days: 7));
    expect(second.path, first.path);
  });

  test('同じ添付の同時リクエストは 1 回のダウンロードにまとめる', () async {
    final event = _event(r'$concurrent');
    final completer = Completer<MatrixFile>();
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) {
      downloads++;
      return completer.future;
    });

    final first = cache.load(event, thumbnail: true);
    final second = cache.load(event, thumbnail: true);
    await Future<void>.delayed(Duration.zero);
    expect(downloads, 1);

    completer.complete(_image('image.png'));
    final results = await Future.wait([first, second]);
    expect(results[0].path, results[1].path);
    expect(manager.puts, hasLength(1));
  });

  test('サムネイルがない画像はフル解像度を 1 つのキーでキャッシュする', () async {
    final event = _event(r'$noThumb', hasThumbnail: false);
    var downloads = 0;
    bool? requestedThumbnail;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((inv) async {
      downloads++;
      requestedThumbnail = inv.namedArguments[#getThumbnail] as bool;
      return _image('full.png');
    });

    final preview = await cache.load(event, thumbnail: true);
    final full = await cache.load(event, thumbnail: false);

    expect(downloads, 1);
    expect(requestedThumbnail, isFalse);
    expect(manager.puts.single.key, _key(r'$noThumb', 'full'));
    expect(manager.puts.single.maxAge, const Duration(days: 2));
    expect(full.path, preview.path);
  });

  test('clear でキャッシュが消え、次回は再ダウンロードする', () async {
    final event = _event(r'$clear');
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async {
      downloads++;
      return _image('image.png');
    });

    await cache.load(event, thumbnail: true);
    expect(manager.entries, isNotEmpty);

    await cache.clear();
    expect(manager.emptyCacheCalls, 1);
    expect(manager.entries, isEmpty);

    await cache.load(event, thumbnail: true);
    expect(downloads, 2);
  });

  test('clear 後に完了した実行中のダウンロードはキャッシュへ書き戻さない', () async {
    final event = _event(r'$race');
    final completer = Completer<MatrixFile>();
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) {
      downloads++;
      if (downloads == 1) return completer.future;
      return Future.value(_image('image.png'));
    });

    final inFlight = cache.load(event, thumbnail: true);
    await Future<void>.delayed(Duration.zero);
    await cache.clear();
    completer.complete(_image('image.png'));

    await expectLater(inFlight, throwsA(isA<StateError>()));
    expect(manager.entries, isEmpty);
    expect(manager.puts, isEmpty);

    final file = await cache.load(event, thumbnail: true);
    expect(downloads, 2);
    expect(await file.readAsBytes(), _pngBytes);
  });

  test('キャッシュの有効期限が切れたら再ダウンロードする', () async {
    var now = DateTime.now();
    final expiringCache = AttachmentCache(
      cacheManagerFactory: () => manager,
      now: () => now,
    );
    final event = _event(r'$expire');
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async {
      downloads++;
      return _image('image.png');
    });

    await expiringCache.load(event, thumbnail: true);
    await expiringCache.load(event, thumbnail: true);
    expect(downloads, 1);

    now = now.add(const Duration(days: 8));
    await expiringCache.load(event, thumbnail: true);
    expect(downloads, 2);
  });

  test('putFile 中に clear が走ってもエントリは残らない', () async {
    final gate = Completer<void>();
    final slowManager = _SlowPutCacheManager(tempDir, gate.future);
    final slowCache = AttachmentCache(cacheManagerFactory: () => slowManager);
    final event = _event(r'$putRace');
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async => _image('image.png'));

    final loadFuture = slowCache.load(event, thumbnail: true);
    while (!slowManager.putStarted) {
      await Future<void>.delayed(Duration.zero);
    }
    final clearFuture = slowCache.clear();
    gate.complete();

    await expectLater(loadFuture, throwsA(isA<StateError>()));
    await clearFuture;
    expect(slowManager.entries, isEmpty);
    expect(slowManager.emptyCacheCalls, 1);
  });

  test('resetSessionProviders で添付キャッシュが消去される', () async {
    SharedPreferences.setMockInitialValues({});
    AttachmentCache.instance = cache;
    final event = _event(r'$logout');
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async => _image('image.png'));
    await cache.load(event, thumbnail: true);
    expect(manager.entries, isNotEmpty);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await resetSessionProviders(container);

    expect(manager.emptyCacheCalls, 1);
    expect(manager.entries, isEmpty);
  });

  test('AttachmentFileSystem はディレクトリ生成失敗後に再試行できる', () async {
    var calls = 0;
    final fs = AttachmentFileSystem(
      'retry-dir',
      baseDirectory: () async {
        calls++;
        if (calls == 1) {
          throw const FileSystemException('temporary failure');
        }
        return tempDir;
      },
    );

    await expectLater(
      fs.createFile('a.png'),
      throwsA(isA<FileSystemException>()),
    );
    final file = await fs.createFile('a.png');
    final normalized = file.path.replaceAll('\\', '/');
    expect(normalized, contains('SardryCachedData/retry-dir/a.png'));
    expect(calls, 2);
  });

  test('emptyCache 失敗時はディレクトリを削除し、古いキャッシュを再利用しない', () async {
    manager.emptyCacheError = Exception('db error');
    var deletes = 0;
    final fallbackCache = AttachmentCache(
      cacheManagerFactory: () => manager,
      deleteCacheDirectory: () async {
        deletes++;
        manager.entries.clear();
      },
    );
    final event = _event(r'$emptyFallback');
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async {
      downloads++;
      return _image('image.png');
    });

    await fallbackCache.load(event, thumbnail: true);
    expect(downloads, 1);

    await fallbackCache.clear();
    expect(deletes, 1);
    expect(manager.disposed, isTrue);
    expect(manager.entries, isEmpty);

    await fallbackCache.load(event, thumbnail: true);
    expect(downloads, 2);
  });

  test('emptyCache とディレクトリ削除の両方が失敗したら clear は例外を投げ、古いキャッシュを再利用しない', () async {
    manager.emptyCacheError = Exception('db error');
    final failingCache = AttachmentCache(
      cacheManagerFactory: () => manager,
      deleteCacheDirectory: () async {
        throw const FileSystemException('delete failed');
      },
    );
    final event = _event(r'$emptyFail');
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async {
      downloads++;
      return _image('image.png');
    });

    await failingCache.load(event, thumbnail: true);
    expect(downloads, 1);
    expect(manager.entries, isNotEmpty);

    await expectLater(failingCache.clear(), throwsA(isA<Exception>()));
    expect(manager.disposed, isTrue);
    expect(manager.entries, isNotEmpty);

    await failingCache.load(event, thumbnail: true);
    expect(downloads, 2);
  });

  test('forceRefresh はキャッシュを削除して再ダウンロードする', () async {
    final event = _event(r'$refresh');
    var downloads = 0;
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async {
      downloads++;
      return _image('image.png');
    });

    await cache.load(event, thumbnail: true);
    await cache.load(event, thumbnail: true);
    expect(downloads, 1);

    await cache.load(event, thumbnail: true, forceRefresh: true);
    expect(downloads, 2);
    expect(manager.removed, [_key(r'$refresh', 'thumb')]);
    expect(manager.puts, hasLength(2));
  });

  test('ログイン状態リスナー経由のリセットは同じログアウトで二重実行されない', () async {
    SharedPreferences.setMockInitialValues({});
    AttachmentCache.instance = cache;
    final event = _event(r'$dedupe');
    when(
      () => event.downloadAndDecryptAttachment(
        getThumbnail: any(named: 'getThumbnail'),
      ),
    ).thenAnswer((_) async => _image('image.png'));

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await resetSessionProviders(container);
    expect(manager.emptyCacheCalls, 1);

    await cache.load(event, thumbnail: true);
    expect(manager.entries, isNotEmpty);

    await resetSessionForLoginState(container);
    expect(manager.emptyCacheCalls, 1);
    expect(manager.entries, isNotEmpty);

    markSessionActive(container);
    await resetSessionForLoginState(container);
    expect(manager.emptyCacheCalls, 2);
    expect(manager.entries, isEmpty);
  });

  testWidgets('ライトボックスの読み込み失敗でエラーを表示し、再試行で表示できる', (tester) async {
    AttachmentCache.instance = cache;
    final event = _event(r'$lightbox');
    when(() => event.messageType).thenReturn(MessageTypes.Image);
    when(() => event.infoMap).thenReturn(const {});
    var fullDownloads = 0;
    when(() => event.downloadAndDecryptAttachment(getThumbnail: true))
        .thenAnswer((_) async => _image('thumb.png'));
    when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
        .thenAnswer((_) async {
          fullDownloads++;
          if (fullDownloads == 1) throw Exception('network error');
          return _image('full.png');
        });

    final l10n = lookupAppLocalizations(const Locale('ja'));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: AttachmentView(event: event)),
        ),
      ),
    );
    await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.byType(AttachmentView));
    await _pumpUntil(
      tester,
      () => find.text(l10n.chatAttachmentLoadFailed).evaluate().isNotEmpty,
    );

    expect(fullDownloads, 1);
    expect(find.text(l10n.chatAttachmentLoadFailed), findsOneWidget);
    expect(find.text(l10n.chatAttachmentRetry), findsOneWidget);

    await tester.tap(find.text(l10n.chatAttachmentRetry));
    await _pumpUntil(
      tester,
      () =>
          fullDownloads == 2 &&
          find.text(l10n.chatAttachmentLoadFailed).evaluate().isEmpty &&
          find.byIcon(Icons.close).evaluate().isNotEmpty,
    );

    expect(fullDownloads, 2);
    expect(find.text(l10n.chatAttachmentLoadFailed), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  testWidgets('プレビューの画像デコード失敗時はフォールバックカードを表示する', (tester) async {
    AttachmentCache.instance = cache;
    final event = _event(r'$previewDecode');
    when(() => event.messageType).thenReturn(MessageTypes.Image);
    when(() => event.infoMap).thenReturn(const {});
    when(() => event.content).thenReturn(const <String, Object?>{});
    when(() => event.body).thenReturn('');
    when(() => event.isAttachmentEncrypted).thenReturn(false);
    when(() => event.downloadAndDecryptAttachment(getThumbnail: true))
        .thenAnswer(
          (_) async => MatrixFile(
            bytes: Uint8List.fromList([1, 2, 3, 4]),
            name: 'broken.png',
            mimeType: 'image/png',
          ),
        );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: AttachmentView(event: event)),
        ),
      ),
    );
    for (var i = 0; i < 50; i++) {
      await tester.pump();
      if (find.byType(FileAttachmentCard).evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }

    expect(find.byType(FileAttachmentCard), findsOneWidget);
    expect(find.byType(RawImage), findsNothing);
  });

  testWidgets('ライトボックスの画像デコード失敗でエラーを表示し、再試行で再ダウンロードして表示できる', (tester) async {
    AttachmentCache.instance = cache;
    final event = _event(r'$decode');
    when(() => event.messageType).thenReturn(MessageTypes.Image);
    when(() => event.infoMap).thenReturn(const {});
    when(() => event.downloadAndDecryptAttachment(getThumbnail: true))
        .thenAnswer((_) async => _image('thumb.png'));
    var fullDownloads = 0;
    when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
        .thenAnswer((_) async {
          fullDownloads++;
          if (fullDownloads == 1) {
            return MatrixFile(
              bytes: Uint8List.fromList([1, 2, 3, 4]),
              name: 'broken.png',
              mimeType: 'image/png',
            );
          }
          return _image('full.png');
        });

    final l10n = lookupAppLocalizations(const Locale('ja'));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: AttachmentView(event: event)),
        ),
      ),
    );
    await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);

    await tester.tap(find.byType(AttachmentView));
    for (var i = 0; i < 50; i++) {
      await tester.pump();
      if (find.text(l10n.chatAttachmentLoadFailed).evaluate().isNotEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }

    expect(fullDownloads, 1);
    expect(find.text(l10n.chatAttachmentLoadFailed), findsOneWidget);

    await tester.tap(find.text(l10n.chatAttachmentRetry));
    await _pumpUntil(
      tester,
      () =>
          fullDownloads == 2 &&
          find.text(l10n.chatAttachmentLoadFailed).evaluate().isEmpty &&
          find.byIcon(Icons.close).evaluate().isNotEmpty,
    );

    expect(fullDownloads, 2);
    expect(manager.removed, contains(_key(r'$decode', 'full')));
    expect(find.text(l10n.chatAttachmentLoadFailed), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  test('getCachedFile はダウンロードせずに有効なキャッシュだけ返す', () async {
    var clock = DateTime.now();
    final timedCache = AttachmentCache(
      cacheManagerFactory: () => manager,
      now: () => clock,
    );
    final event = _event(r'$cachedOnly');
    when(() => event.downloadAndDecryptAttachment(getThumbnail: true))
        .thenAnswer((_) async => _image('thumb.png'));

    // 未キャッシュ時は null を返し、ダウンロードは走らない。
    expect(await timedCache.getCachedFile(event, thumbnail: true), isNull);
    verifyNever(() => event.downloadAndDecryptAttachment(getThumbnail: true));

    // 一度 load でキャッシュした後は通信なしで取得できる。
    final loaded = await timedCache.load(event, thumbnail: true);
    final cached = await timedCache.getCachedFile(event, thumbnail: true);
    expect(cached?.path, loaded.path);
    verify(() => event.downloadAndDecryptAttachment(getThumbnail: true))
        .called(1);

    // 期限切れ後は null を返す。
    clock = clock.add(const Duration(days: 8));
    expect(await timedCache.getCachedFile(event, thumbnail: true), isNull);
  });

  test('clear 失敗でキャッシュ無効化状態のとき getCachedFile は null を返す', () async {
    final failingCache = AttachmentCache(
      cacheManagerFactory: () => manager,
      deleteCacheDirectory: () async => throw Exception('delete failed'),
    );
    final event = _event(r'$invalidated');
    when(() => event.downloadAndDecryptAttachment(getThumbnail: true))
        .thenAnswer((_) async => _image('thumb.png'));

    await failingCache.load(event, thumbnail: true);
    manager.emptyCacheError = Exception('empty failed');
    await expectLater(failingCache.clear(), throwsA(isA<Exception>()));

    expect(await failingCache.getCachedFile(event, thumbnail: true), isNull);
  });
}
