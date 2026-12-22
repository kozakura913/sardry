// 添付画像のディスクキャッシュと、同時ダウンロードの重複排除。

import 'dart:async';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:matrix/matrix.dart';
import 'package:meta/meta.dart';

import '../../core/lazy_cache_file_system.dart';
import '../../core/logging.dart';

/// 添付画像キャッシュのメタデータ DB / JSON 名。
const attachmentCacheKey = 'sardryAttachments';

/// 添付画像キャッシュを保存するサブディレクトリ名。
const attachmentCacheDirectoryName = 'attachments';
const _thumbnailMaxAge = Duration(days: 7);
const _fullImageMaxAge = Duration(days: 2);

BaseCacheManager _createCacheManager() => CacheManager(
  Config(
    attachmentCacheKey,
    stalePeriod: const Duration(days: 7),
    maxNrOfCacheObjects: 300,
    fileSystem: AttachmentFileSystem(attachmentCacheDirectoryName),
  ),
);

Future<void> _deleteCacheDirectoryDefault() async {
  final directory = Directory(
    await appCacheSubdirectory(attachmentCacheDirectoryName),
  );
  if (await directory.exists()) {
    await directory.delete(recursive: true);
  }
}

/// キャッシュディレクトリを遅延作成する FileSystem。
class AttachmentFileSystem extends LazyCacheFileSystem {
  AttachmentFileSystem(super.subdirectory, {super.baseDirectory});
}

/// 復号済みの添付画像をディスクにキャッシュし、同時リクエストを 1 回の
/// ダウンロードにまとめる。失敗はキャッシュせず、次の呼び出しで再試行できる。
class AttachmentCache {
  AttachmentCache({
    BaseCacheManager Function()? cacheManagerFactory,
    DateTime Function()? now,
    Future<void> Function()? deleteCacheDirectory,
  }) : _cacheManagerFactory = cacheManagerFactory ?? _createCacheManager,
       _now = now ?? DateTime.now,
       _deleteCacheDirectory =
           deleteCacheDirectory ?? _deleteCacheDirectoryDefault;

  static AttachmentCache instance = AttachmentCache();

  final BaseCacheManager Function() _cacheManagerFactory;
  final DateTime Function() _now;
  final Future<void> Function() _deleteCacheDirectory;

  BaseCacheManager? _cacheManager;
  BaseCacheManager get _manager => _cacheManager ??= _cacheManagerFactory();

  final _inFlight = <String, Future<File>>{};
  Future<void>? _serial;
  int _generation = 0;
  bool _cacheInvalidated = false;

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

  /// ネットワーク通信を行わず、有効なキャッシュ済みファイルがあれば返す。
  Future<File?> getCachedFile(Event event, {required bool thumbnail}) async {
    if (_cacheInvalidated) return null;
    final useThumbnail = thumbnail && event.hasThumbnail;
    final key = _attachmentKey(event, useThumbnail: useThumbnail);
    final generation = _generation;
    final cached = await _synchronized(
      () async => _cacheInvalidated ? null : _cachedFile(key),
    );
    if (generation != _generation) return null;
    return cached;
  }

