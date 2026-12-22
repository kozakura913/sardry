// call_membership.dart / matrix_rtc_session.dart（計算部分）のテスト。
//
// フィクスチャは matrix-js-sdk のテストデータから採取した:
// - spec/unit/matrixrtc/mocks.ts（sessionMembershipTemplate / rtcMembershipTemplate）
// - spec/unit/matrixrtc/CallMembership.spec.ts（membershipTemplate）
// - v34.0.0 spec/unit/matrixrtc/CallMembership.spec.ts（CallMembershipDataLegacy）
//
// matrix-js-sdk は Apache License 2.0。Copyright 2023-2026 The Matrix.org Foundation C.I.C.
// ライセンス全文は LICENSES/Apache-2.0.txt、帰属表示は NOTICE を参照。

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';

/// js-sdk spec/unit/matrixrtc/mocks.ts の sessionMembershipTemplate（user_id はテスト用の付加情報なので除いた）。
Map<String, Object?> sessionMembershipTemplate() => {
  'application': 'm.call',
  'call_id': '',
  'device_id': 'AAAAAAA',
  'scope': 'm.room',
  'focus_active': {'type': 'livekit', 'focus_selection': 'multi_sfu'},
  'foci_preferred': [
    {
      'livekit_service_url': 'https://livekit-jwt.something.io',
      'type': 'livekit',
    },
    {
      'livekit_service_url': 'https://livekit-jwt.something.dev',
      'type': 'livekit',
    },
  ],
};

/// js-sdk CallMembership.spec.ts の SessionMembershipData membershipTemplate。
Map<String, Object?> callMembershipSpecTemplate() => {
  'call_id': '',
  'scope': 'm.room',
  'application': 'm.call',
  'device_id': 'AAAAAAA',
  'focus_active': {'type': 'livekit', 'focus_selection': 'multi_sfu'},
  'foci_preferred': [
    {'type': 'livekit'},
  ],
  'm.call.intent': 'audio',
  'capabilities': ['m.render_audio', 'm.render_video'],
};

/// js-sdk mocks.ts の rtcMembershipTemplate（m.rtc.member）。
Map<String, Object?> rtcMembershipTemplate() => {
  'application': {'type': 'm.call'},
  'member': {
    'id': 'IDIDID',
    'user_id': '@mock:user.example',
    'device_id': 'AAAAAAA',
    'membership': 'join',
  },
  'slot_id': 'm.call#ROOM',
  'transports': {
    'published': [
      {'type': 'livekit', 'url': 'wss://livekit.something.io'},
    ],
    'can_subscribe': ['livekit'],
  },
  'msc4354_sticky_key': 'm.call#',
};

/// js-sdk v34 CallMembership.spec.ts の CallMembershipDataLegacy membershipTemplate。
Map<String, Object?> legacyArrayEntryTemplate() => {
  'call_id': '',
  'scope': 'm.room',
  'application': 'm.call',
  'device_id': 'AAAAAAA',
  'expires': 5000,
  'membershipID': 'bloop',
  'foci_active': [
    {'type': 'livekit'},
  ],
};

/// 実際に Element Call（matrix.org）が送る形（計画書の例 = js-sdk の makeMyMembership の出力）。
Map<String, Object?> elementCallEvent() => {
  'application': 'm.call',
  'call_id': '',
  'scope': 'm.room',
  'device_id': 'ABCDEF',
  'membershipID': '@alice:matrix.org:ABCDEF',
  'created_ts': 1765300000000,
  'expires': 14400000,
  'm.call.intent': 'audio',
  'focus_active': {'type': 'livekit', 'focus_selection': 'multi_sfu'},
  'foci_preferred': [
    {
      'type': 'livekit',
      'livekit_service_url': 'https://livekit-jwt.call.matrix.org',
      'livekit_alias': '!roomid:matrix.org',
    },
  ],
};

List<RtcCallMembership> parseSession(
  Map<String, Object?> content, {
  int ts = 0,
  String sender = '@alice:example.org',
}) => parseRtcMembershipsStrict(
  type: kCallMemberEventType,
  content: content,
  sender: sender,
  originServerTs: ts,
  stateKey: '_${sender}_${content['device_id']}_m.call',
  eventId: r'$eventid',
);

