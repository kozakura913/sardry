// 統合テストと画面確認用の、メモリ上の簡易ホームサーバー。
//
// http の MockClient で SDK が使うエンドポイントに最小限の応答を返し、
// /sync ではデザイン案（docs/design/implementation_plan.svg）と同じデモデータを返す。

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const demoServer = 'demo.local';
const me = '@ast:$demoServer';

String _u(String local) => '@$local:$demoServer';

const spaceId = '!team:$demoServer';
const hobbySpaceId = '!hobby:$demoServer';
const ossSpaceId = '!oss:$demoServer';
const generalId = '!general:$demoServer';
const devlogId = '!devlog:$demoServer';
const chatId = '!chat:$demoServer';
const workCallId = '!workcall:$demoServer';
const breakRoomId = '!break:$demoServer';
const dmAliceId = '!dm-alice:$demoServer';

/// 送信されたイベント（テストで確認する）。
final sentEvents =
    <({String roomId, String type, Map<String, Object?> content})>[];

class DemoServer {
  DemoServer() {
    client = MockClient(_handle);
  }

  late final http.Client client;
  int _seq = 0;
  int _uploadedOtks = 0;
  bool _initialSent = false;
  final _pending = <Map<String, Object?>>[];
  Completer<void>? _wake;

  /// 次の /sync で返すタイムラインイベントを追加する。
  void pushTimeline(String roomId, Map<String, Object?> event) {
    _pending.add({'roomId': roomId, 'event': event});
    _wake?.complete();
    _wake = null;
  }

  Future<http.Response> _handle(http.Request req) async {
    final path = req.url.path;
    http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    if (path.endsWith('/versions')) {
      return json({
        'versions': ['v1.1', 'v1.5', 'v1.11', 'v1.12'],
        'unstable_features': {'org.matrix.msc4140': false},
      });
    }
    if (path.endsWith('/login') && req.method == 'GET') {
      return json({
        'flows': [
          {'type': 'm.login.password'},
        ],
      });
    }
    if (path.endsWith('/sync')) {
      if (!_initialSent) {
        _initialSent = true;
        return json(_initialSync());
      }
      if (_pending.isEmpty) {
        _wake = Completer<void>();
        await Future.any([
          _wake!.future,
          Future<void>.delayed(const Duration(seconds: 5)),
        ]);
      }
      final join = <String, Object?>{};
      for (final p in List.of(_pending)) {
        final room = join.putIfAbsent(
          p['roomId']! as String,
          () => {
            'timeline': {'events': <Object?>[], 'limited': false},
          },
        ) as Map<String, Object?>;
        ((room['timeline']! as Map)['events']! as List).add(p['event']);
      }
      _pending.clear();
      return json({
        'next_batch': 's${++_seq}',
        'rooms': {'join': join},
      });
    }
    if (path.contains('/filter')) return json({'filter_id': '1'});
    if (path.contains('/send/') ||
        (path.contains('/state/') && req.method == 'PUT')) {
      final parts = path.split('/');
      final i = parts.indexOf(path.contains('/send/') ? 'send' : 'state');
      final roomId = Uri.decodeComponent(parts[i - 1]);
      final type = Uri.decodeComponent(parts[i + 1]);
      final content = (jsonDecode(req.body) as Map).cast<String, Object?>();
      sentEvents.add((roomId: roomId, type: type, content: content));
      final eventId = '\$sent${++_seq}';
      if (path.contains('/send/')) {
        pushTimeline(roomId, {
          'type': type,
          'event_id': eventId,
          'sender': me,
          'origin_server_ts': DateTime.now().millisecondsSinceEpoch,
          'content': content,
          'unsigned': {'transaction_id': Uri.decodeComponent(parts.last)},
        });
      }
      return json({'event_id': eventId});
    }
    if (path.contains('/keys/query')) {
      return json({'device_keys': <String, Object?>{}});
    }
    if (path.contains('/keys/upload')) {
      final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
      final otks = (body['one_time_keys'] as Map?)?.length ?? 0;
      _uploadedOtks += otks;
      return json({
        'one_time_key_counts': {'signed_curve25519': _uploadedOtks},
      });
    }
    if (path.contains('/pushrules')) {
      return json({'global': <String, Object?>{}});
    }
    if (path.contains('/profile/')) {
      final id = Uri.decodeComponent(
        path.split('/profile/').last.split('/').first,
      );
      return json({'displayname': _names[id] ?? id});
    }
    if (path.contains('/members')) {
      return json({'chunk': _memberEvents(generalId)});
    }
    if (path.contains('/hierarchy')) return json({'rooms': <Object?>[]});
    if (path.contains('/messages')) {
      return json({'chunk': <Object?>[], 'start': 't0'});
    }
    if (path.contains('/relations/')) return json({'chunk': _threadReplies()});
    if (path.contains('/read_markers') ||
        path.contains('/receipt/') ||
        path.contains('/typing/')) {
      return json(<String, Object?>{});
    }
    return json(<String, Object?>{});
  }
}

