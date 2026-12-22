// 通話の入退室の判定（Issue #64）。

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/chat/call_presence.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';

const _alice = '@alice:example.org';
const _bob = '@bob:example.org';
final _transport = RtcTransport.livekit(
  livekitServiceUrl: 'https://lk.example.org',
);

Map<String, Object?> _session(String user, {int? createdTs, int? expires}) =>
    buildSessionMembershipContent(
      userId: user,
      deviceId: 'DEV',
      transports: [_transport],
      expires: expires ?? 600000,
      createdTs: createdTs,
    );

CallMemberEventInfo _state(
  String id,
  Map<String, Object?> content, {
  Map<String, Object?>? prev,
  String sender = _alice,
  int ts = 1000,
}) => CallMemberEventInfo(
  eventId: id,
  type: kCallMemberEventType,
  content: content,
  sender: sender,
  originServerTs: ts,
  stateKey: '_${sender}_DEV_m.call',
  prevContent: prev,
);

Map<String, Object?> _rtcJoin(String user) => buildRtcMembershipContent(
  userId: user,
  deviceId: 'DEV',
  memberId: '$user:DEV',
  transports: [_transport],
);

Map<String, Object?> _rtcLeave(String user) =>
    buildRtcLeftMembershipContent(memberId: '$user:DEV');

CallMemberEventInfo _sticky(
  String id,
  Map<String, Object?> content, {
  String sender = _alice,
  required int ts,
}) => CallMemberEventInfo(
  eventId: id,
  type: kRtcMemberEventType,
  content: content,
  sender: sender,
  originServerTs: ts,
);

void main() {
  group('state event（org.matrix.msc3401.call.member）', () {
    test('直前の状態が無い参加は「参加」', () {
      expect(
        callMemberStateChange(_state(r'$1', _session(_alice))),
        CallPresenceChange.joined,
      );
    });

    test('退出済み（{}）からの参加は「参加」', () {
      expect(
        callMemberStateChange(_state(r'$1', _session(_alice), prev: {})),
        CallPresenceChange.joined,
      );
    });

    test('参加中から {} は「退出」', () {
      expect(
        callMemberStateChange(_state(r'$1', {}, prev: _session(_alice))),
        CallPresenceChange.left,
      );
    });

    test('期限を延ばす送り直し（created_ts 付き）は出さない', () {
      final first = _session(_alice);
      final refresh = _session(_alice, createdTs: 1000, expires: 1200000);
      expect(
        callMemberStateChange(_state(r'$1', refresh, prev: first)),
        isNull,
      );
    });

    test('参加中のまま created_ts の無い内容で上書きしたら参加し直し', () {
      final stale = _session(_alice, createdTs: 1000, expires: 1200000);
      expect(
        callMemberStateChange(_state(r'$1', _session(_alice), prev: stale)),
        CallPresenceChange.joined,
      );
    });

    test('ミュート・配信フラグ更新の送り直し（created_ts 付き）は出さない', () {
      final first = _session(_alice);
      final updated = {
        ..._session(_alice, createdTs: 1000, expires: 1200000),
        ...const RtcVoiceMemberFlags(
          isMuted: true,
          isDeafened: true,
          isStreaming: true,
        ).toApplicationData(),
      };
      expect(
        callMemberStateChange(_state(r'$1', updated, prev: first)),
        isNull,
      );
    });

    test('退出済みに重ねて {} を送っても出さない', () {
      expect(callMemberStateChange(_state(r'$1', {}, prev: {})), isNull);
      expect(callMemberStateChange(_state(r'$1', {})), isNull);
    });

    test('通話以外のアプリケーションは出さない', () {
      final other = buildSessionMembershipContent(
        userId: _alice,
        deviceId: 'DEV',
        transports: [_transport],
        expires: 600000,
        application: 'io.example.whiteboard',
      );
      expect(callMemberStateChange(_state(r'$1', other)), isNull);
      expect(callMemberStateChange(_state(r'$2', {}, prev: other)), isNull);
    });

    test('解析できない content は出さない', () {
      expect(
        callMemberStateChange(_state(r'$1', {'application': 'm.call'})),
        isNull,
      );
    });
  });

  group('sticky event（m.rtc.member）', () {
    test('参加・送り直し・退出・退出の重複', () {
      final out = computeCallPresenceChanges([
        _sticky(r'$1', _rtcJoin(_alice), ts: 0),
        _sticky(r'$2', _rtcJoin(_alice), ts: 30 * 60 * 1000),
        _sticky(r'$3', _rtcLeave(_alice), ts: 40 * 60 * 1000),
        _sticky(r'$4', _rtcLeave(_alice), ts: 41 * 60 * 1000),
      ]);
      expect(out, {
        r'$1': CallPresenceChange.joined,
        r'$3': CallPresenceChange.left,
      });
    });

    test('sticky の期限が切れたあとの送信は参加し直し', () {
      final out = computeCallPresenceChanges([
        _sticky(r'$1', _rtcJoin(_alice), ts: 0),
        _sticky(r'$2', _rtcJoin(_alice), ts: kStickyDurationMs),
      ]);
      expect(out, {
        r'$1': CallPresenceChange.joined,
        r'$2': CallPresenceChange.joined,
      });
    });

    test('人ごとに別々に数える', () {
      final out = computeCallPresenceChanges([
        _sticky(r'$1', _rtcJoin(_alice), ts: 0),
        _sticky(r'$2', _rtcJoin(_bob), sender: _bob, ts: 1),
        _sticky(r'$3', _rtcLeave(_alice), ts: 2),
        _sticky(r'$4', _rtcJoin(_bob), sender: _bob, ts: 3),
      ]);
      expect(out, {
        r'$1': CallPresenceChange.joined,
        r'$2': CallPresenceChange.joined,
        r'$3': CallPresenceChange.left,
      });
    });
  });

  test('通話メンバーシップ以外のイベントは無視する', () {
    final out = computeCallPresenceChanges([
      const CallMemberEventInfo(
        eventId: r'$m',
        type: 'm.room.message',
        content: {'body': 'hi', 'msgtype': 'm.text'},
        sender: _alice,
        originServerTs: 0,
      ),
      _state(r'$1', _session(_alice)),
    ]);
    expect(out, {r'$1': CallPresenceChange.joined});
  });
}
