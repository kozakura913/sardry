// スペースの階層を「カテゴリ → ルーム」に変換する。
//
// - スペース直下のルーム → 既定カテゴリ「テキストルーム」「ボイスルーム」
// - 子スペース → カテゴリ（1 階層だけ展開。孫スペースはそのカテゴリ内では無視）
// - 並び順: m.space.child の order（辞書順）→ order なし → 名前順
// - type: org.matrix.msc3417.call のルーム → ボイスルーム
//
// テストしやすいように、変換本体（buildRoomTree）は SDK の型に依存しない。

import 'package:matrix/matrix.dart';

import '../../core/app_config.dart';
import '../../l10n/generated/app_localizations.dart';

enum RoomKind { text, voice }

const _maxCachedIdLength = 255;
const _maxCachedViaLength = 255;
const _maxCachedChildren = 1000;
const _maxCachedVia = 10;

bool _validCacheId(Object? value) =>
    value is String &&
    value.isNotEmpty &&
    value.startsWith('!') &&
    value.length <= _maxCachedIdLength;

/// ツリーを作るための、ルーム 1 つ分の情報。
class SpaceRoomInfo {
  const SpaceRoomInfo({
    required this.id,
    required this.name,
    this.isSpace = false,
    this.isVoice = false,
    this.joined = true,
    this.children = const [],
    this.unread = 0,
    this.highlight = 0,
    this.encrypted = false,
    this.topic = '',
    this.canonicalAlias,
  });

  final String id;
  final String name;
  final bool isSpace;
  final bool isVoice;
  final bool joined;

  /// ルームの正規エイリアス（未設定なら null）。
  final String? canonicalAlias;

  /// スペースの場合の子（m.space.child）。
  final List<SpaceChildRef> children;
  final int unread;
  final int highlight;
  final bool encrypted;
  final String topic;

  /// ローカルキャッシュ用の JSON。未参加ルームの補完に必要な項目だけを持つ。
  Map<String, Object?> toCacheJson() => {
    'id': id,
    'name': name,
    'isSpace': isSpace,
    'isVoice': isVoice,
    'topic': topic,
    if (canonicalAlias != null) 'canonicalAlias': canonicalAlias,
    'children': [for (final c in children) c.toCacheJson()],
  };

  /// キャッシュから復元する。破損・型不一致は null / 既定値へフォールバックする。
  static SpaceRoomInfo? fromCacheJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || !_validCacheId(id)) return null;
    final name = json['name'];
    final isSpace = json['isSpace'];
    final isVoice = json['isVoice'];
    final topic = json['topic'];
    final rawAlias = json['canonicalAlias'];
    final canonicalAlias =
        rawAlias is String &&
            rawAlias.startsWith('#') &&
            rawAlias.length <= _maxCachedIdLength
        ? rawAlias
        : null;
    final rawChildren = json['children'];
    final children = <SpaceChildRef>[];
    if (rawChildren is List) {
      final seen = <String>{};
      for (final rawChild in rawChildren) {
        if (children.length >= _maxCachedChildren) break;
        final child = SpaceChildRef.fromCacheJson(rawChild);
        if (child == null) continue;
        if (!seen.add(child.roomId)) continue;
        children.add(child);
      }
    }
    return SpaceRoomInfo(
      id: id,
      name: name is String ? name : id,
      isSpace: isSpace is bool && isSpace,
      isVoice: isVoice is bool && isVoice,
      joined: false,
      children: children,
      topic: topic is String ? topic : '',
      canonicalAlias: canonicalAlias,
    );
  }
}

class SpaceChildRef {
  const SpaceChildRef(
    this.roomId, {
    this.order,
    this.suggested = false,
    this.via = const [],
  });
  final String roomId;
  final String? order;
  final bool suggested;

  /// m.space.child の `via`（参加時に使うホームサーバー名）。
  final List<String> via;

  /// ローカルキャッシュ用の JSON。
  Map<String, Object?> toCacheJson() => {
    'roomId': roomId,
    'order': order,
    'suggested': suggested,
    'via': via,
  };

