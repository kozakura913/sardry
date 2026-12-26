// matrix_rtc_session.dart（MatrixRtcSessionManager）と
// VoiceController.roomParticipants のテスト。
// 実際の matrix SDK の Client に sync を流し込んで確認する。

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const roomId = '!voice:example.org';
const otherRoomId = '!text:example.org';

Map<String, Object?> member(
  String userId,
  String name, {
  String membership = 'join',
}) => {
  'type': 'm.room.member',
  'state_key': userId,
  'sender': userId,
  'event_id': '\$m_$userId',
  'origin_server_ts': 1,
  'content': {'membership': membership, 'displayname': name},
};

Map<String, Object?> callMember(
  String userId,
  String deviceId,
  Map<String, Object?> content, {
  required int ts,
}) => {
  'type': kCallMemberEventType,
  'state_key': '_${userId}_${deviceId}_m.call',
  'sender': userId,
  'event_id': '\$c_${userId}_$deviceId$ts',
  'origin_server_ts': ts,
  'content': content,
};

Map<String, Object?> joinContent(String userId, String deviceId) =>
    buildSessionMembershipContent(
      userId: userId,
      deviceId: deviceId,
      transports: [
        RtcTransport.livekit(
          livekitServiceUrl: 'https://livekit-jwt.call.matrix.org',
        ),
      ],
      expires: 600000,
    );

SyncUpdate sync(String batch, Map<String, List<Map<String, Object?>>> rooms) =>
    SyncUpdate.fromJson({
      'next_batch': batch,
      'rooms': {
        'join': {
          for (final e in rooms.entries)
            e.key: {
              'state': {'events': e.value},
              'timeline': {'events': <Object?>[]},
            },
        },
      },
    });

