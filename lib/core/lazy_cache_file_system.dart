// キャッシュディレクトリを遅延作成する FileSystem。

import 'dart:io';

import 'package:file/file.dart' as pfile;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// アプリ固有キャッシュのルートディレクトリ名。
///
/// 画像・添付画像・カスタム絵文字など、将来の動画キャッシュも含めて
/// このディレクトリ配下に種類別サブディレクトリを作る。
const appCacheRootDirectoryName = 'SardryCachedData';

/// `<baseDirectory>/SardryCachedData` のパスを返す。
String appCacheRootDirectoryPath(Directory baseDirectory) =>
    p.join(baseDirectory.path, appCacheRootDirectoryName);

/// `<baseDirectory>/SardryCachedData/<subdirectory>` のパスを返す。
///
/// [baseDirectory] を省略すると `getApplicationCacheDirectory()` を使う。
Future<String> appCacheSubdirectory(
  String subdirectory, {
  Future<Directory> Function()? baseDirectory,
}) async {
  final baseDir = await (baseDirectory ?? getApplicationCacheDirectory)();
  return p.join(appCacheRootDirectoryPath(baseDir), subdirectory);
}

/// キャッシュディレクトリを遅延作成する FileSystem。
///
/// `<baseDirectory>/SardryCachedData/<subdirectory>` を使う。テストなどで
/// path_provider が使えない環境でも、`Config` の生成時にディレクトリ作成を
/// 開始して未処理の例外にならないようにする。
class LazyCacheFileSystem implements FileSystem {
  LazyCacheFileSystem(
    this.subdirectory, {
    Future<Directory> Function()? baseDirectory,
  }) : _baseDirectory = baseDirectory ?? getApplicationCacheDirectory;

  final String subdirectory;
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
    final path = await appCacheSubdirectory(
      subdirectory,
      baseDirectory: _baseDirectory,
    );
    final directory = Directory(path);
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