  /// キャッシュから復元する。破損・型不一致は null / 既定値へフォールバックする。
  static SpaceChildRef? fromCacheJson(Object? json) {
    if (json is! Map) return null;
    final roomId = json['roomId'];
    if (roomId is! String || !_validCacheId(roomId)) return null;
    final order = json['order'];
    final suggested = json['suggested'];
    final rawVia = json['via'];
    final via = <String>[];
    if (rawVia is List) {
      final seen = <String>{};
      final candidates = <String>[];
      for (final value in rawVia) {
        if (candidates.length >= _maxCachedVia) break;
        if (value is! String ||
            value.isEmpty ||
            value.length > _maxCachedViaLength) {
          continue;
        }
        if (!seen.add(value)) continue;
        candidates.add(value);
      }
      via.addAll(normalizeSpaceVia(candidates));
    }
    return SpaceChildRef(
      roomId,
      order: order is String && _validOrder(order) ? order : null,
      suggested: suggested is bool ? suggested : false,
      via: via,
    );
  }
}

class RoomEntry {
  const RoomEntry({
    required this.roomId,
    required this.name,
    required this.kind,
    this.joined = true,
    this.unread = 0,
    this.highlight = 0,
    this.encrypted = false,
    this.topic = '',
    this.via = const [],
    this.parentSpaceId,
    this.parentSpaceJoined = true,
    this.parentSpaceVia = const [],
  });

  final String roomId;
  final String name;
  final RoomKind kind;

  /// 参加していないルーム（スペース階層 API から得たもの）。
  final bool joined;
  final int unread;
  final int highlight;
  final bool encrypted;
  final String topic;

  /// m.space.child の `via`（参加時に使うホームサーバー名）。
  final List<String> via;

  /// 子スペース配下のルームのとき、その子スペースのルーム ID。
  final String? parentSpaceId;

  /// 親が既定カテゴリまたは参加済みの子スペースなら true。
  final bool parentSpaceJoined;

  /// 親が未参加の子スペースのとき、トップレベルスペースの
  /// m.space.child から得た `via`。
  final List<String> parentSpaceVia;

  @override
  String toString() => '${kind == RoomKind.voice ? '🔊' : '#'}$name';
}

class RoomCategory {
  const RoomCategory({
    required this.id,
    required this.name,
    required this.rooms,
    this.kind,
  });

  /// 子スペースの ID。既定カテゴリでは `default:text` / `default:voice`。
  final String id;
  final String name;
  final List<RoomEntry> rooms;

  /// 既定カテゴリの場合の種類（+ ボタンで作るルームの種類に使う）。
  final RoomKind? kind;

  bool get isDefault => id.startsWith('default:');

  @override
  String toString() => '$name$rooms';
}

/// m.space.child の order の妥当性（仕様: 0x20〜0x7E の 50 文字以下）。
bool _validOrder(String? o) =>
    o != null &&
    o.isNotEmpty &&
    o.length <= 50 &&
    o.codeUnits.every((c) => c >= 0x20 && c <= 0x7E);

/// via から空文字を除き、重複を落とす（参加時の via 解決でも使う）。
List<String> normalizeSpaceVia(Iterable<String> via) {
  final result = <String>[];
  for (final s in via) {
    if (s.isEmpty || result.contains(s)) continue;
    result.add(s);
  }
  return result;
}

int compareSpaceChildren(
  ({String? order, String name, String id}) a,
  ({String? order, String name, String id}) b,
) {
  final ao = _validOrder(a.order) ? a.order : null;
  final bo = _validOrder(b.order) ? b.order : null;
  if (ao != null && bo != null) {
    final c = ao.compareTo(bo);
    if (c != 0) return c;
  } else if (ao != null) {
    return -1;
  } else if (bo != null) {
    return 1;
  }
  final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return n != 0 ? n : a.id.compareTo(b.id);
}