void main() {
  group('SessionMembershipData（org.matrix.msc3401.call.member）', () {
    test('js-sdk のテンプレートを解析できる', () {
      final m = parseSession(sessionMembershipTemplate()).single;
      expect(m.kind, RtcMembershipKind.session);
      expect(m.userId, '@alice:example.org');
      expect(m.deviceId, 'AAAAAAA');
      expect(m.application, 'm.call');
      expect(m.callId, '');
      expect(m.slotId, 'm.call#ROOM');
      expect(m.transports, hasLength(2));
      expect(
        m.transport?.livekitServiceUrl,
        'https://livekit-jwt.something.io',
      );
      expect(m.memberId, '@alice:example.org:AAAAAAA');
      expect(m.backendIdentities, [
        '@alice:example.org:AAAAAAA',
        computeHashedBackendIdentity(
          '@alice:example.org',
          '@alice:example.org:AAAAAAA',
        ),
      ]);
      expect(m.isSticky, isFalse);
    });

    test('Element Call の実イベントを解析できる', () {
      final m = parseSession(
        elementCallEvent(),
        ts: 1765300001234,
        sender: '@alice:matrix.org',
      ).single;
      expect(m.createdTs, 1765300000000);
      expect(m.absoluteExpiryTs, 1765300000000 + 14400000);
      expect(m.callIntent, 'audio');
      expect(m.memberId, '@alice:matrix.org:ABCDEF');
      expect(m.transport?.livekitAlias, '!roomid:matrix.org');
    });

    test('device_id が無いものは拒否する', () {
      final c = sessionMembershipTemplate()..remove('device_id');
      expect(
        () => parseSession(c),
        throwsA(isA<RtcMembershipParseException>()),
      );
      expect(
        parseRtcMemberships(
          type: kCallMemberEventType,
          content: c,
          sender: '@a:b',
          originServerTs: 0,
        ),
        isEmpty,
      );
    });

    test('call_id が無いものは拒否する', () {
      final c = sessionMembershipTemplate()..remove('call_id');
      expect(
        () => parseSession(c),
        throwsA(isA<RtcMembershipParseException>()),
      );
    });

    test('focus_active が無いものは拒否する', () {
      final c = sessionMembershipTemplate()..remove('focus_active');
      expect(
        () => parseSession(c),
        throwsA(isA<RtcMembershipParseException>()),
      );
    });

    test('scope が無くてもよい', () {
      final c = sessionMembershipTemplate()..remove('scope');
      expect(parseSession(c), hasLength(1));
    });

    test('created_ts が無ければイベントの時刻を使う', () {
      expect(
        parseSession(callMembershipSpecTemplate(), ts: 12345).single.createdTs,
        12345,
      );
    });

    test('created_ts があればそれを使う', () {
      final c = callMembershipSpecTemplate()..['created_ts'] = 67890;
      expect(parseSession(c, ts: 12345).single.createdTs, 67890);
    });

    test('foci_preferred が無くてもよい（トランスポートは空）', () {
      final c = sessionMembershipTemplate()..remove('foci_preferred');
      final m = parseSession(c).single;
      expect(m.transports, isEmpty);
      expect(m.transport, isNull);
    });

    test('expires が無ければ 4 時間で失効（DEFAULT_EXPIRE_DURATION）', () {
      const now = 100000000;
      final fresh = parseSession(
        callMembershipSpecTemplate(),
        ts: now - (kDefaultExpireDurationMs - 1),
      ).single;
      expect(fresh.isExpired(now), isFalse);
      final old = parseSession(
        callMembershipSpecTemplate(),
        ts: now - (kDefaultExpireDurationMs + 1),
      ).single;
      expect(old.isExpired(now), isTrue);
    });

    test('expires は created_ts からの相対時間', () {
      final c = sessionMembershipTemplate()
        ..['expires'] = 600000
        ..['created_ts'] = 1000;
      final m = parseSession(c, ts: 999999).single;
      expect(m.absoluteExpiryTs, 601000);
      expect(m.isExpired(600999), isFalse);
      expect(m.isExpired(601000), isTrue);
      expect(m.msUntilExpiry(1000), 600000);
    });

    test('退出（空の content）は何も返さない', () {
      expect(isLeftMembershipContent(const {}), isTrue);
      expect(parseSession(const {}), isEmpty);
    });

    test('トランスポートの選択: m.livekit → livekit → 先頭', () {
      const other = {'type': 'this_is_a_mock_transport'};
      const livekit = {'type': 'livekit', 'url': 'wss://legacy.example.org'};
      const mLivekit = {'type': 'm.livekit', 'url': 'wss://example.org'};
      RtcTransport? pick(List<Map<String, Object?>> t) =>
          parseSession(sessionMembershipTemplate()..['foci_preferred'] = t)
              .single
              .transport;
      expect(pick([other])?.json, other);
      expect(pick([livekit, mLivekit])?.json, mLivekit);
      expect(pick([other, livekit])?.json, livekit);
    });
  });

  group('旧形式（memberships 配列）', () {
    test('要素ごとに解析し、expires / expires_ts で失効を判定する', () {
      final content = {
        'memberships': [
          legacyArrayEntryTemplate(),
          {
            ...legacyArrayEntryTemplate(),
            'device_id': 'BBBBBBB',
            'expires_ts': 6000,
          }..remove('expires'),
          {'device_id': 'broken'},
        ],
      };
      final list = parseRtcMemberships(
        type: kCallMemberEventType,
        content: content,
        sender: '@mock:user.example',
        originServerTs: 1000,
        stateKey: '@mock:user.example',
      );
      expect(list, hasLength(2));
      expect(list[0].kind, RtcMembershipKind.legacyArray);
      expect(list[0].absoluteExpiryTs, 6000); // 1000 + 5000
      expect(list[0].memberId, 'bloop');
      expect(list[1].deviceId, 'BBBBBBB');
      expect(list[1].absoluteExpiryTs, 6000);
      expect(list[0].isExpired(5999), isFalse);
      expect(list[0].isExpired(6000), isTrue);
    });
  });

  group('m.rtc.member', () {
    test('js-sdk のテンプレートを解析できる', () {
      final m = parseRtcMembershipsStrict(
        type: kRtcMemberEventType,
        content: rtcMembershipTemplate(),
        sender: '@mock:user.example',
        originServerTs: 5000,
      ).single;
      expect(m.kind, RtcMembershipKind.rtc);
      expect(m.isSticky, isTrue);
      expect(m.slotId, 'm.call#ROOM');
      expect(m.memberId, 'IDIDID');
      expect(m.deviceId, 'AAAAAAA');
      expect(m.transport?.url, 'wss://livekit.something.io');
      expect(m.absoluteExpiryTs, 5000 + kStickyDurationMs);
    });

    test('member.user_id と sender が違うものは拒否する', () {
      expect(
        () => parseRtcMembershipsStrict(
          type: kRtcMemberEventType,
          content: rtcMembershipTemplate(),
          sender: '@other:user.example',
          originServerTs: 0,
        ),
        throwsA(isA<RtcMembershipParseException>()),
      );
    });

    test('sticky key が無いものは拒否する', () {
      final c = rtcMembershipTemplate()..remove('msc4354_sticky_key');
      expect(
        () => parseRtcMembershipsStrict(
          type: kRtcMemberEventType,
          content: c,
          sender: '@mock:user.example',
          originServerTs: 0,
        ),
        throwsA(isA<RtcMembershipParseException>()),
      );
    });

    test('membership: leave は退出', () {
      final left = buildRtcLeftMembershipContent(memberId: 'IDIDID');
      expect(isLeftMembershipContent(left), isTrue);
      expect(
        parseRtcMemberships(
          type: kRtcMemberEventType,
          content: left,
          sender: '@mock:user.example',
          originServerTs: 0,
        ),
        isEmpty,
      );
    });
  });

  group('送信する content と state_key', () {
    test('state_key は先頭に _ を付ける（MSC3757/3779 以外）', () {
      expect(
        buildCallMemberStateKey(
          userId: '@alice:matrix.org',
          deviceId: 'ABCDEF',
        ),
        '_@alice:matrix.org_ABCDEF_m.call',
      );
      expect(
        buildCallMemberStateKey(
          userId: '@alice:matrix.org',
          deviceId: 'ABCDEF',
          callId: 'ROOM',
          roomVersion: '10',
        ),
        '_@alice:matrix.org_ABCDEF_m.call',
      );
      expect(
        buildCallMemberStateKey(
          userId: '@alice:matrix.org',
          deviceId: 'ABCDEF',
          roomVersion: 'org.matrix.msc3757.10',
        ),
        '@alice:matrix.org_ABCDEF_m.call',
      );
    });

    test('Element Call と同じ形で生成し、往復できる', () {
      final content = buildSessionMembershipContent(
        userId: '@alice:matrix.org',
        deviceId: 'ABCDEF',
        transports: [
          RtcTransport.livekit(
            livekitServiceUrl: 'https://livekit-jwt.call.matrix.org',
            livekitAlias: '!roomid:matrix.org',
          ),
        ],
        expires: 14400000,
        createdTs: 1765300000000,
      );
      // 計画書・js-sdk の makeMyMembership と同じキーと値。
      expect(rtcContentEquals(content, elementCallEvent()), isTrue);
      final m = parseSession(content, sender: '@alice:matrix.org').single;
      expect(m.deviceId, 'ABCDEF');
      expect(m.createdTs, 1765300000000);
      expect(m.slotId, 'm.call#ROOM');
      expect(m.transport, elementCallTransport());
    });

    test('最初の参加では created_ts を省略する', () {
      final content = buildSessionMembershipContent(
        userId: '@a:b',
        deviceId: 'D',
        transports: const [],
        expires: 600000,
      );
      expect(content.containsKey('created_ts'), isFalse);
      expect(content['expires'], 600000);
      expect(content['call_id'], '');
    });

    test('m.livekit は livekit に変換して送る', () {
      final content = buildSessionMembershipContent(
        userId: '@a:b',
        deviceId: 'D',
        transports: [
          RtcTransport({'type': 'm.livekit', 'url': 'wss://x'}),
        ],
        expires: 1,
      );
      expect((content['foci_preferred']! as List).single, {
        'type': 'livekit',
        'url': 'wss://x',
      });
    });

    test('m.rtc.member の生成と往復', () {
      final content = buildRtcMembershipContent(
        userId: '@mock:user.example',
        deviceId: 'AAAAAAA',
        memberId: 'IDIDID',
        transports: [
          RtcTransport({
            'type': 'livekit',
            'url': 'wss://livekit.something.io',
          }),
        ],
      );
      final m = parseRtcMembershipsStrict(
        type: kRtcMemberEventType,
        content: content,
        sender: '@mock:user.example',
        originServerTs: 0,
      ).single;
      expect(m.memberId, 'IDIDID');
      expect(m.transport?.type, 'm.livekit');
      expect(m.callIntent, 'm.audio');
    });
  });

  group('音声・配信状態フラグ', () {
    test('RtcVoiceMemberFlags は true のキーだけを出力し、false は省略する', () {
      expect(const RtcVoiceMemberFlags().toApplicationData(), isEmpty);
      expect(const RtcVoiceMemberFlags(isMuted: true).toApplicationData(), {
        kSardryMutedField: true,
      });
      expect(const RtcVoiceMemberFlags(isDeafened: true).toApplicationData(), {
        kSableDeafenedField: true,
      });
      expect(const RtcVoiceMemberFlags(isStreaming: true).toApplicationData(), {
        kSableScreenSharingField: true,
      });
      expect(
        const RtcVoiceMemberFlags(
          isMuted: true,
          isDeafened: true,
          isStreaming: true,
        ).toApplicationData(),
        {
          kSardryMutedField: true,
          kSableDeafenedField: true,
          kSableScreenSharingField: true,
        },
      );
      expect(kSableScreenSharingField, 'org.sable.screen_sharing');
      expect(kSableDeafenedField, 'org.sable.deafened');
      expect(kSardryMutedField, 'com.tomadoi.app.sardry.muted');
    });

    test('RtcVoiceMemberFlags の等価性', () {
      const a = RtcVoiceMemberFlags(isMuted: true);
      const b = RtcVoiceMemberFlags(isMuted: true);
      const c = RtcVoiceMemberFlags(isMuted: true, isStreaming: true);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
    });

    test('session 形式でフラグを読み書きできる', () {
      const flags = RtcVoiceMemberFlags(
        isMuted: true,
        isDeafened: true,
        isStreaming: true,
      );
      final content = buildSessionMembershipContent(
        userId: '@alice:example.org',
        deviceId: 'AAAAAAA',
        transports: const [],
        expires: 600000,
        applicationData: flags.toApplicationData(),
      );
      expect(content[kSardryMutedField], isTrue);
      expect(content[kSableDeafenedField], isTrue);
      expect(content[kSableScreenSharingField], isTrue);
      final m = parseSession(content).single;
      expect(m.isMuted, isTrue);
      expect(m.isDeafened, isTrue);
      expect(m.isStreaming, isTrue);
    });

    test('session 形式でフラグが無ければ false', () {
      final m = parseSession(sessionMembershipTemplate()).single;
      expect(m.isMuted, isFalse);
      expect(m.isDeafened, isFalse);
      expect(m.isStreaming, isFalse);
    });

    test('m.rtc.member 形式でフラグを読み書きできる', () {
      const flags = RtcVoiceMemberFlags(isMuted: true, isStreaming: true);
      final content = buildRtcMembershipContent(
        userId: '@mock:user.example',
        deviceId: 'AAAAAAA',
        memberId: 'IDIDID',
        transports: [
          RtcTransport({
            'type': 'livekit',
            'url': 'wss://livekit.something.io',
          }),
        ],
        applicationData: flags.toApplicationData(),
      );
      expect(content[kSardryMutedField], isTrue);
      expect(content.containsKey(kSableDeafenedField), isFalse);
      expect(content[kSableScreenSharingField], isTrue);
      final m = parseRtcMembershipsStrict(
        type: kRtcMemberEventType,
        content: content,
        sender: '@mock:user.example',
        originServerTs: 0,
      ).single;
      expect(m.isMuted, isTrue);
      expect(m.isDeafened, isFalse);
      expect(m.isStreaming, isTrue);
    });

    test('旧形式（memberships 配列）でもフラグを読み取れる', () {
      final entry = legacyArrayEntryTemplate()
        ..[kSardryMutedField] = true
        ..[kSableDeafenedField] = true
        ..[kSableScreenSharingField] = true;
      final m = parseRtcMemberships(
        type: kCallMemberEventType,
        content: {
          'memberships': [entry],
        },
        sender: '@mock:user.example',
        originServerTs: 1000,
        stateKey: '@mock:user.example',
      ).single;
      expect(m.isMuted, isTrue);
      expect(m.isDeafened, isTrue);
      expect(m.isStreaming, isTrue);
    });

    test('フラグが変わると RtcCallMembership が非等価になり変更検知される', () {
      final base = {
        ...sessionMembershipTemplate(),
        ...const RtcVoiceMemberFlags().toApplicationData(),
      };
      final muted = {
        ...sessionMembershipTemplate(),
        ...const RtcVoiceMemberFlags(isMuted: true).toApplicationData(),
      };
      final a = parseSession(base, ts: 1000).single;
      final b = parseSession(muted, ts: 1000).single;
      expect(a, isNot(b));
      expect(b.isMuted, isTrue);
    });
  });

  group('computeSessionMemberships', () {
    RtcRawEvent state(
      String sender,
      Map<String, Object?> content, {
      int ts = 1000,
      String? stateKey,
    }) => RtcRawEvent(
      type: kCallMemberEventType,
      content: content,
      sender: sender,
      originServerTs: ts,
      stateKey: stateKey ?? '_${sender}_${content['device_id']}_m.call',
    );

    test('期限切れ・別スロット・未参加者・旧形式を除き、参加順に並べる', () {
      final now = 2000000;
      final list = computeSessionMemberships(
        nowMs: now,
        isJoined: (u) => u != '@gone:x',
        stateEvents: [
          state('@b:x', {
            ...sessionMembershipTemplate(),
            'device_id': 'B',
          }, ts: 1500),
          state('@a:x', {
            ...sessionMembershipTemplate(),
            'device_id': 'A',
          }, ts: 1200),
          state('@old:x', {
            ...sessionMembershipTemplate(),
            'expires': 1000,
          }, ts: 1000),
          state('@other:x', {
            ...sessionMembershipTemplate(),
            'call_id': 'breakout',
          }),
          state('@gone:x', sessionMembershipTemplate()),
          state('@left:x', const {}),
          state('@legacy:x', {
            'memberships': [legacyArrayEntryTemplate()..['expires'] = 99999999],
          }, stateKey: '@legacy:x'),
        ],
      );
      expect(list.map((m) => m.userId), ['@a:x', '@b:x']);
    });

    test('旧形式を含めるオプション', () {
      final list = computeSessionMemberships(
        nowMs: 2000,
        includeLegacyArrayFormat: true,
        stateEvents: [
          state('@legacy:x', {
            'memberships': [legacyArrayEntryTemplate()],
          }, stateKey: '@legacy:x'),
        ],
      );
      expect(list.single.kind, RtcMembershipKind.legacyArray);
    });

    test('同じ sticky key の state event より sticky event を優先する', () {
      final rtc = rtcMembershipTemplate();
      final list = computeSessionMemberships(
        nowMs: 2000,
        stickyEvents: [
          RtcRawEvent(
            type: kRtcMemberEventType,
            content: rtc,
            sender: '@mock:user.example',
            originServerTs: 1000,
          ),
        ],
        stateEvents: [
          state(
            '@mock:user.example',
            sessionMembershipTemplate(),
            stateKey: 'm.call#',
          ),
        ],
      );
      expect(list.single.kind, RtcMembershipKind.rtc);
    });

    test('同じデバイスは 1 件にまとめる', () {
      final list = computeSessionMemberships(
        nowMs: 5000,
        stateEvents: [
          state('@a:x', sessionMembershipTemplate(), ts: 1000, stateKey: 'k1'),
          state('@a:x', sessionMembershipTemplate(), ts: 2000, stateKey: 'k2'),
        ],
      );
      expect(list.single.stateKey, 'k2');
    });

    test('次の失効までの時間', () {
      final list = computeSessionMemberships(
        nowMs: 1000,
        stateEvents: [
          state('@a:x', {...sessionMembershipTemplate(), 'expires': 5000}),
          state('@b:x', {...sessionMembershipTemplate(), 'expires': 3000}),
        ],
      );
      expect(msUntilNextExpiry(list, 1000), 3000);
      expect(msUntilNextExpiry(const [], 1000), isNull);
    });
  });

  group('Multi-SFU・ハッシュ化 Backend Identity', () {
    test('computeHashedBackendIdentity は MSC4195 の既知ベクタと一致する', () {
      // unpaddedBase64(sha256('["@alice:example.org","@alice:example.org:AAAAAAA"]'))
      expect(
        computeHashedBackendIdentity(
          '@alice:example.org',
          '@alice:example.org:AAAAAAA',
        ),
        'G52/ZpBIMuhaKAewRB9INAqDtok4SQObAR5fqKA1ccA',
      );
    });

    test('extractMatrixServerName はポート付きや不正 MXID を正しく扱う', () {
      expect(extractMatrixServerName('@alice:example.org'), 'example.org');
      expect(
        extractMatrixServerName('@alice:example.org:8448'),
        'example.org:8448',
      );
      expect(extractMatrixServerName('alice:example.org'), isNull);
      expect(extractMatrixServerName('@:example.org'), isNull);
      expect(extractMatrixServerName('@alice:'), isNull);
    });

    test('url のみの MSC4195 トランスポートでも hashedBackendIdentity を返す', () {
      final m = parseSession({
        ...sessionMembershipTemplate(),
        'foci_preferred': [
          {
            'type': 'm.livekit',
            'url': 'wss://sfu.remote.example',
            'server_name': 'remote.example',
          },
        ],
      }, sender: '@bob:remote.example').single;
      final expectedHash = computeHashedBackendIdentity(
        '@bob:remote.example',
        '@bob:remote.example:AAAAAAA',
      );
      expect(expectedHash.contains('='), isFalse);
      expect(m.backendIdentities, [expectedHash]);
      expect(m.transport?.serverName, 'remote.example');
      expect(m.transport?.endpointKey, 'url:wss://sfu.remote.example');
    });

    test('endpointKey は末尾のスラッシュを正規化し、空・スラッシュのみは null を返す', () {
      final a = RtcTransport.livekit(
        livekitServiceUrl: 'https://lk.example.org/',
      );
      final b = RtcTransport.livekit(
        livekitServiceUrl: 'https://lk.example.org',
      );
      expect(a.endpointKey, 'service:https://lk.example.org');
      expect(a.endpointKey, b.endpointKey);

      final blankSvc = RtcTransport({
        'type': 'livekit',
        'livekit_service_url': '   ',
      });
      final slashUrl = RtcTransport({'type': 'm.livekit', 'url': '///'});
      expect(blankSvc.endpointKey, isNull);
      expect(blankSvc.endpointKeys, isEmpty);
      expect(slashUrl.endpointKey, isNull);
      expect(livekitUrlEndpointKey('   '), isNull);
      expect(livekitUrlEndpointKey('///'), isNull);
      expect(
        livekitUrlEndpointKey('wss://sfu.example.org/'),
        'url:wss://sfu.example.org',
      );
    });

    test('selectSubscriberTransports は別 SFU の他参加者だけを重複なく返す', () {
      RtcCallMembership makeMember(
        String user,
        String device,
        List<Map<String, Object?>> transports,
      ) => parseSession({
        ...sessionMembershipTemplate(),
        'device_id': device,
        'membershipID': '$user:$device',
        'foci_preferred': transports,
      }, sender: user).single;

      final own = makeMember('@me:local.example', 'MYDEV', [
        {'type': 'livekit', 'livekit_service_url': 'https://lk.local.example'},
      ]);
      final sameServerService = makeMember('@friend1:local.example', 'DEV1', [
        {'type': 'livekit', 'livekit_service_url': 'https://lk.local.example/'},
      ]);
      // 同一 SFU を m.livekit(url) 表現で広告する同サーバークライアントも除外される。
      final sameServerUrl = makeMember('@friend2:local.example', 'DEV1B', [
        {'type': 'm.livekit', 'url': 'wss://sfu.local.example/'},
      ]);
      final fed1 = makeMember('@alice:matrix.org', 'DEV2', [
        {
          'type': 'livekit',
          'livekit_service_url': 'https://livekit-jwt.call.matrix.org',
        },
      ]);
      final fed2 = makeMember('@bob:matrix.org', 'DEV3', [
        {
          'type': 'livekit',
          'livekit_service_url': 'https://livekit-jwt.call.matrix.org/',
        },
      ]);
      // 同一リモート SFU に 2 人おり、2 人目だけが明示的 server_name と代替トランスポートを持つ。
      final fedCsApi1 = makeMember('@carol:other.example', 'DEV4', [
        {'type': 'm.livekit', 'url': 'wss://sfu.other.example/'},
      ]);
      final fedCsApi2 = makeMember('@carol2:other.example', 'DEV4B', [
        {
          'type': 'm.livekit',
          'url': 'wss://sfu.other.example',
          'server_name': 'explicit.other.example',
        },
        {'type': 'livekit', 'livekit_service_url': 'https://jwt.other.example'},
      ]);

      final subs = selectSubscriberTransports(
        memberships: [
          own,
          sameServerService,
          sameServerUrl,
          fed1,
          fed2,
          fedCsApi1,
          fedCsApi2,
        ],
        ownUserId: '@me:local.example',
        ownDeviceId: 'MYDEV',
        ownTransportKeys: {
          ...own.transport!.endpointKeys,
          livekitUrlEndpointKey('wss://sfu.local.example')!,
        },
      );

      expect(
        subs.keys,
        unorderedEquals([
          'service:https://livekit-jwt.call.matrix.org',
          'url:wss://sfu.other.example',
        ]),
      );
      expect(
        subs['service:https://livekit-jwt.call.matrix.org']
            ?.transports
            .first
            .livekitServiceUrl,
        'https://livekit-jwt.call.matrix.org',
      );
      expect(
        subs['url:wss://sfu.other.example']?.ownerServerName,
        'explicit.other.example',
      );
      expect(
        subs['url:wss://sfu.other.example']?.transports.any(
          (t) => t.livekitServiceUrl == 'https://jwt.other.example',
        ),
        isTrue,
      );
    });
  });
}

RtcTransport elementCallTransport() => RtcTransport({
  'type': 'livekit',
  'livekit_service_url': 'https://livekit-jwt.call.matrix.org',
  'livekit_alias': '!roomid:matrix.org',
});