void main() {
  late Client client;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    client = Client(
      'rtc-test',
      database: await MatrixSdkDatabase.init(
        'rtc_test_${DateTime.now().microsecondsSinceEpoch}',
        database: await databaseFactoryFfi.openDatabase(
          ':memory:',
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  tearDown(() async {
    await client.dispose(closeDatabase: true);
  });

  test('参加していないルームの通話参加者も取得でき、変化が通知される', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final manager = MatrixRtcSessionManager(client);
    expect(client.importantStateEvents, contains(kCallMemberEventType));

    await client.handleSync(
      sync('1', {
        roomId: [
          {
            'type': 'm.room.create',
            'state_key': '',
            'sender': '@alice:example.org',
            'event_id': r'$create',
            'origin_server_ts': 1,
            'content': {'type': kCallRoomType, 'room_version': '10'},
          },
          member('@alice:example.org', 'Alice'),
          member('@bob:example.org', 'Bob'),
          callMember(
            '@alice:example.org',
            'AAA',
            joinContent('@alice:example.org', 'AAA'),
            ts: now - 1000,
          ),
        ],
        otherRoomId: [member('@alice:example.org', 'Alice')],
      }),
    );
    manager.start();
    final room = client.getRoomById(const RoomId(roomId))!;
    expect(isCallRoom(room), isTrue);
    expect(isCallRoom(client.getRoomById(const RoomId(otherRoomId))!), isFalse);
    expect(manager.membershipsFor(roomId).single.userId, '@alice:example.org');
    expect(manager.activeCalls.keys, [roomId]);

    // start() 時点の計算結果の通知を流しきってから購読する。
    await pumpEventQueue();
    final changed = <String>[];
    final sub = manager.onRoomChanged.listen(changed.add);

    // Bob が参加する。
    await client.handleSync(
      sync('2', {
        roomId: [
          callMember(
            '@bob:example.org',
            'BBB',
            joinContent('@bob:example.org', 'BBB'),
            ts: now,
          ),
        ],
      }),
    );
    await pumpEventQueue();
    expect(changed, [roomId]);
    expect(manager.membershipsFor(roomId).map((m) => m.userId), [
      '@alice:example.org',
      '@bob:example.org',
    ]);

    // VoiceController.roomParticipants は表示名を付けて返す。
    final vc = VoiceController(client, sessionManager: manager);
    final participants = vc.roomParticipants(room);
    expect(participants.map((p) => p.displayName), ['Alice', 'Bob']);
    expect(participants.map((p) => p.deviceId), ['AAA', 'BBB']);
    expect(vc.activeCallRoomIds, {roomId});

    // Alice が退出（空の content）。
    await client.handleSync(
      sync('3', {
        roomId: [
          callMember('@alice:example.org', 'AAA', const {}, ts: now + 1),
        ],
      }),
    );
    await pumpEventQueue();
    expect(changed, [roomId, roomId]);
    expect(vc.roomParticipants(room).single.displayName, 'Bob');

    // Bob がルームから退出したら、メンバーシップが残っていても数えない。
    await client.handleSync(
      sync('4', {
        roomId: [member('@bob:example.org', 'Bob', membership: 'leave')],
      }),
    );
    await pumpEventQueue();
    expect(manager.membershipsFor(roomId), isEmpty);
    expect(manager.activeCalls, isEmpty);

    await sub.cancel();
    await vc.dispose();
    await manager.dispose();
  });

  test('未参加ルームの参加者にメンバーシップの音声・配信フラグが反映される', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final manager = MatrixRtcSessionManager(client);
    final content = buildSessionMembershipContent(
      userId: '@alice:example.org',
      deviceId: 'AAA',
      transports: [
        RtcTransport.livekit(
          livekitServiceUrl: 'https://livekit-jwt.call.matrix.org',
        ),
      ],
      expires: 600000,
      applicationData: const RtcVoiceMemberFlags(
        isMuted: true,
        isDeafened: true,
        isStreaming: true,
      ).toApplicationData(),
    );
    await client.handleSync(
      sync('1', {
        roomId: [
          {
            'type': 'm.room.create',
            'state_key': '',
            'sender': '@alice:example.org',
            'event_id': r'$create',
            'origin_server_ts': 1,
            'content': {'type': kCallRoomType, 'room_version': '10'},
          },
          member('@alice:example.org', 'Alice'),
          callMember('@alice:example.org', 'AAA', content, ts: now),
        ],
      }),
    );
    manager.start();
    await pumpEventQueue();
    final room = client.getRoomById(const RoomId(roomId))!;
    final vc = VoiceController(client, sessionManager: manager);
    final p = vc.roomParticipants(room).single;
    expect(p.isMuted, isTrue);
    expect(p.isDeafened, isTrue);
    expect(p.isStreaming, isTrue);
    await vc.dispose();
    await manager.dispose();
  });

  test('期限切れのメンバーシップは数えない', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final manager = MatrixRtcSessionManager(client);
    await client.handleSync(
      sync('1', {
        roomId: [
          member('@ghost:example.org', 'Ghost'),
          callMember(
            '@ghost:example.org',
            'GGG',
            joinContent('@ghost:example.org', 'GGG'),
            ts: now - 600001,
          ),
        ],
      }),
    );
    manager.start();
    expect(manager.membershipsFor(roomId), isEmpty);
    await manager.dispose();
  });

  test('VoiceController は m.room.member のプロフィール更新で roomParticipantsChanged を通知し新アバターを返す', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final vc = VoiceController(client);
    addTearDown(vc.dispose);

    await client.handleSync(
      SyncUpdate.fromJson({
        'next_batch': '1',
        'rooms': {
          'join': {
            roomId: {
              'state': {
                'events': [
                  {
                    'type': 'm.room.create',
                    'state_key': '',
                    'sender': '@alice:example.org',
                    'event_id': r'$create',
                    'origin_server_ts': 1,
                    'content': {'type': kCallRoomType, 'room_version': '10'},
                  },
                  {
                    'type': 'm.room.member',
                    'state_key': '@alice:example.org',
                    'sender': '@alice:example.org',
                    'event_id': r'$m1',
                    'origin_server_ts': 1,
                    'content': {'membership': 'join', 'displayname': 'Alice'},
                  },
                  {
                    'type': kCallMemberEventType,
                    'state_key': '_@alice:example.org_DEV1_m.call',
                    'sender': '@alice:example.org',
                    'event_id': r'$c1',
                    'origin_server_ts': now,
                    'content': buildSessionMembershipContent(
                      userId: '@alice:example.org',
                      deviceId: 'DEV1',
                      transports: [
                        RtcTransport.livekit(
                          livekitServiceUrl: 'https://livekit.example.org',
                        ),
                      ],
                      expires: 600000,
                    ),
                  },
                ],
              },
              'timeline': {'events': <Object?>[]},
            },
          },
        },
      }),
    );
    await pumpEventQueue();

    final room = client.getRoomById(const RoomId(roomId))!;
    expect(vc.roomParticipants(room).single.avatarUrl, isNull);
    await pumpEventQueue();

    final changed = <String>[];
    final sub = vc.roomParticipantsChanged.listen(changed.add);
    addTearDown(sub.cancel);

    // 通話に参加していない別メンバーの m.room.member では通知されない
    await client.handleSync(
      SyncUpdate.fromJson({
        'next_batch': '2',
        'rooms': {
          'join': {
            roomId: {
              'state': {
                'events': [
                  {
                    'type': 'm.room.member',
                    'state_key': '@bob:example.org',
                    'sender': '@bob:example.org',
                    'event_id': r'$m_bob',
                    'origin_server_ts': now + 500,
                    'content': {
                      'membership': 'join',
                      'displayname': 'Bob',
                      'avatar_url': 'mxc://example.org/bob',
                    },
                  },
                ],
              },
              'timeline': {'events': <Object?>[]},
            },
          },
        },
      }),
    );
    await pumpEventQueue();
    expect(changed, isEmpty);

    // 通話参加中メンバーのプロフィール（avatar_url）が更新された m.room.member が届く
    await client.handleSync(
      SyncUpdate.fromJson({
        'next_batch': '3',
        'rooms': {
          'join': {
            roomId: {
              'state': {
                'events': [
                  {
                    'type': 'm.room.member',
                    'state_key': '@alice:example.org',
                    'sender': '@alice:example.org',
                    'event_id': r'$m2',
                    'origin_server_ts': now + 1000,
                    'content': {
                      'membership': 'join',
                      'displayname': 'Alice New',
                      'avatar_url': 'mxc://example.org/new_avatar',
                    },
                  },
                ],
              },
              'timeline': {'events': <Object?>[]},
            },
          },
        },
      }),
    );
    await pumpEventQueue();

    expect(changed, contains(roomId));
    final updated = vc.roomParticipants(room).single;
    expect(updated.displayName, 'Alice New');
    expect(updated.avatarUrl, Uri.parse('mxc://example.org/new_avatar'));
  });
}
