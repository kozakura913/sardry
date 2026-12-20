// MSC4354 スティッキーイベントの抽出・バッファリング・購読前リプレイ（Issue #16）のテスト。

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';
import 'package:sardry/features/voice/rtc/sticky_events.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _roomId = '!voice:example.org';

Map<String, Object?> _stickyMemberEvent({
  required String userId,
  required String deviceId,
  required int ts,
  String type = kRtcMemberEventType,
  String? eventId,
  bool leave = false,
}) => {
  'type': type,
  'sender': userId,
  'event_id':
      eventId ?? '\$sticky_${userId}_${deviceId}_${leave ? 'l' : 'j'}_$ts',
  'origin_server_ts': ts,
  'content': leave
      ? buildRtcLeftMembershipContent(memberId: '$userId:$deviceId')
      : buildRtcMembershipContent(
          userId: userId,
          deviceId: deviceId,
          memberId: '$userId:$deviceId',
          transports: [
            RtcTransport.livekit(
              livekitServiceUrl: 'https://livekit-jwt.call.matrix.org',
            ),
          ],
        ),
};

Map<String, Object?> _joinRoomSyncJson(
  String batch, {
  List<Map<String, Object?>> timeline = const [],
  List<Map<String, Object?>> sticky = const [],
  List<Map<String, Object?>> msc4354Sticky = const [],
  List<Map<String, Object?>> unstableSticky = const [],
}) => {
  'next_batch': batch,
  'rooms': {
    'join': {
      _roomId: {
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
              'event_id': r'$m_alice',
              'origin_server_ts': 1,
              'content': {'membership': 'join', 'displayname': 'Alice'},
            },
            {
              'type': 'm.room.member',
              'state_key': '@bob:example.org',
              'sender': '@bob:example.org',
              'event_id': r'$m_bob',
              'origin_server_ts': 1,
              'content': {'membership': 'join', 'displayname': 'Bob'},
            },
          ],
        },
        'timeline': {'events': timeline},
        if (sticky.isNotEmpty) 'sticky': {'events': sticky},
        if (msc4354Sticky.isNotEmpty)
          'msc4354_sticky': {'events': msc4354Sticky},
        if (unstableSticky.isNotEmpty)
          'org.matrix.msc4354.sticky': {'events': unstableSticky},
      },
    },
  },
};

