// ルームごとのカスタム絵文字カタログを組み立てる。
//
// - stable: m.room.image_pack（複数 state_key）、m.image_pack.rooms（account data）
// - legacy: im.ponies.room_emotes、im.ponies.emote_rooms、im.ponies.user_emotes
// - canonical space の画像パック（深さ上限 5、循環防止）
//
// パックの優先順位は、重複する shortcode を先勝ちにするため収集順で決まる。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';

import '../../core/app_config.dart';
import '../../core/client_manager.dart';
import 'emoji_packs.dart';

/// ルーム ID ごとのカスタム絵文字カタログ。
///
/// 画像パックに関係する state / account data が変わったときだけ作り直す。
final emojiCatalogProvider = Provider.autoDispose.family<EmojiCatalog, String>((
  ref,
  roomId,
) {
  final client = ref.watch(clientProvider);
  ref.watch(emojiPackRevisionProvider);
  final room = client.getRoomById(RoomId(roomId));
  if (room == null || room.membership != Membership.join) {
    return EmojiCatalog.empty;
  }
  return _collectCatalog(client, room, ref.watch(_spaceParentIndexProvider));
});

/// 画像パックに関係する変更があったときだけ増える revision。
///
/// `syncTickProvider` は presence や他ルームのメッセージでも毎回増えるため、
/// パックの再解析・Markdown の再パースを避ける。
final emojiPackRevisionProvider = StreamProvider.autoDispose<int>((ref) {
  final client = ref.watch(clientProvider);
  var revision = 0;
  var disposed = false;
  final controller = StreamController<int>();
  void emit() {
    if (!disposed && !controller.isClosed) {
      controller.add(++revision);
    }
  }

  controller.add(revision);
  final sub = client.onSync.stream.listen((update) {
    if (touchesEmojiPacks(update, userId: client.userID)) {
      emit();
    }
  }, onError: (Object _) {});
  ref.onDispose(() {
    disposed = true;
    unawaited(sub.cancel());
    unawaited(controller.close());
  });
  return controller.stream;
});

const _packStateTypes = {
  AppConfig.imagePackEventType,
  AppConfig.legacyRoomEmotesEventType,
};

const _packAccountDataTypes = {
  AppConfig.imagePackAccountDataType,
  AppConfig.imagePackRoomsAccountDataType,
  AppConfig.legacyEmoteRoomsAccountDataType,
  AppConfig.legacyUserEmotesAccountDataType,
};

/// 画像パックのカタログを作り直す必要がある sync か。
///
/// incremental sync では、timeline の範囲内で起きた state 変更が
/// `timeline.events` 側で届くため、`state` だけでなく `timeline` も見る。
/// テストから直接呼べるように public にしている。
bool touchesEmojiPacks(SyncUpdate update, {String? userId}) {
  if (update.accountData?.any((e) => _packAccountDataTypes.contains(e.type)) ??
      false) {
    return true;
  }

  bool eventTouches(MatrixEvent event) {
    if (_packStateTypes.contains(event.type) ||
        event.type == EventTypes.SpaceChild ||
        event.type == EventTypes.SpaceParent) {
      return true;
    }
    if (event.type == EventTypes.RoomMember &&
        userId != null &&
        event.stateKey == userId) {
      final membership = event.content['membership'];
      return membership == 'join' ||
          membership == 'leave' ||
          membership == 'ban';
    }
    return false;
  }

  bool stateTouches(List<MatrixEvent>? state) =>
      state?.any(eventTouches) ?? false;
  bool timelineTouches(TimelineUpdate? timeline) =>
      timeline?.events?.any(eventTouches) ?? false;

  final rooms = update.rooms;
  if (rooms == null) return false;
  for (final room in rooms.join?.values ?? const <JoinedRoomUpdate>[]) {
    if (stateTouches(room.state) || timelineTouches(room.timeline)) {
      return true;
    }
  }
  // 退出したルーム（参照パックやスペースから抜けた）もカタログに影響する。
  if (rooms.leave?.isNotEmpty ?? false) return true;
  return false;
}

/// 子ルーム ID -> 親スペース ID の索引。パック関連の変更時にだけ構築する。
final _spaceParentIndexProvider =
    Provider.autoDispose<Map<String, List<String>>>((ref) {
      final client = ref.watch(clientProvider);
      ref.watch(emojiPackRevisionProvider);
      return _buildSpaceParentIndex(client);
    });

