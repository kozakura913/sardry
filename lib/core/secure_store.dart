// アクセストークンや SSSS キャッシュの保存先（OS のキーストア）。
//
// matrix SDK のデータベースに渡すと、トークン類を DB と OS のキーストアの両方に
// 保存し、読むときはキーストアを優先する（DB が壊れても復旧できる）。
// Linux は libsecret、Windows は資格情報マネージャー、Android は Keystore を使う。

import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'logging.dart';

class SecureStore {
  SecureStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _prefix = 'sardry.';

  /// Linux で Secret Service（GNOME Keyring / KWallet など）が使えるか。
  /// 使えない環境で libsecret を呼ぶとネイティブ側で異常終了するため、先に確認する。
  static bool _available = true;

  static Future<void> probe() async {
    if (!Platform.isLinux) return;
    _available = await _linuxSecretServiceAvailable();
    if (!_available) {
      log('secure_store').warning('Secret Service が見つかりません。トークンは DB にだけ保存します');
    }
  }

  static Future<bool> _linuxSecretServiceAvailable() async {
    if ((Platform.environment['DBUS_SESSION_BUS_ADDRESS'] ?? '').isEmpty) {
      return false;
    }
    DBusClient? bus;
    try {
      bus = DBusClient.session();
      const name = 'org.freedesktop.secrets';
      if (await bus.nameHasOwner(name)) return true;
      final activatable = await bus.listActivatableNames();
      return activatable.contains(name);
    } catch (_) {
      return false;
    } finally {
      await bus?.close();
    }
  }

  /// キーストアが使えない環境（libsecret のデーモンがない Linux など）では
  /// 例外を握りつぶして null を返す。SDK は DB 側の値を使う。
  Future<String?> read(String key) async {
    if (!_available) return null;
    try {
      return await _storage.read(key: '$_prefix$key');
    } catch (e) {
      _warn('read', e);
      return null;
    }
  }

  Future<void> write(String key, String value) async {
    if (!_available) return;
    try {
      await _storage.write(key: '$_prefix$key', value: value);
    } catch (e) {
      _warn('write', e);
    }
  }

  Future<void> delete(String key) async {
    if (!_available) return;
    try {
      await _storage.delete(key: '$_prefix$key');
    } catch (e) {
      _warn('delete', e);
    }
  }

  bool _warned = false;
  void _warn(String op, Object e) {
    if (_warned) return;
    _warned = true;
    log('secure_store').warning('OS のキーストアが使えません（$op）。トークンは DB にだけ保存します', e);
  }

  /// SDK の MatrixSdkDatabase.init(secureStorage:) に渡すレコード。
  ({
    Future<String?> Function(String key) read,
    Future<void> Function(String key, String value) write,
    Future<void> Function(String key) delete,
  })
  get forSdk => (read: read, write: write, delete: delete);

  @visibleForTesting
  FlutterSecureStorage get raw => _storage;
}