void main() {
  setUpAll(sqfliteFfiInit);

  group('parseStickyEventsFromSyncJson / StickySyncCollector / StickySyncHttpClient', () {
    test(
      'sticky / msc4354_sticky / org.matrix.msc4354.sticky の 3 形式すべてから抽出する',
      () {
        final now = DateTime.now().millisecondsSinceEpoch;
        final json = _joinRoomSyncJson(
          '1',
          sticky: [
            _stickyMemberEvent(
              userId: '@alice:example.org',
              deviceId: 'A',
              ts: now,
            ),
          ],
          msc4354Sticky: [
            _stickyMemberEvent(
              userId: '@carol:example.org',
              deviceId: 'C',
              ts: now,
            ),
          ],
          unstableSticky: [
            _stickyMemberEvent(
              userId: '@bob:example.org',
              deviceId: 'B',
              ts: now,
              type: kRtcMemberUnstableEventType,
            ),
          ],
        );

        final parsed = parseStickyEventsFromSyncJson(json);
        expect(parsed, hasLength(3));
        expect(parsed.map((e) => e.sender), [
          '@alice:example.org',
          '@carol:example.org',
          '@bob:example.org',
        ]);
      },
    );

    test(
      'StickySyncCollector は別 event.type を衝突させず、古い ts を無視し、期限切れ・上限を管理する',
      () {
        final collector = StickySyncCollector(maxEventsPerRoom: 2);
        addTearDown(collector.dispose);

        // 同じ sender / sticky_key でも event.type が違えば両方保持される
        collector.addEvent(
          StickySyncEvent(
            roomId: _roomId,
            eventJson: _stickyMemberEvent(
              userId: '@alice:example.org',
              deviceId: 'A',
              ts: 2000,
            ),
          ),
        );
        collector.addEvent(
          const StickySyncEvent(
            roomId: _roomId,
            eventJson: {
              'type': 'm.rtc.notification',
              'sender': '@alice:example.org',
              'event_id': r'$notif1',
              'origin_server_ts': 2500,
              'content': {'msc4354_sticky_key': '@alice:example.org:A'},
            },
          ),
        );
        expect(collector.bufferedEventsFor(_roomId), hasLength(2));

        // 古い origin_server_ts は無視される
        collector.addEvent(
          StickySyncEvent(
            roomId: _roomId,
            eventJson: _stickyMemberEvent(
              userId: '@alice:example.org',
              deviceId: 'A',
              ts: 1000,
              leave: true,
            ),
          ),
        );
        final memberEv = collector
            .bufferedEventsFor(_roomId)
            .firstWhere((e) => e.type == kRtcMemberEventType);
        expect(memberEv.originServerTs, 2000);

        // maxEventsPerRoom=2 を超えると最古が押し出される
        collector.addEvent(
          StickySyncEvent(
            roomId: _roomId,
            eventJson: _stickyMemberEvent(
              userId: '@bob:example.org',
              deviceId: 'B',
              ts: 3000,
            ),
          ),
        );
        expect(collector.bufferedEventsFor(_roomId), hasLength(2));

        // pruneExpired で期限切れが削除される
        collector.pruneExpired(3000 + kStickyDurationMs);
        expect(collector.bufferedEventsFor(_roomId), isEmpty);
      },
    );

    test(
      'StickySyncHttpClient は GET /sync 200（gzip 含む）のみ観測し、異常系でも透過する',
      () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final syncBody = jsonEncode(
          _joinRoomSyncJson(
            '1',
            sticky: [
              _stickyMemberEvent(
                userId: '@alice:example.org',
                deviceId: 'A',
                ts: now,
              ),
            ],
          ),
        );
        final gzippedBody = gzip.encode(utf8.encode(syncBody));
        final collector = StickySyncCollector();
        addTearDown(collector.dispose);

        final inner = MockClient((req) async {
          if (req.url.queryParameters['mode'] == 'gzip') {
            return http.Response.bytes(
              gzippedBody,
              200,
              headers: {'content-encoding': 'gzip'},
            );
          }
          if (req.url.queryParameters['mode'] == 'broken') {
            return http.Response('{not-json "sticky"', 200);
          }
          if (req.url.queryParameters['mode'] == 'error') {
            return http.Response(syncBody, 500);
          }
          if (req.url.path.endsWith('/_matrix/client/v3/sync')) {
            return http.Response(syncBody, 200);
          }
          return http.Response('non-sync-body', 200);
        });
        final httpClient = StickySyncHttpClient(
          collector: collector,
          inner: inner,
        );
        addTearDown(httpClient.close);

        // 非 sync パス / 非 200 / POST / 壊れた JSON はバッファを汚さない
        expect(
          (await httpClient.get(
            Uri.parse('https://example.org/_matrix/client/v3/versions'),
          )).body,
          'non-sync-body',
        );
        expect(
          (await httpClient.get(
            Uri.parse('https://example.org/_matrix/client/v3/sync?mode=error'),
          )).statusCode,
          500,
        );
        expect(
          (await httpClient.post(
            Uri.parse('https://example.org/_matrix/client/v3/sync'),
          )).statusCode,
          200,
        );
        expect(
          (await httpClient.get(
            Uri.parse('https://example.org/_matrix/client/v3/sync?mode=broken'),
          )).statusCode,
          200,
        );
        expect(collector.bufferedEvents, isEmpty);

        // gzip 圧縮された /sync レスポンスでも抽出でき、元のバイト列をそのまま返す
        final gzRes = await httpClient.get(
          Uri.parse('https://example.org/_matrix/client/v3/sync?mode=gzip'),
        );
        expect(gzRes.bodyBytes, gzippedBody);
        expect(collector.bufferedEventsFor(_roomId), hasLength(1));
        expect(
          collector.bufferedEventsFor(_roomId).single.sender,
          '@alice:example.org',
        );
      },
    );
  });

  group('MatrixRtcSessionManager MSC4354 sticky events', () {
    late Client client;
    late StickySyncCollector collector;

    setUp(() async {
      collector = StickySyncCollector();
      client = Client(
        'sticky-test',
        database: await MatrixSdkDatabase.init(
          'sticky_test_${DateTime.now().microsecondsSinceEpoch}',
          database: await databaseFactoryFfi.openDatabase(
            ':memory:',
            options: OpenDatabaseOptions(singleInstance: false),
          ),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
      StickySyncCollector.attach(client, collector);
    });

    tearDown(() async {
      await collector.dispose();
      await client.dispose(closeDatabase: true);
    });

    test('start() 後に新規ルームが初回 /sync で到着した場合（handleSync より先に onStickyEvent 発火）も反映される', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final manager = MatrixRtcSessionManager(client, nowMs: () => now);
      addTearDown(manager.dispose);
      manager.start();

      final syncJson = _joinRoomSyncJson(
        '1',
        msc4354Sticky: [
          _stickyMemberEvent(
            userId: '@alice:example.org',
            deviceId: 'A',
            ts: now,
          ),
        ],
      );

      // HTTP 層が handleSync より先に sticky イベントを通知する（この時点では room == null）
      collector.ingestSyncJson(syncJson);
      await Future<void>.delayed(Duration.zero);
      expect(client.getRoomById(const RoomId(_roomId)), isNull);

      // 直後に SDK の handleSync が走ると、保留されていた sticky イベントがリプレイされる
      await client.handleSync(SyncUpdate.fromJson(syncJson));
      await Future<void>.delayed(Duration.zero);

      final members = manager.membershipsFor(_roomId);
      expect(members, hasLength(1));
      expect(members.single.userId, '@alice:example.org');
    });

    test(
      'start() より前に /sync の sticky.events で届いた参加者がリプレイされ、leave で消える',
      () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final syncJson = _joinRoomSyncJson(
          '1',
          sticky: [
            _stickyMemberEvent(
              userId: '@alice:example.org',
              deviceId: 'A',
              ts: now,
            ),
          ],
        );

        collector.ingestSyncBytes(
          Uint8List.fromList(utf8.encode(jsonEncode(syncJson))),
        );
        await client.handleSync(SyncUpdate.fromJson(syncJson));

        final manager = MatrixRtcSessionManager(client, nowMs: () => now);
        addTearDown(manager.dispose);
        manager.start();
        await Future<void>.delayed(Duration.zero);

        expect(manager.membershipsFor(_roomId), hasLength(1));

        // 同一 sticky_key の leave イベントで参加者が消える
        final leaveSync = _joinRoomSyncJson(
          '2',
          sticky: [
            _stickyMemberEvent(
              userId: '@alice:example.org',
              deviceId: 'A',
              ts: now + 1000,
              leave: true,
            ),
          ],
        );
        collector.ingestSyncJson(leaveSync);
        await client.handleSync(SyncUpdate.fromJson(leaveSync));
        await Future<void>.delayed(Duration.zero);

        expect(manager.membershipsFor(_roomId), isEmpty);
      },
    );

    test('ルーム退出 (sync.rooms.leave) 時にバッファとセッションがクリアされる', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final joinSync = _joinRoomSyncJson(
        '1',
        sticky: [
          _stickyMemberEvent(
            userId: '@alice:example.org',
            deviceId: 'A',
            ts: now,
          ),
        ],
      );
      collector.ingestSyncJson(joinSync);
      await client.handleSync(SyncUpdate.fromJson(joinSync));

      final manager = MatrixRtcSessionManager(client, nowMs: () => now);
      addTearDown(manager.dispose);
      manager.start();
      await Future<void>.delayed(Duration.zero);
      expect(manager.membershipsFor(_roomId), hasLength(1));

      await client.handleSync(
        SyncUpdate.fromJson({
          'next_batch': '2',
          'rooms': {
            'leave': {
              _roomId: {
                'state': {'events': <Object?>[]},
                'timeline': {'events': <Object?>[]},
              },
            },
          },
        }),
      );
      await Future<void>.delayed(Duration.zero);

      expect(collector.bufferedEventsFor(_roomId), isEmpty);
      expect(manager.membershipsFor(_roomId), isEmpty);
    });

    test(
      'start() より前にタイムライン経由で DB に保存された m.rtc.member も時系列順でリプレイされる',
      () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await client.handleSync(
          SyncUpdate.fromJson(
            _joinRoomSyncJson(
              '1',
              timeline: [
                _stickyMemberEvent(
                  userId: '@alice:example.org',
                  deviceId: 'A',
                  ts: now,
                ),
                // 期限切れのイベントはリプレイ対象外
                _stickyMemberEvent(
                  userId: '@bob:example.org',
                  deviceId: 'B',
                  ts: now - kStickyDurationMs - 1000,
                ),
              ],
            ),
          ),
        );

        final manager = MatrixRtcSessionManager(client, nowMs: () => now);
        addTearDown(manager.dispose);
        manager.start();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        final members = manager.membershipsFor(_roomId);
        expect(members, hasLength(1));
        expect(members.single.userId, '@alice:example.org');
      },
    );
  });
}
