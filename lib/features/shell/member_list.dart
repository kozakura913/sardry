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
String roomServerName(String roomId) => RoomId(roomId).domain ?? '';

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
                              style: MvText.header,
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

class MemberList extends ConsumerWidget {
  const MemberList({super.key, required this.roomId});
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final client = ref.watch(clientProvider);
    final members = ref.watch(roomMembersProvider(roomId));
    final users = members.value ?? const <User>[];

    // 誰がどの通話に参加しているか（全ルーム分）。
    final inCall = <String, String>{};
    final muted = <String>{};
    for (final r in client.rooms) {
      if (r.membership != Membership.join) continue;
      final ps =
          ref.watch(roomVoiceParticipantsProvider(r.id)).value ??
          const <VoiceParticipant>[];
      for (final p in ps) {
        inCall[p.userId] = r.getLocalizedDisplayname();
        if (p.isMuted || p.isDeafened) muted.add(p.userId);
      }
    }

    bool isOnline(User u) {
      if (u.id == client.userID || inCall.containsKey(u.id)) return true;
      // ignore: deprecated_member_use
      final p = client.presences[u.id];
      return p != null && p.presence == PresenceType.online;
    }

    final online = users.where(isOnline).toList()..sort(_byName);
    final offline = users.where((u) => !isOnline(u)).toList()..sort(_byName);

    Widget tile(User u, {required bool on}) {
      final name = u.calcDisplayname();
      final call = inCall[u.id];
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          children: [
            MvAvatar(
              name: name,
              seed: u.id,
              mxc: u.avatarUrl,
              size: 32,
              dim: !on,
              presence: on ? PresenceDot.online : PresenceDot.none,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    u.id == client.userID ? l10n.shellSelf(name) : name,
                    overflow: TextOverflow.ellipsis,
                    style: on
                        ? MvText.user
                        : MvText.user.copyWith(
                            color: MvColors.textDim,
                            fontWeight: FontWeight.w500,
                          ),
                  ),
                  if (call != null)
                    Row(
                      children: [
                        const Icon(
                          Icons.volume_up,
                          size: 11,
                          color: MvColors.accentText,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            muted.contains(u.id)
                                ? l10n.shellInCallMuted(call)
                                : l10n.shellInCall(call),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: MvColors.accentText,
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
        if (online.isNotEmpty) ...[
          _header(l10n.shellOnlineSection(online.length)),
          for (final u in online) tile(u, on: true),
        ],
        if (offline.isNotEmpty) ...[
          _header(
            online.isEmpty
                ? l10n.shellMembersSection(offline.length)
                : l10n.shellOfflineSection(offline.length),
          ),
          for (final u in offline) tile(u, on: online.isEmpty),
        ],
      ],
    );
  }

  static int _byName(User a, User b) => a
      .calcDisplayname()
      .toLowerCase()
      .compareTo(b.calcDisplayname().toLowerCase());

  Widget _header(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
    child: Text(t, style: MvText.category),
  );
}

/// ルーム情報ウィジェット（暗号化・RTC SFU・サーバー）。
class RoomInfoWidget extends ConsumerWidget {
  const RoomInfoWidget({super.key, required this.roomId});
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final client = ref.watch(clientProvider);
    final room = client.getRoomById(RoomId(roomId));
    if (room == null) return const SizedBox.shrink();
    final server = roomServerName(room.id);
    final call = ref.watch(voiceCallStateProvider).value;
    final inThis = call?.roomId == roomId && (call?.isActive ?? false);

    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(k, style: MvText.dim),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              v,
              maxLines: 1,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: MvText.code,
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
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: MvColors.accentText,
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
