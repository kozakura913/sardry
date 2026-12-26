// スペース階層 API の結果をメモリと SharedPreferences にキャッシュする。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging.dart';
import 'space_tree.dart';

const _maxRawCacheLength = 8 * 1024 * 1024;
const _maxCachedSpaces = 200;
const _maxCachedRoomsPerSpace = 10000;
const _maxCachedIdLength = 255;

bool _validCacheId(Object? value) =>
    value is String &&
    value.isNotEmpty &&
    value.startsWith('!') &&
    value.length <= _maxCachedIdLength;

/// [SpaceHierarchyCacheStore] を shared_preferences に保存する。
///
/// 書き込みは [Future] を直列化して、順序が入れ替わらないようにする。
class SpaceHierarchyCacheStore {
  static const _key = 'space_hierarchy_cache.v1';

  Future<void> _tail = Future<void>.value();

  /// 保留中の書き込みが終わるまで待つ（テスト用）。
  @visibleForTesting
  Future<void> get idle => _tail;

  Future<Map<String, Map<String, SpaceRoomInfo>>> load() async {
    // 直前の保存・clear を確実に反映してから読む。
    await _tail;
    final String? raw;
    try {
      final prefs = await SharedPreferences.getInstance();
      raw = prefs.getString(_key);
    } catch (e, s) {
      log('spaces').warning('スペース階層キャッシュを読み込めません', e, s);
      return {};
    }
    if (raw == null) return {};
    if (raw.length > _maxRawCacheLength) {
      log('spaces').warning('スペース階層キャッシュが大きすぎるため無視します');
      return {};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        log('spaces').warning('スペース階層キャッシュが JSON オブジェクトではないため無視します');
        return {};
      }
      final result = <String, Map<String, SpaceRoomInfo>>{};
      for (final spaceEntry in decoded.entries) {
        if (result.length >= _maxCachedSpaces) {
          log('spaces')
              .warning('スペース階層キャッシュのスペース数が上限 $_maxCachedSpaces を超えたため打ち切ります');
          break;
        }
        final spaceId = spaceEntry.key;
        final roomsJson = spaceEntry.value;
        if (spaceId is! String ||
            !_validCacheId(spaceId) ||
            roomsJson is! Map) {
          continue;
        }
        final rooms = <String, SpaceRoomInfo>{};
        var truncated = false;
        for (final roomEntry in roomsJson.entries) {
          if (rooms.length >= _maxCachedRoomsPerSpace) {
            truncated = true;
            break;
          }
          final roomId = roomEntry.key;
          if (roomId is! String || !_validCacheId(roomId)) continue;
          final info = SpaceRoomInfo.fromCacheJson(roomEntry.value);
          if (info == null || info.id != roomId) continue;
          rooms[roomId] = info;
        }
        if (truncated) {
          log('spaces').warning(
            'スペース $spaceId の階層キャッシュのルーム数が上限 '
            '$_maxCachedRoomsPerSpace を超えたため打ち切ります',
          );
        }
        // 非空なのに有効なルームが 0 件なら、壊れたデータとして扱う。
        if (roomsJson.isNotEmpty && rooms.isEmpty) continue;
        result[spaceId] = rooms;
      }
      return result;
    } catch (e, s) {
      log('spaces').warning('スペース階層キャッシュの JSON が壊れているため無視します', e, s);
      return {};
    }
  }

  Future<void> saveAll(Map<String, Map<String, SpaceRoomInfo>> data) =>
      _enqueue(() async {
        try {
          final prefs = await SharedPreferences.getInstance();
          final json = <String, Object?>{
            for (final space in data.entries)
              space.key: {
                for (final room in space.value.entries)
                  room.key: room.value.toCacheJson(),
              },
          };
          final encoded = jsonEncode(json);
          if (encoded.length > _maxRawCacheLength) {
            log('spaces').warning('スペース階層キャッシュが大きすぎるため保存しません');
            return;
          }
          await prefs.setString(_key, encoded);
        } catch (e, s) {
          log('spaces').warning('スペース階層キャッシュを保存できません', e, s);
        }
      });

  Future<void> clear() => _enqueue(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (e, s) {
      log('spaces').warning('保存したスペース階層キャッシュを消せません', e, s);
    }
  });

  Future<void> _enqueue(Future<void> Function() write) {
    final next = _tail.then((_) => write());
    // 1 回の失敗で後続の書き込みが止まらないようにする。
    _tail = next.catchError((Object e, StackTrace s) {
      log('spaces').warning('スペース階層キャッシュの保存待ち行列でエラーが発生しました', e, s);
    });
    return next;
  }
}

final spaceHierarchyCacheStoreProvider = Provider<SpaceHierarchyCacheStore>(
  (ref) => SpaceHierarchyCacheStore(),
);

class SpaceHierarchyCacheNotifier
    extends Notifier<Map<String, Map<String, SpaceRoomInfo>>> {
  int _generation = 0;
  bool _loaded = false;
  final Set<String> _modifiedSpaces = {};

  /// ログアウト後に旧世代の取得結果を書き込まないための世代番号。
  int get generation => _generation;

  @override
  Map<String, Map<String, SpaceRoomInfo>> build() {
    final generation = ++_generation;
    _loaded = false;
    _modifiedSpaces.clear();
    unawaited(_load(generation));
    return const {};
  }

  Future<void> _load(int generation) async {
    Map<String, Map<String, SpaceRoomInfo>> loaded;
    try {
      loaded = await ref.read(spaceHierarchyCacheStoreProvider).load();
    } catch (e, s) {
      log('spaces').warning('スペース階層キャッシュを読み込めません', e, s);
      loaded = const {};
    }
    if (!ref.mounted || generation != _generation) return;
    final current = state;
    final merged = <String, Map<String, SpaceRoomInfo>>{
      for (final entry in loaded.entries)
        if (!_modifiedSpaces.contains(entry.key)) entry.key: entry.value,
      for (final entry in current.entries) entry.key: entry.value,
    };
    state = merged;
    _loaded = true;
    if (_modifiedSpaces.isNotEmpty) {
      unawaited(ref.read(spaceHierarchyCacheStoreProvider).saveAll(merged));
    }
  }

  void put(
    String spaceId,
    Map<String, SpaceRoomInfo> rooms, {
    int? generation,
  }) {
    if (!ref.mounted) return;
    if (generation != null && generation != _generation) return;
    _modifiedSpaces.add(spaceId);
    state = {...state, spaceId: Map<String, SpaceRoomInfo>.of(rooms)};
    if (!_loaded) return;
    unawaited(ref.read(spaceHierarchyCacheStoreProvider).saveAll(state));
  }

  void remove(String spaceId, {int? generation}) {
    if (!ref.mounted) return;
    if (generation != null && generation != _generation) return;
    _modifiedSpaces.add(spaceId);
    final next = Map<String, Map<String, SpaceRoomInfo>>.of(state)
      ..remove(spaceId);
    state = next;
    if (!_loaded) return;
    unawaited(ref.read(spaceHierarchyCacheStoreProvider).saveAll(state));
  }

  Future<void> resetForLogout() async {
    if (!ref.mounted) return;
    _generation++;
    _modifiedSpaces.clear();
    _loaded = true;
    state = const {};
    await ref.read(spaceHierarchyCacheStoreProvider).clear();
  }
}

final spaceHierarchyCacheProvider =
    NotifierProvider<
      SpaceHierarchyCacheNotifier,
      Map<String, Map<String, SpaceRoomInfo>>
    >(SpaceHierarchyCacheNotifier.new);
