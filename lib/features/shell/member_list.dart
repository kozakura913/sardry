// 右カラム（メンバー一覧 / スレッド）と、ルーム情報ウィジェット。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_avatar.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/client_manager.dart';
import '../chat/thread_panel.dart';
import '../spaces/space_tree.dart';
import '../voice/voice_models.dart';
import '../voice/voice_providers.dart';

/// ルーム ID からサーバー名を取り出す。
///
/// `split(':')` ではポート付きドメインや IPv6 リテラルが途中で切れてしまうため、
/// SDK の [RoomId.domain] を使う（Issue #25）。
/// Room v12 のドメインなしルーム ID（`!hash`）では空文字を返す。
String roomServerName(String roomId) => RoomId(roomId).domain ?? '';

/// ルーム情報に表示するサーバー名を解決する。
///
/// 1. Room v1〜v11 のルーム ID に含まれるドメイン
/// 2. Room v12 等のドメインなしルーム ID では `m.room.create` の送信者ドメイン
/// 3. それでも取れない場合は正規エイリアス（`m.room.canonical_alias`）のドメイン
/// いずれも取得できない場合は空文字を返す。
String resolveRoomServerName(Room room) {
  final fromRoomId = roomServerName(room.id);
  if (fromRoomId.isNotEmpty) return fromRoomId;

  final fromCreator = room.getState(EventTypes.RoomCreate)?.senderId.domain;
  if (fromCreator != null && fromCreator.isNotEmpty) return fromCreator;

  final fromAlias = room.canonicalAlias.domain;
  if (fromAlias != null && fromAlias.isNotEmpty) return fromAlias;

  return '';
}

/// メンバーの一覧（サーバーから全員分を取得する）。
final roomMembersProvider = FutureProvider.autoDispose
    .family<List<User>, String>((ref, roomId) async {
      final client = ref.watch(clientProvider);
      ref.watch(syncTickProvider);
      final room = client.getRoomById(RoomId(roomId));
      if (room == null) return const [];
      return room.requestParticipants(const [Membership.join], true);
    });

class RightColumn extends ConsumerWidget {
  const RightColumn({super.key, required this.roomId});
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.appText;

    final l10n = context.l10n;
    final nav = ref.watch(navProvider);
    final threadRootId = nav.threadRootId;
    final threadOpen =
        nav.rightPanel == RightPanel.thread && threadRootId != null;
    return SizedBox(
      width: threadOpen ? 380 : MvSize.memberList,
      child: Column(
        children: [
          Expanded(
            child: MvCard(
              shadow: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 56,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          if (threadOpen) ...[
                            MvRoundButton(
                              icon: Icons.close,
                              tooltip: l10n.commonClose,
                              size: 32,
                              iconSize: 16,
                              onPressed: () =>
                                  ref.read(navProvider.notifier).closeThread(),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              threadOpen
                                  ? l10n.chatThreads
                                  : l10n.shellMembersTab,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.header,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: threadOpen
                        ? ThreadPanel(
                            key: ValueKey(threadRootId),
                            roomId: roomId,
                            rootId: threadRootId,
                            showHeader: false,
                          )
                        : MemberList(roomId: roomId),
                  ),
                ],
              ),
            ),
          ),
          if (!threadOpen) ...[
            const SizedBox(height: MvSize.gap),
            RoomInfoWidget(roomId: roomId),
          ],
        ],
      ),
    );
  }
}

/// メンバー一覧でのロール区分。
///
/// チャット側の権限タグ（`powerTagOf`）と基準を揃え、
/// Room v12+ の作成者（[PowerLevel.owner]）も [admin] にまとめる。
enum MemberRoleGroup { admin, moderator, member }

