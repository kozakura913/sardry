// 未読数・メンション数の集計（Discord と同じく、未読は太字、メンションは赤バッジ）。

import 'package:matrix/matrix.dart';

class UnreadInfo {
  const UnreadInfo({
    this.unread = false,
    this.notifications = 0,
    this.mentions = 0,
  });

  /// 未読があるか（ルーム名を太字にする）。
  final bool unread;
  final int notifications;

  /// メンション（ハイライト）数。赤いバッジで表示する。
  final int mentions;

  UnreadInfo operator +(UnreadInfo o) => UnreadInfo(
    unread: unread || o.unread,
    notifications: notifications + o.notifications,
    mentions: mentions + o.mentions,
  );

  static const none = UnreadInfo();
}

UnreadInfo unreadOf(Room room) => UnreadInfo(
  unread: room.isUnread || room.hasNewMessages && room.notificationCount > 0,
  notifications: room.notificationCount,
  mentions: room.isDirectChat ? room.notificationCount : room.highlightCount,
);

/// スペース配下（子スペースを含む、2 階層まで）の未読をまとめる。
UnreadInfo unreadOfSpace(Room space, Client client, {int depth = 2}) {
  var total = UnreadInfo.none;
  for (final c in space.spaceChildren) {
    final id = c.roomId;
    if (id == null) continue;
    final room = client.getRoomById(RoomId(id));
    if (room == null || room.membership != Membership.join) continue;
    if (room.isSpace) {
      if (depth > 1) {
        total = total + unreadOfSpace(room, client, depth: depth - 1);
      }
    } else {
      total = total + unreadOf(room);
    }
  }
  return total;
}

/// ホーム（DM）の未読。DM の通知数をすべてメンションとして数える。
UnreadInfo unreadOfDirectChats(Client client) {
  var total = UnreadInfo.none;
  for (final r in client.rooms) {
    if (r.membership == Membership.join && r.isDirectChat) {
      total = total + unreadOf(r);
    }
    if (r.membership == Membership.invite && !r.isSpace) {
      total = total + const UnreadInfo(unread: true, mentions: 1);
    }
  }
  return total;
}
