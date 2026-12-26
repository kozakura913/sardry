// 入退室などのシステム表示。

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../l10n/generated/app_localizations.dart';
import '../spaces/space_tree.dart';
import 'call_presence.dart';
import 'message_grouping.dart';

/// 入退室などのシステム表示。
class SystemEventTile extends StatelessWidget {
  const SystemEventTile({super.key, required this.event, this.callPresence});
  final Event event;

  /// 通話メンバーシップのイベントなら、その入退室（TimelineData.callPresence）。
  final CallPresenceChange? callPresence;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final who = event.senderFromMemoryOrFallback.calcDisplayname();
    final call = callPresence;
    final (icon, label) = call != null
        ? _call(who, call, l10n)
        : _other(who, l10n);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 6, 16, 6),
      child: Row(
        children: [
          Icon(icon, size: 14, color: colors.textDim),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: text.dim)),
          Text(
            formatRelativeTime(event.originServerTs, l10n),
            style: text.time,
          ),
        ],
      ),
    );
  }

  (IconData, String) _other(String who, AppLocalizations l10n) {
    return switch (event.type) {
      EventTypes.RoomCreate => (
        Icons.flag_outlined,
        l10n.chatSystemRoomCreated(who),
      ),
      EventTypes.RoomName => (
        Icons.edit_outlined,
        l10n.chatSystemRoomNameChanged(
          who,
          event.content.tryGet<String>('name') ?? '',
        ),
      ),
      EventTypes.RoomTopic => (
        Icons.edit_outlined,
        l10n.chatSystemRoomTopicChanged(who),
      ),
      EventTypes.Encryption => (
        Icons.lock_outline,
        l10n.chatSystemEncryptionEnabled(who),
      ),
      EventTypes.RoomMember => _member(who, l10n),
      _ => (Icons.info_outline, event.type),
    };
  }

  (IconData, String) _call(
    String who,
    CallPresenceChange change,
    AppLocalizations l10n,
  ) {
    // ボイスルームでは「ボイスチャット」、DM などの通話では「通話」と呼ぶ。
    final voiceRoom = isVoiceRoom(event.room);
    return switch (change) {
      CallPresenceChange.joined => (
        Icons.headset_mic_outlined,
        voiceRoom ? l10n.chatVoiceChatJoined(who) : l10n.chatCallJoined(who),
      ),
      CallPresenceChange.left => (
        Icons.headset_off_outlined,
        voiceRoom ? l10n.chatVoiceChatLeft(who) : l10n.chatCallLeft(who),
      ),
    };
  }

  (IconData, String) _member(String who, AppLocalizations l10n) {
    final target =
        event.stateKeyUser?.calcDisplayname() ?? event.stateKey ?? '';
    final m = event.content.tryGet<String>('membership');
    final prev = event.prevContent?['membership'];
    return switch (m) {
      'join' => (Icons.login, l10n.chatSystemJoined(target)),
      'leave' when prev == 'invite' && event.senderId == event.stateKey => (
        Icons.block,
        l10n.chatSystemDeclinedInvite(target),
      ),
      'leave' when event.senderId != event.stateKey => (
        Icons.logout,
        l10n.chatSystemKicked(who, target),
      ),
      'leave' => (Icons.logout, l10n.chatSystemLeft(target)),
      'invite' => (Icons.person_add_alt, l10n.chatSystemInvited(who, target)),
      'ban' => (Icons.gavel, l10n.chatSystemBanned(who, target)),
      _ => (Icons.person_outline, l10n.chatSystemMembershipChanged(target)),
    };
  }
}