/// メンバー一覧で通話参加中表示を収集する対象ルームを返す。
///
/// スペースを選択中なら、そのスペース直下と参加済み子スペース直下の
/// 参加済み非スペースルームを返す（[buildRoomTree] と同じ 1 階層展開）。
/// ただし現在開いている [roomId] がその範囲に含まれない場合は、
/// [roomId] 自身だけを返す。
/// ホーム（[spaceId] が null）やスペースが見つからない・未参加の場合も、
/// 現在開いている [roomId] 自身だけを返す。
List<Room> voicePresenceScopeRooms(
  Client client, {
  required String roomId,
  required String? spaceId,
}) {
  final result = <Room>[];
  final seen = <String>{};

  void addRoom(Room? room) {
    if (room == null) return;
    if (room.isSpace || room.membership != Membership.join) return;
    if (!seen.add(room.id)) return;
    result.add(room);
  }

  // 子（孫）を buildRoomTree と同じ順序（order → 名前 → ID）で並べる。
  List<({String? order, Room room})> sortedChildren(Room parent) {
    final children = <({String? order, Room room})>[];
    final childIds = <String>{};
    for (final ref in parent.spaceChildren) {
      final id = ref.roomId;
      if (id == null || id == parent.id || !childIds.add(id)) continue;
      final child = client.getRoomById(RoomId(id));
      if (child == null || child.membership != Membership.join) continue;
      children.add((order: ref.order, room: child));
    }
    children.sort(
      (a, b) => compareSpaceChildren(
        (order: a.order, name: a.room.getLocalizedDisplayname(), id: a.room.id),
        (order: b.order, name: b.room.getLocalizedDisplayname(), id: b.room.id),
      ),
    );
    return children;
  }

  if (spaceId != null) {
    final space = client.getRoomById(RoomId(spaceId));
    if (space != null && space.isSpace && space.membership == Membership.join) {
      seen.add(space.id);
      final children = sortedChildren(space);
      final childSpaces = <Room>[];
      for (final child in children) {
        if (child.room.isSpace) {
          childSpaces.add(child.room);
        } else {
          addRoom(child.room);
        }
      }
      // 子スペース配下は 1 階層だけ、子スペースの並び順どおりに追加する。
      for (final childSpace in childSpaces) {
        for (final grand in sortedChildren(childSpace)) {
          if (grand.room.isSpace) continue;
          addRoom(grand.room);
        }
      }
      if (result.any((r) => r.id == roomId)) {
        return result;
      }
      // 現在のルームが選択中スペースの範囲外なら、現在のルーム自身に
      // フォールバックする。
      result.clear();
      seen.clear();
    }
  }

  addRoom(client.getRoomById(RoomId(roomId)));
  return result;
}

/// 権限レベルからメンバー一覧のロール区分を返す。
MemberRoleGroup memberRoleGroupOf(PowerLevel powerLevel) {
  if (powerLevel.level >= PowerLevel.defaultAdminLevel) {
    return MemberRoleGroup.admin;
  }
  if (powerLevel.level >= PowerLevel.defaultModeratorLevel) {
    return MemberRoleGroup.moderator;
  }
  return MemberRoleGroup.member;
}

class MemberList extends ConsumerWidget {
  const MemberList({super.key, required this.roomId});
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final client = ref.watch(clientProvider);
    final spaceId = ref.watch(navProvider.select((n) => n.spaceId));
    ref.watch(syncTickProvider);
    final room = client.getRoomById(RoomId(roomId));
    final members = ref.watch(roomMembersProvider(roomId));
    final users = members.value ?? const <User>[];

    // 誰がどの通話に参加しているか（選択中スペースまたは現在のルームの範囲）。
    final inCall = <String, String>{};
    final muted = <String>{};
    for (final r in voicePresenceScopeRooms(
      client,
      roomId: roomId,
      spaceId: spaceId,
    )) {
      final ps =
          ref.watch(roomVoiceParticipantsProvider(r.id)).value ??
          const <VoiceParticipant>[];
      for (final p in ps) {
        inCall[p.userId] = r.getLocalizedDisplayname();
        if (p.isMuted || p.isDeafened) muted.add(p.userId);
      }
    }