  Future<File> load(
    Event event, {
    required bool thumbnail,
    bool forceRefresh = false,
  }) async {
    final useThumbnail = thumbnail && event.hasThumbnail;
    final key = _attachmentKey(event, useThumbnail: useThumbnail);
    final generation = _generation;

    if (forceRefresh) {
      await _synchronized(() async {
        try {
          await _manager.removeFile(key);
        } catch (e, s) {
          log('chat').warning('添付キャッシュを削除できません', e, s);
        }
      });
      if (generation != _generation) {
        throw StateError('Attachment cache was cleared during load');
      }
    } else if (!_cacheInvalidated) {
      final cached = await _synchronized(() => _cachedFile(key));
      if (generation != _generation) {
        throw StateError('Attachment cache was cleared during load');
      }
      if (cached != null) return cached;
    }

    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _download(
      event,
      key: key,
      useThumbnail: useThumbnail,
      generation: generation,
    );
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key)?.ignore();
      }
    }
  }

  Future<File?> _cachedFile(String key) async {
    final info = await _manager.getFileFromCache(key);
    if (info == null) return null;
    if (!info.validTill.isAfter(_now())) return null;
    final file = File(info.file.path);
    if (!await file.exists()) return null;
    return file;
  }

  Future<File> _download(
    Event event, {
    required String key,
    required bool useThumbnail,
    required int generation,
  }) async {
    final matrixFile = await event.downloadAndDecryptAttachment(
      getThumbnail: useThumbnail,
    );
    if (generation != _generation) {
      throw StateError('Attachment cache was cleared during download');
    }
    return _synchronized(() async {
      if (generation != _generation) {
        throw StateError('Attachment cache was cleared during download');
      }
      final cached = await _manager.putFile(
        key,
        matrixFile.bytes,
        key: key,
        maxAge: useThumbnail ? _thumbnailMaxAge : _fullImageMaxAge,
        fileExtension: _fileExtension(matrixFile),
      );
      if (generation != _generation) {
        throw StateError('Attachment cache was cleared during download');
      }
      return File(cached.path);
    });
  }

  /// キャッシュと実行中のダウンロードを破棄する（ログアウト時など）。
  Future<void> clear() async {
    _generation++;
    _inFlight.clear();
    await _synchronized(() async {
      final manager = _manager;
      Object? emptyError;
      StackTrace? emptyStack;
      try {
        await manager.emptyCache();
      } catch (e, s) {
        emptyError = e;
        emptyStack = s;
        log('chat').warning('添付キャッシュの管理情報を消去できません', e, s);
      }
      if (emptyError == null) {
        _cacheInvalidated = false;
        return;
      }

      // 失敗したキャッシュ管理インスタンスは再利用しない。
      _cacheManager = null;
      try {
        await manager.dispose();
      } catch (_) {
        // 破棄時の失敗は無視する。
      }
      try {
        // 管理情報が残っていても平文ファイルごと確実に消す。
        await _deleteCacheDirectory();
        _cacheInvalidated = false;
      } catch (e, s) {
        // 古い平文ファイルを load() で再利用しない。
        _cacheInvalidated = true;
        log('chat').warning('添付キャッシュのディレクトリを消去できません', e, s);
        Error.throwWithStackTrace(emptyError, emptyStack!);
      }
    });
  }
}

String _attachmentKey(Event event, {required bool useThumbnail}) =>
    '${event.roomId ?? ''}|${event.eventId}:${useThumbnail ? 'thumb' : 'full'}';

String _fileExtension(MatrixFile file) {
  final mime = file.mimeType.toLowerCase();
  final slash = mime.indexOf('/');
  final subtype = slash >= 0 ? mime.substring(slash + 1) : '';
  switch (subtype) {
    case 'jpeg':
    case 'jpg':
      return 'jpg';
    case 'png':
      return 'png';
    case 'gif':
      return 'gif';
    case 'webp':
      return 'webp';
    case 'bmp':
      return 'bmp';
    case 'heic':
      return 'heic';
    case 'avif':
      return 'avif';
    case 'svg+xml':
      return 'svg';
  }
  final dot = file.name.lastIndexOf('.');
  if (dot >= 0 && dot < file.name.length - 1) {
    final ext = file.name.substring(dot + 1).toLowerCase();
    if (RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext)) return ext;
  }
  return 'img';
}

/// ネットワーク通信を行わず、キャッシュ済みの添付画像があれば返す。
Future<File?> getCachedAttachmentFile(Event event, {required bool thumbnail}) =>
    AttachmentCache.instance.getCachedFile(event, thumbnail: thumbnail);

/// 添付画像を取得する。同じイベント・種別のキャッシュがあれば再利用する。
Future<File> loadAttachmentFile(
  Event event, {
  required bool thumbnail,
  bool forceRefresh = false,
}) => AttachmentCache.instance.load(
  event,
  thumbnail: thumbnail,
  forceRefresh: forceRefresh,
);

/// 添付画像キャッシュを消去する（ログアウト時やテスト用）。
Future<void> clearAttachmentCache() => AttachmentCache.instance.clear();

/// テスト用にシングルトンを元の状態へ戻す。
@visibleForTesting
void resetAttachmentCacheForTest() {
  AttachmentCache.instance = AttachmentCache();
}
