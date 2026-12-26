// 通知からの起動（終了状態から通知をタップした場合）とルーム解決のテスト。

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/platform/notification_settings.dart';
import 'package:sardry/platform/notifications.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _FakeDb extends Fake implements DatabaseApi {}

class _FakeInitializationSettings extends Fake
    implements InitializationSettings {}

class _MockPlugin extends Mock implements FlutterLocalNotificationsPlugin {
  final calls = <String>[];
  bool? initializeResult = true;
  Object? initializeError;
  Object? launchDetailsError;
  NotificationAppLaunchDetails? launchDetails;
  Completer<NotificationAppLaunchDetails?>? launchCompleter;
  NotificationResponse? responseDuringInitialize;
  DidReceiveNotificationResponseCallback? onResponse;
}

_MockPlugin _fakePlugin() {
  final plugin = _MockPlugin();
  when(
    () => plugin.initialize(
      settings: any(named: 'settings'),
      onDidReceiveNotificationResponse: any(
        named: 'onDidReceiveNotificationResponse',
      ),
    ),
  ).thenAnswer((invocation) async {
    plugin.calls.add('initialize');
    final callback =
        invocation.namedArguments[#onDidReceiveNotificationResponse]
            as DidReceiveNotificationResponseCallback?;
    plugin.onResponse = callback;
    final duringInitialize = plugin.responseDuringInitialize;
    if (duringInitialize != null) callback?.call(duringInitialize);
    final error = plugin.initializeError;
    if (error != null) throw error;
    return plugin.initializeResult;
  });
  when(() => plugin.getNotificationAppLaunchDetails()).thenAnswer((_) async {
    plugin.calls.add('getNotificationAppLaunchDetails');
    final error = plugin.launchDetailsError;
    if (error != null) throw error;
    final completer = plugin.launchCompleter;
    if (completer != null) return completer.future;
    return plugin.launchDetails;
  });
  return plugin;
}

NotificationResponse _response(String? payload) => NotificationResponse(
  notificationResponseType: NotificationResponseType.selectedNotification,
  payload: payload,
);

NotificationAppLaunchDetails _launch(String? payload) =>
    NotificationAppLaunchDetails(
      true,
      notificationResponse: _response(payload),
    );

_MockRoom _joinedRoom() {
  final room = _MockRoom();
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(false);
  return room;
}

NotificationService _createService({
  required Client client,
  required FlutterLocalNotificationsPlugin plugin,
  required List<String> opened,
  bool? supportsLaunchDetails,
  bool? dedupeLaunchResponse,
  Duration? launchEchoTimeout,
}) {
  final service = NotificationService(
    client: client,
    settings: () => const NotificationSettings(),
    isRoomVisible: (_) => false,
    onOpenRoom: opened.add,
    plugin: plugin,
    supportsLaunchDetails: supportsLaunchDetails ?? true,
    dedupeLaunchResponse: dedupeLaunchResponse ?? false,
    launchEchoTimeout: launchEchoTimeout,
  );
  addTearDown(service.dispose);
  return service;
}

Client _testClient() => Client('test_notifications', database: _FakeDb());

void main() {
  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue(_FakeInitializationSettings());
    registerFallbackValue((NotificationResponse _) {});
  });

  group('通知設定', () {
    bool check(
      NotificationSettings s, {
      bool self = false,
      bool dm = false,
      bool highlight = false,
      bool visible = false,
    }) => shouldNotify(
      settings: s,
      fromSelf: self,
      isDirect: dm,
      isHighlight: highlight,
      roomIsOpenAndFocused: visible,
    );

    test('既定: DM とメンションだけ通知する', () {
      const s = NotificationSettings();
      expect(check(s, dm: true), isTrue);
      expect(check(s, highlight: true), isTrue);
      expect(check(s), isFalse);
    });

    test('自分の発言・表示中のルーム・無効時は通知しない', () {
      const s = NotificationSettings();
      expect(check(s, dm: true, self: true), isFalse);
      expect(check(s, dm: true, visible: true), isFalse);
      expect(
        check(const NotificationSettings(enabled: false), dm: true),
        isFalse,
      );
    });

    test('すべて通知する設定ではグループの発言も通知する', () {
      expect(
        check(const NotificationSettings(mentionsAndDmsOnly: false)),
        isTrue,
      );
    });

    test('設定は JSON で往復できる', () {
      const s = NotificationSettings(
        enabled: false,
        mentionsAndDmsOnly: false,
        playSound: false,
        closeToTray: false,
      );
      final r = NotificationSettings.fromJson(s.toJson());
      expect(
        [r.enabled, r.mentionsAndDmsOnly, r.playSound, r.closeToTray],
        [false, false, false, false],
      );
      expect(NotificationSettings.fromJson(const {}).enabled, isTrue);
    });
  });

  group('notificationLaunchRoomId', () {
    test('起動通知でなければ null', () {
      expect(notificationLaunchRoomId(null), isNull);
      expect(
        notificationLaunchRoomId(
          NotificationAppLaunchDetails(
            false,
            notificationResponse: _response('!room:example.org'),
          ),
        ),
        isNull,
      );
    });

    test('payload が空・なしなら null', () {
      expect(
        notificationLaunchRoomId(const NotificationAppLaunchDetails(true)),
        isNull,
      );
      expect(notificationLaunchRoomId(_launch(null)), isNull);
      expect(notificationLaunchRoomId(_launch('')), isNull);
    });

    test('起動通知の payload（ルーム ID）を返す', () {
      expect(
        notificationLaunchRoomId(_launch('!room:example.org')),
        '!room:example.org',
      );
    });
  });

  group('NotificationService の起動通知', () {
    test('initialize の後に起動通知の payload を onOpenRoom へ渡す', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();

      expect(opened, ['!room:example.org']);
      expect(plugin.calls, ['initialize', 'getNotificationAppLaunchDetails']);
    });

    test('initialize に失敗したら起動通知を読まない', () async {
      final plugin = _fakePlugin()
        ..initializeResult = false
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();

      expect(opened, isEmpty);
      expect(plugin.calls, ['initialize']);
    });

    test('未対応プラットフォームでは getNotificationAppLaunchDetails を呼ばない', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
        supportsLaunchDetails: false,
      );

      await service.start();

      expect(opened, isEmpty);
      expect(plugin.calls, ['initialize']);
    });

    test('起動通知の取得に失敗しても start は完了し、通知タップは動く', () async {
      final plugin = _fakePlugin()
        ..launchDetailsError = StateError('launch details unavailable');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();
      expect(opened, isEmpty);

      plugin.onResponse?.call(_response('!tap:example.org'));
      expect(opened, ['!tap:example.org']);
    });

    test('通知タップの payload が空・なしなら開かない', () async {
      final plugin = _fakePlugin();
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();
      plugin.onResponse?.call(_response(null));
      plugin.onResponse?.call(_response(''));
      plugin.onResponse?.call(_response('!room:example.org'));

      expect(opened, ['!room:example.org']);
    });

    test('起動通知と応答コールバックの重複は 1 回だけ開く（Windows）', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
        dedupeLaunchResponse: true,
      );

      await service.start();
      expect(opened, ['!room:example.org']);

      // Windows は起動通知を launch details と応答コールバックの両方で返す。
      plugin.onResponse?.call(_response('!room:example.org'));
      expect(opened, ['!room:example.org']);

      // 重複を 1 回捨てた後は、通常の通知タップを処理する。
      plugin.onResponse?.call(_response('!other:example.org'));
      expect(opened, ['!room:example.org', '!other:example.org']);
    });

    test('Windows で起動通知のエコーが来なくても猶予時間後に同じルームを開ける', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
        dedupeLaunchResponse: true,
        launchEchoTimeout: const Duration(milliseconds: 20),
      );

      await service.start();
      expect(opened, ['!room:example.org']);

      // エコーが来ないまま猶予時間を過ぎたら、以降のタップは通常どおり開く。
      await Future<void>.delayed(const Duration(milliseconds: 40));
      plugin.onResponse?.call(_response('!room:example.org'));
      expect(opened, ['!room:example.org', '!room:example.org']);
    });

    test('Windows で別ルームの応答が先に来ても遅れて届いた起動通知のエコーを開き直さない', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
        dedupeLaunchResponse: true,
      );

      await service.start();
      expect(opened, ['!room:example.org']);

      plugin.onResponse?.call(_response('!other:example.org'));
      expect(opened, ['!room:example.org', '!other:example.org']);

      // 遅れて届いた起動ルームのエコーは重複として捨てる。
      plugin.onResponse?.call(_response('!room:example.org'));
      expect(opened, ['!room:example.org', '!other:example.org']);
    });

    test('起動処理中に応答コールバックが先に来たら起動通知の重複を無視する', () async {
      final plugin = _fakePlugin()
        ..responseDuringInitialize = _response('!room:example.org')
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();

      expect(opened, ['!room:example.org']);
      expect(plugin.calls, ['initialize', 'getNotificationAppLaunchDetails']);
    });
  });

  group('resolveNotificationRoom', () {
    test('未ログインなら null を返しルームを探さない', () async {
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(false);

      expect(
        await resolveNotificationRoom(client, '!room:example.org'),
        isNull,
      );
      verifyNever(() => client.getRoomById(any()));
    });

    test('roomId が空なら null', () async {
      final client = _MockClient();

      expect(await resolveNotificationRoom(client, ''), isNull);
      verifyNever(() => client.getRoomById(any()));
    });

    test('起動直後はルーム一覧の読み込み完了を待ってからルームを返す', () async {
      final client = _MockClient();
      final room = _joinedRoom();
      final loading = Completer<void>();
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading).thenAnswer((_) => loading.future);
      when(() => client.getRoomById(any())).thenReturn(room);

      final future = resolveNotificationRoom(client, '!room:example.org');
      var completed = false;
      unawaited(future.then((_) => completed = true));
      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);
      verifyNever(() => client.getRoomById(any()));

      loading.complete();
      expect(await future, same(room));
    });

    test('ルーム一覧の読み込みに失敗したら null', () async {
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading)
          .thenAnswer((_) => Future<void>.error(Exception('load failed')));

      expect(
        await resolveNotificationRoom(client, '!room:example.org'),
        isNull,
      );
      verifyNever(() => client.getRoomById(any()));
    });

    test('存在しない・退出済み・招待中・スペースのルームは null', () async {
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading).thenAnswer((_) => null);

      when(() => client.getRoomById(any())).thenReturn(null);
      expect(
        await resolveNotificationRoom(client, '!gone:example.org'),
        isNull,
      );

      final invited = _MockRoom();
      when(() => invited.membership).thenReturn(Membership.invite);
      when(() => invited.isSpace).thenReturn(false);
      when(() => client.getRoomById(any())).thenReturn(invited);
      expect(
        await resolveNotificationRoom(client, '!invite:example.org'),
        isNull,
      );

      final left = _MockRoom();
      when(() => left.membership).thenReturn(Membership.leave);
      when(() => left.isSpace).thenReturn(false);
      when(() => client.getRoomById(any())).thenReturn(left);
      expect(
        await resolveNotificationRoom(client, '!left:example.org'),
        isNull,
      );

      final space = _MockRoom();
      when(() => space.membership).thenReturn(Membership.join);
      when(() => space.isSpace).thenReturn(true);
      when(() => client.getRoomById(any())).thenReturn(space);
      expect(
        await resolveNotificationRoom(client, '!space:example.org'),
        isNull,
      );
    });
  });
}