/// ツリー変換の本体。[lookup] は ID からルーム情報を返す（知らないルームは null）。
List<RoomCategory> buildRoomTree(
  SpaceRoomInfo space,
  SpaceRoomInfo? Function(String roomId) lookup, {
  bool includeUnjoined = true,
  required AppLocalizations l10n,
}) {
  RoomEntry toEntry(
    SpaceRoomInfo r, {
    List<String> via = const [],
    String? parentSpaceId,
    bool parentSpaceJoined = true,
    List<String> parentSpaceVia = const [],
  }) => RoomEntry(
    roomId: r.id,
    name: r.name,
    kind: r.isVoice ? RoomKind.voice : RoomKind.text,
    joined: r.joined,
    unread: r.unread,
    highlight: r.highlight,
    encrypted: r.encrypted,
    topic: r.topic,
    via: normalizeSpaceVia(via),
    parentSpaceId: parentSpaceId,
    parentSpaceJoined: parentSpaceJoined,
    parentSpaceVia: normalizeSpaceVia(parentSpaceVia),
  );

  List<(SpaceChildRef, SpaceRoomInfo)> sortedChildren(SpaceRoomInfo s) {
    final list = <(SpaceChildRef, SpaceRoomInfo)>[];
    final seen = <String>{};
    for (final c in s.children) {
      if (!seen.add(c.roomId)) continue;
      final info = lookup(c.roomId);
      if (info == null) continue;
      if (!info.joined && !includeUnjoined) continue;
      list.add((c, info));
    }
    list.sort(
      (a, b) => compareSpaceChildren(
        (order: a.$1.order, name: a.$2.name, id: a.$2.id),
        (order: b.$1.order, name: b.$2.name, id: b.$2.id),
      ),
    );
    return list;
  }

  final text = <RoomEntry>[];
  final voice = <RoomEntry>[];
  final subCategories = <RoomCategory>[];

  for (final (childRef, child) in sortedChildren(space)) {
    if (child.isSpace) {
      if (child.id == space.id) continue;
      final rooms = [
        for (final (grandRef, grand) in sortedChildren(child))
          if (!grand.isSpace)
            toEntry(
              grand,
              via: grandRef.via,
              parentSpaceId: child.id,
              parentSpaceJoined: child.joined,
              parentSpaceVia: childRef.via,
            ),
      ];
      subCategories.add(
        RoomCategory(id: child.id, name: child.name, rooms: rooms),
      );
    } else {
      (child.isVoice ? voice : text).add(toEntry(child, via: childRef.via));
    }
  }

  return [
    RoomCategory(
      id: 'default:text',
      name: l10n.spacesDefaultTextCategory,
      rooms: text,
      kind: RoomKind.text,
    ),
    RoomCategory(
      id: 'default:voice',
      name: l10n.spacesDefaultVoiceCategory,
      rooms: voice,
      kind: RoomKind.voice,
    ),
    ...subCategories,
  ];
}

// ---- SDK の Room からの変換 ----

bool isVoiceRoom(Room room) =>
    room.getState(EventTypes.RoomCreate)?.content.tryGet<String>('type') ==
    AppConfig.voiceRoomType;

SpaceRoomInfo roomToInfo(Room room) => SpaceRoomInfo(
  id: room.id,
  name: room.getLocalizedDisplayname(),
  isSpace: room.isSpace,
  isVoice: isVoiceRoom(room),
  joined: room.membership == Membership.join,
  children: room.isSpace
      ? [
          for (final c in room.spaceChildren)
            if (c.roomId != null)
              SpaceChildRef(
                c.roomId!,
                order: c.order,
                suggested: c.suggested ?? false,
                via: c.via,
              ),
        ]
      : const [],
  unread: room.notificationCount,
  highlight: room.highlightCount,
  encrypted: room.encrypted,
  topic: room.topic,
  canonicalAlias: room.canonicalAlias.isEmpty ? null : room.canonicalAlias,
);

