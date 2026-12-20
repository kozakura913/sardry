// キャッシュディレクトリを遅延作成する FileSystem。

import 'dart:io';

import 'package:file/file.dart' as pfile;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// キャッシュディレクトリを遅延作成する FileSystem。
///
/// テストなどで path_provider が使えない環境でも、`Config` の生成時に
/// ディレクトリ作成を開始して未処理の例外にならないようにする。
class LazyCacheFileSystem implements FileSystem {
  LazyCacheFileSystem(
    this.cacheKey, {
    Future<Directory> Function()? baseDirectory,
  }) : _baseDirectory = baseDirectory ?? getTemporaryDirectory;

  final String cacheKey;
  final Future<Directory> Function() _baseDirectory;
  Future<Directory>? _directory;

  Future<Directory> _ensureDirectory() async {
    final existing = _directory;
    if (existing != null) {
      try {
        return await existing;
      } catch (_) {
        if (identical(_directory, existing)) _directory = null;
        rethrow;
      }
    }
    final future = _createDirectory();
    _directory = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_directory, future)) _directory = null;
      rethrow;
    }
  }

  Future<Directory> _createDirectory() async {
    final baseDir = await _baseDirectory();
    final directory = Directory(p.join(baseDir.path, cacheKey));
    await directory.create(recursive: true);
    return directory;
  }

  @override
  Future<pfile.File> createFile(String name) async {
    var directory = await _ensureDirectory();
    if (!await directory.exists()) {
      _directory = null;
      directory = await _ensureDirectory();
    }
    return const LocalFileSystem().directory(directory.path).childFile(name);
  }
}