    PowerLevel powerLevelOf(User u) =>
        room?.getPowerLevelByUserId(UserId(u.id)) ?? PowerLevel.user;

    int compareUsers(User a, User b) {
      final byPower = powerLevelOf(b).level.compareTo(powerLevelOf(a).level);
      if (byPower != 0) return byPower;
      final byName = _byName(a, b);
      if (byName != 0) return byName;
      return a.id.compareTo(b.id);
    }

    final admins = <User>[];
    final moderators = <User>[];
    final regularMembers = <User>[];
    for (final u in users) {
      switch (memberRoleGroupOf(powerLevelOf(u))) {
        case MemberRoleGroup.admin:
          admins.add(u);
        case MemberRoleGroup.moderator:
          moderators.add(u);
        case MemberRoleGroup.member:
          regularMembers.add(u);
      }
    }
    admins.sort(compareUsers);
    moderators.sort(compareUsers);
    regularMembers.sort(compareUsers);

    Widget tile(User u) {
      final name = u.calcDisplayname();
      final call = inCall[u.id];
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          children: [
            MvAvatar(name: name, seed: u.id, mxc: u.avatarUrl, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    u.id == client.userID ? l10n.shellSelf(name) : name,
                    overflow: TextOverflow.ellipsis,
                    style: text.user,
                  ),
                  if (call != null)
                    Row(
                      children: [
                        Icon(
                          Icons.volume_up,
                          size: 11,
                          color: colors.accentText,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            muted.contains(u.id)
                                ? l10n.shellInCallMuted(call)
                                : l10n.shellInCall(call),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: colors.accentText,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        if (members.isLoading && users.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (admins.isNotEmpty) ...[
          _header(context, l10n.shellAdminsSection(admins.length)),
          for (final u in admins) tile(u),
        ],
        if (moderators.isNotEmpty) ...[
          _header(context, l10n.shellModeratorsSection(moderators.length)),
          for (final u in moderators) tile(u),
        ],
        if (regularMembers.isNotEmpty) ...[
          _header(context, l10n.shellMembersSection(regularMembers.length)),
          for (final u in regularMembers) tile(u),
        ],
      ],
    );
  }

  static int _byName(User a, User b) => a
      .calcDisplayname()
      .toLowerCase()
      .compareTo(b.calcDisplayname().toLowerCase());

  Widget _header(BuildContext context, String t) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
    child: Text(t, style: context.appText.category),
  );
}

/// ルーム情報ウィジェット（暗号化・RTC SFU・サーバー）。
class RoomInfoWidget extends ConsumerWidget {
  const RoomInfoWidget({super.key, required this.roomId});
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final room = client.getRoomById(RoomId(roomId));
    if (room == null) return const SizedBox.shrink();
    final resolvedServer = resolveRoomServerName(room);
    final server = resolvedServer.isNotEmpty
        ? resolvedServer
        : l10n.shellServerUnknown;
    final call = ref.watch(voiceCallStateProvider).value;
    final inThis = call?.roomId == roomId && (call?.isActive ?? false);

    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(k, style: text.dim),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              v,
              maxLines: 1,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: text.code,
            ),
          ),
        ],
      ),
    );

    return MvCard(
      shadow: false,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.shellRoomInfo,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: colors.accentText,
            ),
          ),
          const SizedBox(height: 6),
          const Divider(),
          const SizedBox(height: 4),
          row(
            l10n.shellEncryption,
            room.encrypted
                ? l10n.shellEncryptionMegolm
                : l10n.shellEncryptionNone,
          ),
          if (isVoiceRoom(room) || inThis)
            row(
              'RTC SFU',
              inThis
                  ? 'LiveKit${call!.e2ee ? '（E2EE）' : ''}'
                  : 'LiveKit (MSC4143)',
            ),
          row(l10n.shellServer, server),
        ],
      ),
    );
  }
}