SpaceRoomInfo hierarchyChunkToInfo(SpaceRoomsChunk$2 chunk) {
  final alias = chunk.canonicalAlias;
  return SpaceRoomInfo(
    id: chunk.roomId,
    name: chunk.name ?? alias ?? chunk.roomId,
    isSpace: chunk.roomType == 'm.space',
    isVoice: chunk.roomType == AppConfig.voiceRoomType,
    joined: false,
    children: [
      for (final c in chunk.childrenState)
        SpaceChildRef(
          c.stateKey ?? '',
          order: c.content.tryGet<String>('order'),
          suggested: c.content.tryGet<bool>('suggested') ?? false,
          via: c.content.tryGetList<String>('via') ?? const [],
        ),
    ],
    topic: chunk.topic ?? '',
    canonicalAlias: alias == null || alias.isEmpty ? null : alias,
  );
}

/// ID からルーム情報を返す。参加中のルームは SDK の Room を優先し、
/// 未参加・招待中のルームはスペース階層 API の結果を優先する（無ければ SDK）。
SpaceRoomInfo? spaceRoomInfo(
  Client client,
  Map<String, SpaceRoomInfo> hierarchy,
  String id,
) {
  final room = client.getRoomById(RoomId(id));
  if (room != null && room.membership == Membership.join) {
    return roomToInfo(room);
  }
  // 招待中の Room は invite_state（stripped state）だけで、通常は
  // m.space.child を含まない。先に階層 API の結果を使わないと、招待中の
  // 子スペース配下のルームがツリーから消える。
  final info = hierarchy[id];
  if (info != null) return info;
  if (room != null && room.membership == Membership.invite) {
    return roomToInfo(room);
  }
  return null;
}

/// SDK の Room からツリーを作る。[hierarchy] はスペース階層 API の結果（未参加ルームの補完用）。
List<RoomCategory> buildSpaceTree(
  Room space,
  Client client, {
  required AppLocalizations l10n,
  Map<String, SpaceRoomInfo> hierarchy = const {},
}) {
  return buildRoomTree(
    roomToInfo(space),
    (id) => spaceRoomInfo(client, hierarchy, id),
    l10n: l10n,
  );
}

/// スペース直下および参加済み子スペース配下のすべての既知の子ルームが
/// ローカル SDK で参加済み（Membership.join）なら true。
bool hasAllKnownChildrenJoined(Room space, Client client) {
  bool isJoined(String roomId) =>
      client.getRoomById(RoomId(roomId))?.membership == Membership.join;

  for (final child in space.spaceChildren) {
    final childId = child.roomId;
    if (childId == null || childId.isEmpty || childId == space.id) continue;
    final childRoom = client.getRoomById(RoomId(childId));
    if (childRoom == null || childRoom.membership != Membership.join) {
      return false;
    }
    if (!childRoom.isSpace) continue;
    for (final grandChild in childRoom.spaceChildren) {
      final grandChildId = grandChild.roomId;
      if (grandChildId == null || grandChildId.isEmpty) continue;
      if (!isJoined(grandChildId)) return false;
    }
  }
  return true;
}

/// どのスペースにも属さないルーム（DM を除く）。
List<Room> orphanRooms(Client client) {
  final inSpace = <String>{};
  for (final r in client.rooms) {
    if (r.isSpace && r.membership == Membership.join) {
      for (final c in r.spaceChildren) {
        if (c.roomId != null) inSpace.add(c.roomId!);
      }
    }
  }
  return client.rooms
      .where(
        (r) =>
            r.membership == Membership.join &&
            !r.isSpace &&
            !r.isDirectChat &&
            !inSpace.contains(r.id) &&
            r.spaceParents.every(
              (p) => client.getRoomById(RoomId(p.roomId ?? '')) == null,
            ),
      )
      .toList();
}

/// トップレベルのスペース（他の参加中スペースの子になっていないもの）。
List<Room> topLevelSpaces(Client client) {
  final spaces = client.rooms
      .where((r) => r.isSpace && r.membership == Membership.join)
      .toList();
  final childIds = {
    for (final s in spaces)
      for (final c in s.spaceChildren)
        if (c.roomId != null) c.roomId!,
  };
  return spaces.where((s) => !childIds.contains(s.id)).toList();
}