EmojiCatalog _collectCatalog(
  Client client,
  Room room,
  Map<String, List<String>> spaceParentIndex,
) {
  final packs = <EmojiPack>[];
  final seen = <String>{};
  final usedSlugs = <String>{};

  void addPack(
    String id,
    Object? json, {
    String? slugHint,
    String? fallbackDisplayName,
    Uri? fallbackAvatar,
  }) {
    if (json is! Map) return;
    if (!seen.add(id)) return;
    final parsed = parseEmojiPack(
      json,
      id: id,
      slug: '',
      fallbackDisplayName: fallbackDisplayName,
      fallbackAvatar: fallbackAvatar,
    );
    if (parsed == null || parsed.images.isEmpty) return;

    final base = slugifyPackName(
      slugHint == null || slugHint.isEmpty ? parsed.displayName : slugHint,
    );
    var slug = base.isEmpty ? 'pack' : base;
    var suffix = 1;
    while (usedSlugs.contains(slug)) {
      suffix++;
      slug = '${base.isEmpty ? 'pack' : base}-$suffix';
    }
    usedSlugs.add(slug);

    packs.add(
      EmojiPack(
        id: parsed.id,
        slug: slug,
        displayName: parsed.displayName,
        avatar: parsed.avatar,
        images: parsed.images,
      ),
    );
  }

  void addAccountDataPack(
    String type, {
    String? slugHint,
    String? fallbackDisplayName,
  }) {
    final event = client.accountData[type];
    if (event == null) return;
    addPack(
      'account:$type',
      event.content,
      slugHint: slugHint,
      fallbackDisplayName: fallbackDisplayName,
    );
  }

  void addRoomPacks(Room target, String type) {
    final states = target.states[type];
    if (states == null) return;
    for (final entry in states.entries) {
      final stateKey = entry.key;
      addPack(
        '${target.id}|$type|$stateKey',
        entry.value.content,
        slugHint: stateKey.isEmpty ? null : stateKey,
        fallbackDisplayName: target.getLocalizedDisplayname(),
        fallbackAvatar: target.avatar,
      );
    }
  }

  void addReferencedPacks(String accountDataType, String eventType) {
    final event = client.accountData[accountDataType];
    final rooms = event?.content.tryGetMap<String, Object?>('rooms');
    if (rooms == null) return;
    for (final roomEntry in rooms.entries) {
      final target = client.getRoomById(RoomId(roomEntry.key));
      // 参照先のルームが無い、または未参加ならスキップする。
      if (target == null || target.membership != Membership.join) continue;
      for (final stateKey in _stateKeysOf(roomEntry.value)) {
        final packEvent = target.states[eventType]?[stateKey];
        if (packEvent == null) continue;
        addPack(
          '${target.id}|$eventType|$stateKey',
          packEvent.content,
          slugHint: stateKey.isEmpty ? null : stateKey,
          fallbackDisplayName: target.getLocalizedDisplayname(),
          fallbackAvatar: target.avatar,
        );
      }
    }
  }

  // 1. 個人のパック（stable 名と legacy 名の両方）
  addAccountDataPack(
    AppConfig.imagePackAccountDataType,
    slugHint: 'user',
    fallbackDisplayName: 'user',
  );
  addAccountDataPack(
    AppConfig.legacyUserEmotesAccountDataType,
    slugHint: 'user',
    fallbackDisplayName: 'user',
  );
  // 2. stable の参照パック
  addReferencedPacks(
    AppConfig.imagePackRoomsAccountDataType,
    AppConfig.imagePackEventType,
  );
  // 3. legacy の参照パック
  addReferencedPacks(
    AppConfig.legacyEmoteRoomsAccountDataType,
    AppConfig.legacyRoomEmotesEventType,
  );
  // 4. 現在のルームのパック
  addRoomPacks(room, AppConfig.imagePackEventType);
  addRoomPacks(room, AppConfig.legacyRoomEmotesEventType);
  // 5. canonical space のパック（近い順）
  for (final space in _canonicalSpaceChain(client, room, spaceParentIndex)) {
    addRoomPacks(space, AppConfig.imagePackEventType);
    addRoomPacks(space, AppConfig.legacyRoomEmotesEventType);
  }

  return EmojiCatalog(packs);
}

/// `m.image_pack.rooms` / `im.ponies.emote_rooms` の state_key 一覧を取り出す。
///
/// 仕様では `{state_key: {}}`。実装によっては state_key の配列もあり得るため両方受ける。
Iterable<String> _stateKeysOf(Object? value) sync* {
  if (value is Map) {
    for (final key in value.keys) {
      if (key is String) yield key;
    }
  } else if (value is List) {
    for (final key in value) {
      if (key is String) yield key;
    }
  }
}

Map<String, List<String>> _buildSpaceParentIndex(Client client) {
  final index = <String, List<String>>{};
  for (final space in client.rooms) {
    if (!space.isSpace || space.membership != Membership.join) continue;
    // `spaceChildren` は via のない子を除外するが、テストしやすいように
    // state から直接読んで同じ条件（via が空でない）を適用する。
    final children = space.states[EventTypes.SpaceChild];
    if (children == null) continue;
    for (final entry in children.entries) {
      final childId = entry.key;
      if (childId.isEmpty) continue;
      final via = entry.value.content.tryGetList<String>('via');
      if (via == null || via.isEmpty) continue;
      (index[childId] ??= []).add(space.id);
    }
  }
  return index;
}

const _maxSpaceDepth = 5;

/// 現在のルームから canonical space を近い順にたどる（循環防止・深さ上限あり）。
List<Room> _canonicalSpaceChain(
  Client client,
  Room room,
  Map<String, List<String>> parentIndex,
) {
  final result = <Room>[];
  final visited = <String>{room.id};
  var frontier = _parentSpaceIds(room, parentIndex);
  var depth = 0;
  while (frontier.isNotEmpty && depth < _maxSpaceDepth) {
    final next = <String>[];
    for (final id in frontier) {
      if (!visited.add(id)) continue;
      final space = client.getRoomById(RoomId(id));
      if (space == null ||
          !space.isSpace ||
          space.membership != Membership.join) {
        continue;
      }
      result.add(space);
      next.addAll(_parentSpaceIds(space, parentIndex));
    }
    frontier = next;
    depth++;
  }
  return result;
}

/// ルームの親スペース。`m.space.parent` の canonical を優先し、
/// 無ければ joined space の `m.space.child` から作った索引にフォールバックする。
List<String> _parentSpaceIds(Room room, Map<String, List<String>> parentIndex) {
  final canonical = <String>[
    for (final parent in room.spaceParents)
      if (parent.canonical == true && parent.roomId != null) parent.roomId!,
  ];
  if (canonical.isNotEmpty) return canonical;
  return parentIndex[room.id] ?? const [];
}