const _names = {
  me: 'ast',
  '@alice:demo.local': 'Alice',
  '@bob:demo.local': 'Bob',
  '@charlie:demo.local': 'Charlie',
  '@dave:demo.local': 'Dave',
  '@eve:demo.local': 'Eve',
};

int _ts(Duration ago) => DateTime.now().subtract(ago).millisecondsSinceEpoch;

int _evt = 0;
Map<String, Object?> _state(
  String type,
  Map<String, Object?> content, {
  String stateKey = '',
  String sender = me,
}) => {
  'type': type,
  'state_key': stateKey,
  'content': content,
  'sender': sender,
  'event_id': '\$state${_evt++}',
  'origin_server_ts': _ts(const Duration(days: 3)),
};

List<Map<String, Object?>> _memberEvents(String roomId) => [
  for (final id in _names.keys)
    _state(
      'm.room.member',
      {'membership': 'join', 'displayname': _names[id]},
      stateKey: id,
      sender: id,
    ),
];

Map<String, Object?> _msg(
  String id,
  String sender,
  String body,
  Duration ago, {
  Map<String, Object?> extra = const {},
}) => {
  'type': 'm.room.message',
  'event_id': id,
  'sender': sender,
  'origin_server_ts': _ts(ago),
  'content': {'msgtype': 'm.text', 'body': body, ...extra},
};

Map<String, Object?> _reaction(
  String target,
  String key,
  String sender,
  Duration ago,
) => {
  'type': 'm.reaction',
  'event_id': '\$r${_evt++}',
  'sender': sender,
  'origin_server_ts': _ts(ago),
  'content': {
    'm.relates_to': {
      'rel_type': 'm.annotation',
      'event_id': target,
      'key': key,
    },
  },
};

List<Map<String, Object?>> _threadReplies() => [
  for (final (i, (who, text)) in [
    (_u('alice'), '参加者が退出したときに鍵をローテーションする、で良さそう'),
    (_u('bob'), 'Element Call と同じく 10 個までラチェットする想定？'),
    (_u('charlie'), 'そうです。to-device で io.element.call.encryption_keys を配ります'),
    (me, '了解、Phase 4b で実装します'),
  ].indexed)
    {
      'type': 'm.room.message',
      'event_id': '\$thread$i',
      'sender': who,
      'origin_server_ts': _ts(Duration(minutes: 6 - i)),
      'content': {
        'msgtype': 'm.text',
        'body': text,
        'm.relates_to': {
          'rel_type': 'm.thread',
          'event_id': r'$charlie1',
          'is_falling_back': true,
        },
      },
    },
];

Map<String, Object?> _callMember(String user, String device, String roomId) =>
    _state(
      'org.matrix.msc3401.call.member',
      {
        'application': 'm.call',
        'call_id': '',
        'scope': 'm.room',
        'device_id': device,
        'created_ts': _ts(const Duration(minutes: 20)),
        'expires': 4 * 60 * 60 * 1000,
        'focus_active': {
          'type': 'livekit',
          'focus_selection': 'oldest_membership',
        },
        'foci_preferred': [
          {
            'type': 'livekit',
            'livekit_service_url': 'https://livekit-jwt.call.matrix.org',
            'livekit_alias': roomId,
          },
        ],
        'm.call.intent': 'audio',
      },
      stateKey: '_${user}_${device}_m.call',
      sender: user,
    )..['origin_server_ts'] = _ts(const Duration(minutes: 20));

Map<String, Object?> _channel(
  String id,
  String name, {
  String? type,
  String topic = '',
  bool encrypted = false,
  List<Map<String, Object?>> timeline = const [],
  List<Map<String, Object?>> extraState = const [],
  int unread = 0,
  int highlight = 0,
  String parent = spaceId,
}) => {
  'state': {
    'events': [
      _state('m.room.create', {
        'creator': me,
        'room_version': '10',
        'type': ?type,
      }),
      _state('m.room.name', {'name': name}),
      if (topic.isNotEmpty) _state('m.room.topic', {'topic': topic}),
      if (encrypted)
        _state('m.room.encryption', {'algorithm': 'm.megolm.v1.aes-sha2'}),
      _state('m.room.power_levels', {
        'users': {me: 100, _u('alice'): 50},
        'events': {'org.matrix.msc3401.call.member': 0},
      }),
      _state('m.space.parent', {
        'via': [demoServer],
        'canonical': true,
      }, stateKey: parent),
      ..._memberEvents(id),
      ...extraState,
    ],
  },
  'timeline': {'events': timeline, 'limited': false, 'prev_batch': 'p0'},
  'unread_notifications': {
    'notification_count': unread,
    'highlight_count': highlight,
  },
  'summary': {'m.joined_member_count': _names.length},
};

Map<String, Object?> _space(
  String id,
  String name,
  List<(String, String)> children,
) => {
  'state': {
    'events': [
      _state('m.room.create', {
        'creator': me,
        'room_version': '10',
        'type': 'm.space',
      }),
      _state('m.room.name', {'name': name}),
      for (final (child, order) in children)
        _state('m.space.child', {
          'via': [demoServer],
          'order': order,
        }, stateKey: child),
      ..._memberEvents(id),
    ],
  },
  'timeline': {'events': <Object?>[], 'limited': false},
};

