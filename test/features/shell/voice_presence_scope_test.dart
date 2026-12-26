// メンバー一覧の通話参加中表示で参照するスペース範囲の回帰テスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// `SpaceChild` は SDK の公開 API から export されていないが、
// `Room.spaceChildren` の要素型として組み立てる必要がある。
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/shell/member_list.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

const _roomId = '!room:example.org';

SpaceChild _spaceChild(String roomId, {String? order}) {
  final event = _MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn({
    'via': <String>['example.org'],
    'order': ?order,
  });
  return SpaceChild.fromState(event);
}

_MockRoom _room({
  String id = _roomId,
  bool isSpace = false,
  Membership membership = Membership.join,
  String? displayName,
  List<SpaceChild> spaceChildren = const [],
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.isSpace).thenReturn(isSpace);
  when(() => room.membership).thenReturn(membership);
  when(() => room.spaceChildren).thenReturn(spaceChildren);
  when(() => room.getLocalizedDisplayname()).thenReturn(displayName ?? id);
  return room;
}

_MockClient _clientOf(List<Room> rooms) {
  final roomById = {for (final r in rooms) r.id: r};
  final client = _MockClient();
  when(() => client.rooms).thenReturn(rooms);
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    return roomById[id];
  });
  return client;
}

void main() {
  group('voicePresenceScopeRooms', () {
    test('選択中スペース直下と参加済み子スペース直下の参加済みルームだけを返す', () {
      const spaceId = '!space-a:example.org';
      const childSpaceId = '!category-a:example.org';
      const directRoomId = '!direct:example.org';
      const childRoomId = '!child-room:example.org';
      const grandSpaceId = '!grand-space:example.org';
      const grandRoomId = '!grand-room:example.org';
      const otherSpaceRoomId = '!other-space-room:example.org';
      const unjoinedRoomId = '!unjoined-room:example.org';
      const unjoinedSpaceId = '!unjoined-space:example.org';
      const unjoinedSpaceRoomId = '!unjoined-space-room:example.org';

      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(directRoomId),
          _spaceChild(childSpaceId),
          _spaceChild(unjoinedRoomId),
          _spaceChild(unjoinedSpaceId),
        ],
      );
      final childSpace = _room(
        id: childSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(childRoomId), _spaceChild(grandSpaceId)],
      );
      final grandSpace = _room(
        id: grandSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(grandRoomId)],
      );
      final directRoom = _room(id: directRoomId);
      final childRoom = _room(id: childRoomId);
      final grandRoom = _room(id: grandRoomId);
      final otherSpaceRoom = _room(id: otherSpaceRoomId);
      final unjoinedRoom = _room(
        id: unjoinedRoomId,
        membership: Membership.leave,
      );
      final unjoinedSpace = _room(
        id: unjoinedSpaceId,
        isSpace: true,
        membership: Membership.invite,
        spaceChildren: [_spaceChild(unjoinedSpaceRoomId)],
      );
      final unjoinedSpaceRoom = _room(id: unjoinedSpaceRoomId);

      final client = _clientOf([
        space,
        childSpace,
        grandSpace,
        directRoom,
        childRoom,
        grandRoom,
        otherSpaceRoom,
        unjoinedRoom,
        unjoinedSpace,
        unjoinedSpaceRoom,
      ]);

      final result = voicePresenceScopeRooms(
        client,
        roomId: directRoomId,
        spaceId: spaceId,
      );

      expect(result.map((r) => r.id), [directRoomId, childRoomId]);
    });

    test('現在の roomId が選択中スペースの範囲外なら現在のルーム自身だけを返す', () {
      const spaceId = '!space-a:example.org';
      const directRoomId = '!direct:example.org';
      const childSpaceId = '!category-a:example.org';
      const grandSpaceId = '!grand-space:example.org';
      const grandRoomId = '!grand-room:example.org';
      const unjoinedChildSpaceId = '!unjoined-child:example.org';
      const unjoinedChildSpaceRoomId = '!unjoined-child-room:example.org';
      const otherSpaceRoomId = '!other-space-room:example.org';
      const dmRoomId = '!dm:example.org';

      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(directRoomId),
          _spaceChild(childSpaceId),
          _spaceChild(unjoinedChildSpaceId),
        ],
      );
      final childSpace = _room(
        id: childSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(grandSpaceId)],
      );
      final grandSpace = _room(
        id: grandSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(grandRoomId)],
      );
      final unjoinedChildSpace = _room(
        id: unjoinedChildSpaceId,
        isSpace: true,
        membership: Membership.leave,
        spaceChildren: [_spaceChild(unjoinedChildSpaceRoomId)],
      );
      final directRoom = _room(id: directRoomId);
      final grandRoom = _room(id: grandRoomId);
      final unjoinedChildSpaceRoom = _room(id: unjoinedChildSpaceRoomId);
      final otherSpaceRoom = _room(id: otherSpaceRoomId);
      final dmRoom = _room(id: dmRoomId);
      final client = _clientOf([
        space,
        childSpace,
        grandSpace,
        unjoinedChildSpace,
        directRoom,
        grandRoom,
        unjoinedChildSpaceRoom,
        otherSpaceRoom,
        dmRoom,
      ]);

      for (final currentRoomId in [
        otherSpaceRoomId,
        dmRoomId,
        unjoinedChildSpaceRoomId,
        grandRoomId,
      ]) {
        final result = voicePresenceScopeRooms(
          client,
          roomId: currentRoomId,
          spaceId: spaceId,
        );
        expect(result.map((r) => r.id), [currentRoomId]);
      }
    });

    test('getRoomById が null の子・孫・現在ルームは無視し、参加済み子スペース内の未参加ルームも除外する', () {
      const spaceId = '!space-a:example.org';
      const directRoomId = '!direct:example.org';
      const missingChildId = '!missing-child:example.org';
      const childSpaceId = '!category-a:example.org';
      const missingGrandRoomId = '!missing-grand-room:example.org';
      const unjoinedChildRoomId = '!unjoined-child-room:example.org';

      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(directRoomId),
          _spaceChild(missingChildId),
          _spaceChild(childSpaceId),
        ],
      );
      final childSpace = _room(
        id: childSpaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(missingGrandRoomId),
          _spaceChild(unjoinedChildRoomId),
        ],
      );
      final directRoom = _room(id: directRoomId);
      final unjoinedChildRoom = _room(
        id: unjoinedChildRoomId,
        membership: Membership.leave,
      );
      final client = _clientOf([
        space,
        childSpace,
        directRoom,
        unjoinedChildRoom,
      ]);

      final result = voicePresenceScopeRooms(
        client,
        roomId: directRoomId,
        spaceId: spaceId,
      );
      expect(result.map((r) => r.id), [directRoomId]);

      const missingCurrentId = '!missing-current:example.org';
      expect(
        voicePresenceScopeRooms(
          client,
          roomId: missingCurrentId,
          spaceId: spaceId,
        ),
        isEmpty,
      );
      expect(
        voicePresenceScopeRooms(
          client,
          roomId: missingCurrentId,
          spaceId: null,
        ),
        isEmpty,
      );
    });

    test('自己参照や重複する spaceChildren でも重複排除して返す', () {
      const spaceId = '!space-a:example.org';
      const directRoomId = '!direct:example.org';
      const childSpaceId = '!category-a:example.org';
      const childRoomId = '!child-room:example.org';

      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(spaceId),
          _spaceChild(directRoomId),
          _spaceChild(directRoomId),
          _spaceChild(childSpaceId),
          _spaceChild(childSpaceId),
        ],
      );
      final childSpace = _room(
        id: childSpaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(childRoomId),
          _spaceChild(childRoomId),
          _spaceChild(spaceId),
        ],
      );
      final directRoom = _room(id: directRoomId);
      final childRoom = _room(id: childRoomId);
      final client = _clientOf([space, childSpace, directRoom, childRoom]);

      final result = voicePresenceScopeRooms(
        client,
        roomId: directRoomId,
        spaceId: spaceId,
      );

      expect(result.map((r) => r.id), [directRoomId, childRoomId]);
    });

    test('ホームでは現在開いているルーム自身だけを返す', () {
      const currentRoomId = '!current:example.org';
      const spaceId = '!space-a:example.org';
      const spaceVoiceId = '!space-voice:example.org';
      const dmRoomId = '!dm:example.org';

      final currentRoom = _room(id: currentRoomId);
      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(spaceVoiceId)],
      );
      final spaceVoice = _room(id: spaceVoiceId);
      final dmRoom = _room(id: dmRoomId);
      final client = _clientOf([currentRoom, space, spaceVoice, dmRoom]);

      final result = voicePresenceScopeRooms(
        client,
        roomId: currentRoomId,
        spaceId: null,
      );

      expect(result.map((r) => r.id), [currentRoomId]);
    });

    test('spaceId が存在しない・未参加の場合は現在のルーム自身にフォールバックする', () {
      const currentRoomId = '!current:example.org';
      const unjoinedSpaceId = '!space-a:example.org';
      const childRoomId = '!child-room:example.org';
      const missingSpaceId = '!missing-space:example.org';

      final currentRoom = _room(id: currentRoomId);
      final unjoinedSpace = _room(
        id: unjoinedSpaceId,
        isSpace: true,
        membership: Membership.leave,
        spaceChildren: [_spaceChild(childRoomId)],
      );
      final childRoom = _room(id: childRoomId);
      final client = _clientOf([currentRoom, unjoinedSpace, childRoom]);

      for (final spaceId in [missingSpaceId, unjoinedSpaceId]) {
        final result = voicePresenceScopeRooms(
          client,
          roomId: currentRoomId,
          spaceId: spaceId,
        );
        expect(result.map((r) => r.id), [currentRoomId]);
      }
    });

    test('spaceChildren がバラバラでも buildRoomTree と同じ順序で返す', () {
      const spaceId = '!space:example.org';
      const directLateId = '!direct-late:example.org';
      const directEarlyId = '!direct-early:example.org';
      const directNameFirstId = '!direct-name-first:example.org';
      const directNameSecondId = '!direct-name-second:example.org';
      const subOrderedId = '!sub-ordered:example.org';
      const subUnorderedId = '!sub-unordered:example.org';
      const grandSecondId = '!grand-second:example.org';
      const grandFirstId = '!grand-first:example.org';
      const grandUnorderedId = '!grand-unordered:example.org';
      const otherGrandId = '!other-grand:example.org';

      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(directNameSecondId),
          _spaceChild(subUnorderedId),
          _spaceChild(directLateId, order: '20'),
          _spaceChild(subOrderedId, order: '05'),
          _spaceChild(directNameFirstId),
          _spaceChild(directEarlyId, order: '02'),
        ],
      );
      final subOrdered = _room(
        id: subOrderedId,
        isSpace: true,
        displayName: 'ZetaSub',
        spaceChildren: [
          _spaceChild(grandSecondId, order: '02'),
          _spaceChild(grandUnorderedId),
          _spaceChild(grandFirstId, order: '01'),
        ],
      );
      final subUnordered = _room(
        id: subUnorderedId,
        isSpace: true,
        displayName: 'AlphaSub',
        spaceChildren: [_spaceChild(otherGrandId)],
      );
      final directLate = _room(id: directLateId, displayName: 'Delta');
      final directEarly = _room(id: directEarlyId, displayName: 'Zulu');
      final directNameFirst = _room(
        id: directNameFirstId,
        displayName: 'bravo',
      );
      final directNameSecond = _room(
        id: directNameSecondId,
        displayName: 'Alpha',
      );
      final grandSecond = _room(id: grandSecondId, displayName: 'GrandBeta');
      final grandFirst = _room(id: grandFirstId, displayName: 'GrandZulu');
      final grandUnordered = _room(
        id: grandUnorderedId,
        displayName: 'GrandAlpha',
      );
      final otherGrand = _room(id: otherGrandId, displayName: 'OtherGrand');
      final client = _clientOf([
        space,
        subOrdered,
        subUnordered,
        directLate,
        directEarly,
        directNameFirst,
        directNameSecond,
        grandSecond,
        grandFirst,
        grandUnordered,
        otherGrand,
      ]);

      final result = voicePresenceScopeRooms(
        client,
        roomId: directNameSecondId,
        spaceId: spaceId,
      );

      expect(result.map((r) => r.id), [
        directEarlyId,
        directLateId,
        directNameSecondId,
        directNameFirstId,
        grandFirstId,
        grandSecondId,
        grandUnorderedId,
        otherGrandId,
      ]);
    });

    test('選択中 spaceId が参加済みの非スペースルームなら現在のルーム自身にフォールバックする', () {
      const nonSpaceId = '!not-a-space:example.org';
      const currentRoomId = '!current:example.org';
      final nonSpace = _room(id: nonSpaceId, displayName: '非スペース');
      final currentRoom = _room(id: currentRoomId);
      final client = _clientOf([nonSpace, currentRoom]);

      for (final roomId in [nonSpaceId, currentRoomId]) {
        final result = voicePresenceScopeRooms(
          client,
          roomId: roomId,
          spaceId: nonSpaceId,
        );
        expect(result.map((r) => r.id), [roomId]);
      }
    });

    test('複数スペースに属するルームは選択中スペースのスコープに 1 回だけ含める', () {
      const selectedSpaceId = '!space-a:example.org';
      const otherSpaceId = '!space-b:example.org';
      const sharedRoomId = '!shared:example.org';
      const childSpaceId = '!category:example.org';
      const childRoomId = '!child-room:example.org';

      final selectedSpace = _room(
        id: selectedSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(childSpaceId), _spaceChild(sharedRoomId)],
      );
      final childSpace = _room(
        id: childSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(sharedRoomId), _spaceChild(childRoomId)],
      );
      final otherSpace = _room(
        id: otherSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(sharedRoomId)],
      );
      final sharedRoom = _room(id: sharedRoomId);
      final childRoom = _room(id: childRoomId);
      final client = _clientOf([
        selectedSpace,
        childSpace,
        otherSpace,
        sharedRoom,
        childRoom,
      ]);

      final result = voicePresenceScopeRooms(
        client,
        roomId: sharedRoomId,
        spaceId: selectedSpaceId,
      );

      expect(result.map((r) => r.id), [sharedRoomId, childRoomId]);
    });

    test('現在のルームが選択中スペース自身または未参加なら空を返す', () {
      const spaceId = '!space:example.org';
      const voiceRoomId = '!voice:example.org';
      const unjoinedRoomId = '!unjoined:example.org';

      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(voiceRoomId)],
      );
      final voiceRoom = _room(id: voiceRoomId);
      final unjoinedRoom = _room(
        id: unjoinedRoomId,
        membership: Membership.leave,
      );
      final client = _clientOf([space, voiceRoom, unjoinedRoom]);

      expect(
        voicePresenceScopeRooms(client, roomId: spaceId, spaceId: spaceId),
        isEmpty,
      );
      expect(
        voicePresenceScopeRooms(
          client,
          roomId: unjoinedRoomId,
          spaceId: spaceId,
        ),
        isEmpty,
      );
      expect(
        voicePresenceScopeRooms(client, roomId: unjoinedRoomId, spaceId: null),
        isEmpty,
      );
    });
  });
}
