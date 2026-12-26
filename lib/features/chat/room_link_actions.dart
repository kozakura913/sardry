// ルームリンクのタップ遷移・親スペース解決・未参加ルームへの参加。

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/ui_action.dart';
import '../../core/client_manager.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';
import 'room_link_view.dart';

final Set<String> _openingRoomLinkTargets = <String>{};
// parentId, parentVia, hierarchyVia, belongsInCurrentSpace
typedef _TapContext = ({String? id, List<String> p, List<String> h, bool b});
bool _isJoinedSpace(Room? room) =>
    room != null && room.isSpace && room.membership == Membership.join;

_TapContext _resolveTapContext(
  MatrixRoomLink link,
  Client client,
  String resolvedId,
  Map<String, SpaceRoomInfo> hierarchy,
  String? currentSpaceId,
  List<SpaceChildRef> currentSpaceChildren,
) {
  final refs = [
    ...currentSpaceChildren,
    for (final space in hierarchy.values) ...space.children,
  ];
  bool matches(String id) => id == resolvedId || id == link.target;
  final target = refs.firstWhereOrNull((r) => matches(r.roomId));
  final parentId = hierarchy.values
      .where(
        (s) =>
            s.isSpace &&
            s.id != resolvedId &&
            s.id != currentSpaceId &&
            s.children.any((c) => matches(c.roomId)),
      )
      .firstWhereOrNull((s) {
        final local = client.getRoomById(RoomId(s.id));
        return local != null ? local.membership != Membership.join : !s.joined;
      })
      ?.id;
  final parentVia =
      refs
          .where((r) => r.roomId == parentId)
          .map((r) => normalizeSpaceVia(r.via))
          .firstWhereOrNull((v) => v.isNotEmpty) ??
      const <String>[];
  final belongs =
      currentSpaceId?.isNotEmpty == true &&
      (resolvedId == currentSpaceId ||
          target != null ||
          hierarchy.containsKey(link.target) ||
          (link.isAlias &&
              hierarchy.values.any((i) => i.canonicalAlias == link.target)));
  final hvia = normalizeSpaceVia(target?.via ?? const []);
  return (id: parentId, p: parentVia, h: hvia, b: belongs);
}

/// ルームリンクのタップ処理（ナビゲーション・未参加なら確認して参加）。
Future<void> openRoomLink(
  BuildContext context,
  MatrixRoomLink link, {
  String? displayName,
}) async {
  if (!_openingRoomLinkTargets.add(link.target)) return;
  try {
    final container = ProviderScope.containerOf(context, listen: false);
    final client = container.read(clientProvider);
    final nav = container.read(navProvider.notifier);
    final currentSpaceId = container.read(navProvider).spaceId;
    final currentSpace = currentSpaceId?.isNotEmpty == true
        ? client.getRoomById(RoomId(currentSpaceId!))
        : null;
    final currentSpaceChildren = currentSpace != null && currentSpace.isSpace
        ? [
            for (final c in currentSpace.spaceChildren)
              if (c.roomId != null)
                SpaceChildRef(
                  c.roomId!,
                  order: c.order,
                  suggested: c.suggested ?? false,
                  via: c.via,
                ),
          ]
        : const <SpaceChildRef>[];
    final hierarchy = currentSpaceId?.isNotEmpty == true
        ? container.read(spaceHierarchyProvider(currentSpaceId!)).value ??
              const <String, SpaceRoomInfo>{}
        : const <String, SpaceRoomInfo>{};
    final display = resolveRoomLinkDisplay(
      link: link,
      client: client,
      hierarchy: hierarchy,
      rawLabel: displayName,
    );
    final l10n = context.l10n;
    final tap = _resolveTapContext(
      link,
      client,
      display.resolvedId,
      hierarchy,
      currentSpaceId,
      currentSpaceChildren,
    );
    String? resolveSpaceId(String roomId, Room? room) {
      if (currentSpaceId?.isNotEmpty == true &&
          (tap.b ||
              currentSpaceChildren.any((c) => c.roomId == roomId) ||
              (room?.spaceParents.any((p) => p.roomId == currentSpaceId) ??
                  false))) {
        return currentSpaceId;
      }
      return room?.spaceParents
              .map((p) => p.roomId)
              .whereType<String>()
              .firstWhereOrNull(
                (id) =>
                    id.isNotEmpty &&
                    _isJoinedSpace(client.getRoomById(RoomId(id))),
              ) ??
          client.rooms
              .firstWhereOrNull(
                (r) =>
                    _isJoinedSpace(r) &&
                    r.spaceChildren.any((c) => c.roomId == roomId),
              )
              ?.id;
    }

    void openRoom(String roomId, Room? room, bool isSpace, bool isVoice) {
      if (isSpace) return nav.selectSpace(roomId);
      final spaceId = resolveSpaceId(roomId, room);
      if (spaceId == null && currentSpaceId != null) nav.selectSpace(null);
      nav.openRoom(
        roomId,
        view: isVoice ? MainView.voice : MainView.chat,
        spaceId: spaceId,
      );
    }

    final localRoom = link.isRoomId
        ? client.getRoomById(RoomId(link.target))
        : link.isAlias
        ? client.getRoomByAlias(RoomAlias(link.target))
        : null;
    if (localRoom?.membership == Membership.invite) {
      nav.openRoom(localRoom!.id);
      return;
    }
    final isLocal = localRoom != null;
    if (isLocal ? localRoom.membership == Membership.join : display.joined) {
      openRoom(
        isLocal ? localRoom.id : display.resolvedId,
        isLocal ? localRoom : client.getRoomById(RoomId(display.resolvedId)),
        isLocal ? localRoom.isSpace : display.isSpace,
        isLocal ? isVoiceRoom(localRoom) : display.isVoice,
      );
      return;
    }
    final label = displayName != null && displayName.trim().isNotEmpty
        ? displayName.trim()
        : display.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.chatRoomLinkJoinTitle),
        content: Text(l10n.chatRoomLinkJoinBody(label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.chatJoin),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await runUiAction(context, () async {
      final joinedId = await joinRoom(
        client,
        RoomEntry(
          roomId: display.resolvedId,
          name: display.name,
          kind: display.isVoice ? RoomKind.voice : RoomKind.text,
          via: normalizeSpaceVia([...link.via, ...tap.h]),
          parentSpaceId: tap.id,
          parentSpaceJoined: false,
          parentSpaceVia: tap.p,
        ),
      );
      if (context.mounted &&
          tap.id != null &&
          currentSpaceId?.isNotEmpty == true) {
        container.invalidate(spaceHierarchyProvider(currentSpaceId!));
      }
      if (!context.mounted) return;
      final room =
          client.getRoomById(joinedId) ??
          (link.isAlias ? client.getRoomByAlias(RoomAlias(link.target)) : null);
      openRoom(
        room?.id ?? joinedId,
        room,
        room?.isSpace ?? display.isSpace,
        room != null ? isVoiceRoom(room) : display.isVoice,
      );
    }, errorMessage: l10n.chatJoinRoomFailed);
  } finally {
    _openingRoomLinkTargets.remove(link.target);
  }
}