Map<String, Object?> _initialSync() => {
  'next_batch': 's0',
  'account_data': {
    'events': [
      {
        'type': 'm.direct',
        'content': {
          _u('alice'): [dmAliceId],
        },
      },
    ],
  },
  'rooms': {
    'join': {
      spaceId: _space(spaceId, '開発チーム', [
        (generalId, 'a'),
        (devlogId, 'b'),
        (chatId, 'c'),
        (workCallId, 'd'),
        (breakRoomId, 'e'),
      ]),
      hobbySpaceId: _space(hobbySpaceId, '趣味', []),
      ossSpaceId: _space(ossSpaceId, 'OSS', []),
      generalId: _channel(
        generalId,
        '一般',
        topic: 'プロジェクト連絡・設計相談',
        encrypted: true,
        timeline: [
          _msg(
            r'$alice1',
            _u('alice'),
            'MatrixRTC の LiveKit 接続テスト完了しました！Element Web と音声通話できてます。\nサイドバーに未参加ルームの参加者もリアルタイムに出るの最高ですね。',
            const Duration(minutes: 5),
          ),
          _reaction(r'$alice1', '✨', _u('bob'), const Duration(minutes: 4)),
          _reaction(r'$alice1', '✨', _u('charlie'), const Duration(minutes: 4)),
          _reaction(r'$alice1', '✨', me, const Duration(minutes: 4)),
          _reaction(r'$alice1', '❤️', _u('bob'), const Duration(minutes: 4)),
          _reaction(r'$alice1', '❤️', _u('dave'), const Duration(minutes: 4)),
          _reaction(r'$alice1', '⭐', _u('eve'), const Duration(minutes: 4)),
          _msg(
            r'$bob1',
            _u('bob'),
            'Android 側でもバックグラウンド通話を確認したよ。**FGS** で維持できてる。',
            const Duration(minutes: 3),
            extra: {
              'm.relates_to': {
                'm.in_reply_to': {'event_id': r'$alice1'},
              },
            },
          ),
          _msg(
            r'$bob2',
            _u('bob'),
            'スクショは後で貼っておくね。',
            const Duration(minutes: 3),
          ),
          _msg(
            r'$charlie1',
            _u('charlie'),
            '音声 E2EE の鍵ローテーション仕様についてスレッドにまとめました。',
            const Duration(minutes: 2),
          ),
          ..._threadReplies(),
        ],
      ),
      devlogId: _channel(
        devlogId,
        '開発ログ',
        unread: 3,
        highlight: 3,
        timeline: [
          _msg(
            r'$log1',
            _u('alice'),
            '@ast ビルドが通りました',
            const Duration(minutes: 30),
          ),
        ],
      ),
      chatId: _channel(chatId, '雑談'),
      workCallId: _channel(
        workCallId,
        '作業通話',
        type: 'org.matrix.msc3417.call',
        encrypted: true,
        extraState: [
          _callMember(_u('alice'), 'ALICEDEV', workCallId),
          _callMember(_u('bob'), 'BOBDEV', workCallId),
          _callMember(_u('charlie'), 'CHARLIEDEV', workCallId),
        ],
      ),
      breakRoomId: _channel(
        breakRoomId,
        '休憩室',
        type: 'org.matrix.msc3417.call',
        extraState: [_callMember(_u('dave'), 'DAVEDEV', breakRoomId)],
      ),
      dmAliceId: _channel(
        dmAliceId,
        'Alice',
        parent: '',
        unread: 2,
        timeline: [
          _msg(
            r'$dm1',
            _u('alice'),
            '通話のテスト、今夜できますか？',
            const Duration(hours: 1),
          ),
        ],
      ),
    },
  },
};

/// デモサーバーにつながったログイン済みの Client を作る。
Future<(Client, DemoServer)> createDemoClient() async {
  sqfliteFfiInit();
  final server = DemoServer();
  final db = await MatrixSdkDatabase.init(
    'demo_${DateTime.now().microsecondsSinceEpoch}',
    database: await databaseFactoryFfi.openDatabase(
      ':memory:',
      options: OpenDatabaseOptions(singleInstance: false),
    ),
    sqfliteFactory: databaseFactoryFfi,
  );
  final client = Client(
    'Sardry Demo',
    httpClient: server.client,
    database: db,
    importantStateEvents: {
      'org.matrix.msc3401.call.member',
      'm.rtc.member',
      'm.room.topic',
      'm.room.power_levels',
    },
  );
  await client.checkHomeserver(
    Uri.parse('https://$demoServer'),
    checkWellKnown: false,
  );
  await client.init(
    newToken: 'demo-token',
    newUserID: const UserId(me),
    newHomeserver: client.homeserver,
    newDeviceName: 'Demo',
    newDeviceID: const DeviceId('DEMODEVICE'),
    waitForFirstSync: true,
  );
  return (client, server);
}
