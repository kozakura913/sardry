// 起動時に前回開いていた場所を復元する機能のテスト。

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/nav_restore.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/core/app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

/// `setValue` だけを遅延させ、直列化がなければ clear のあとに保存が復活する
/// 状態を作る。
class _DelayedPreferencesStore extends InMemorySharedPreferencesStore {
  _DelayedPreferencesStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return super.setValue(valueType, key, value);
  }
}

_MockRoom _room(
  String id, {
  required bool isSpace,
  Membership membership = Membership.join,
  bool voice = false,
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(membership);
  when(() => room.isSpace).thenReturn(isSpace);
  if (voice) {
    final event = _MockStrippedStateEvent();
    when(() => event.content).thenReturn({'type': AppConfig.voiceRoomType});
    when(() => room.getState(EventTypes.RoomCreate)).thenReturn(event);
  }
  return room;
}

_MockClient _clientWith(List<Room> rooms) {
  final client = _MockClient();
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    for (final room in rooms) {
      if (room.id == id) return room;
    }
    return null;
  });
  return client;
}

void main() {
  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('NavLocation', () {
    test('JSON へ往復できる', () {
      const location = NavLocation(
        spaceId: '!space:example.org',
        roomId: '!room:example.org',
        mainView: MainView.voice,
      );

      expect(NavLocation.fromJson(location.toJson()), location);
    });

    test('ホームは isEmpty で、往復しても null のまま', () {
      const location = NavLocation();

      expect(location.isEmpty, isTrue);
      expect(NavLocation.fromJson(location.toJson()), location);
      expect(const NavLocation(roomId: '!room:example.org').isEmpty, isFalse);
      expect(const NavLocation(spaceId: '!space:example.org').isEmpty, isFalse);
    });

    test('型が不正な値は null / chat にフォールバックする', () {
      final location = NavLocation.fromJson({
        'spaceId': 1,
        'roomId': ['!room:example.org'],
        'mainView': 42,
      });

      expect(location.spaceId, isNull);
      expect(location.roomId, isNull);
      expect(location.mainView, MainView.chat);
    });

    test('空文字は null として扱う', () {
      final location = NavLocation.fromJson({
        'spaceId': '',
        'roomId': '',
        'mainView': 'voice',
      });

      expect(location.spaceId, isNull);
      expect(location.roomId, isNull);
      expect(location.mainView, MainView.voice);
    });

    test('未知の mainView は chat として扱う', () {
      final location = NavLocation.fromJson({'mainView': 'unknown'});

      expect(location.mainView, MainView.chat);
    });
  });

  group('NavLocationStore', () {
    test('保存していなければ null', () async {
      expect(await NavLocationStore().load(), isNull);
    });

    test('save → load → clear できる', () async {
      final store = NavLocationStore();
      const location = NavLocation(
        spaceId: '!space:example.org',
        roomId: '!room:example.org',
        mainView: MainView.voice,
      );

      await store.save(location);
      expect(await store.load(), location);

      await store.clear();
      expect(await store.load(), isNull);
    });

    test('壊れた JSON は null を返し例外を投げない', () async {
      SharedPreferences.setMockInitialValues({'nav_location.v1': '{not json'});

      expect(await NavLocationStore().load(), isNull);
    });

    test('JSON オブジェクト以外は null を返す', () async {
      SharedPreferences.setMockInitialValues({
        'nav_location.v1': jsonEncode(['!room:example.org']),
      });

      expect(await NavLocationStore().load(), isNull);
    });

    test('save を続けて呼ぶと最後の値が残る', () async {
      final store = NavLocationStore();

      final first = store.save(const NavLocation(roomId: '!first:example.org'));
      final second = store.save(
        const NavLocation(roomId: '!second:example.org'),
      );
      await store.idle;

      await first;
      await second;
      expect(
        await store.load(),
        const NavLocation(roomId: '!second:example.org'),
      );
    });

    test('save の完了前に clear が呼ばれても、後から保存が復活しない', () async {
      final original = SharedPreferencesStorePlatform.instance;
      final platform = _DelayedPreferencesStore();
      SharedPreferencesStorePlatform.instance = platform;
      SharedPreferences.resetStatic();
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = original;
        SharedPreferences.resetStatic();
      });

      final store = NavLocationStore();
      // ログアウト時と同じく、save を待たずに clear を呼ぶ。
      final save = store.save(const NavLocation(roomId: '!room:example.org'));
      final clear = store.clear();
      await Future.wait([save, clear]);
      await store.idle;

      // SharedPreferences のキャッシュではなく、実際の保存先を確認する。
      expect(
        await platform.getAll(),
        isNot(contains('flutter.nav_location.v1')),
      );
    });
  });

  group('NavController の保存', () {
    late ProviderContainer container;
    late NavLocationStore store;

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
      store = container.read(navLocationStoreProvider);
    });

    test('openRoom / selectSpace / setMainView が保存される', () async {
      final nav = container.read(navProvider.notifier);

      nav.openRoom('!room:example.org', spaceId: '!space:example.org');
      await store.idle;
      expect(
        await store.load(),
        const NavLocation(
          spaceId: '!space:example.org',
          roomId: '!room:example.org',
        ),
      );

      nav.selectSpace('!other:example.org');
      await store.idle;
      expect(
        await store.load(),
        const NavLocation(spaceId: '!other:example.org'),
      );

      nav.openRoom('!room:example.org', spaceId: '!space:example.org');
      nav.setMainView(MainView.voice);
      await store.idle;
      expect(
        await store.load(),
        const NavLocation(
          spaceId: '!space:example.org',
          roomId: '!room:example.org',
          mainView: MainView.voice,
        ),
      );
    });

    test('右パネルやスレッドの開閉では保存内容が変わらない', () async {
      final nav = container.read(navProvider.notifier);
      nav.openRoom('!room:example.org', spaceId: '!space:example.org');
      await store.idle;
      final saved = await store.load();

      nav.openThread(r'$root');
      nav.setRightPanel(RightPanel.thread);
      nav.toggleRightPanel();
      nav.closeThread();
      nav.openThread(r'$root');
      nav.toggleVoiceChatPane();
      await store.idle;

      expect(await store.load(), saved);
    });
  });

  group('NavController.restore', () {
    late ProviderContainer container;
    late NavLocationStore store;

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
      store = container.read(navLocationStoreProvider);
    });

    test('spaceId / roomId / mainView と最後に開いていたルームを復元する', () async {
      container
          .read(navProvider.notifier)
          .restore(
            const NavLocation(
              spaceId: '!space:example.org',
              roomId: '!room:example.org',
              mainView: MainView.voice,
            ),
          );

      final nav = container.read(navProvider);
      expect(nav.spaceId, '!space:example.org');
      expect(nav.roomId, '!room:example.org');
      expect(nav.mainView, MainView.voice);
      expect(nav.lastRoomBySpace['!space:example.org'], '!room:example.org');
      expect(nav.lastViewBySpace['!space:example.org'], MainView.voice);

      // 別のスペースへ移動して戻ると、復元したルームが開く。
      container.read(navProvider.notifier).selectSpace('!other:example.org');
      container.read(navProvider.notifier).selectSpace('!space:example.org');
      expect(container.read(navProvider).roomId, '!room:example.org');
      expect(container.read(navProvider).mainView, MainView.voice);
      await store.idle;
    });

    test('ホームのルームは __home__ キーへシードする', () async {
      container
          .read(navProvider.notifier)
          .restore(const NavLocation(roomId: '!room:example.org'));

      final nav = container.read(navProvider);
      expect(nav.spaceId, isNull);
      expect(nav.roomId, '!room:example.org');
      expect(nav.lastRoomBySpace[NavState.homeKey], '!room:example.org');
      await store.idle;
    });

    test('空の位置では何もしない', () async {
      final nav = container.read(navProvider.notifier);

      final restored = nav.restore(const NavLocation());
      await store.idle;

      expect(restored, isFalse);
      expect(container.read(navProvider).roomId, isNull);
      expect(container.read(navProvider).spaceId, isNull);
      expect(await store.load(), isNull);
    });

    test('ユーザーが先に画面を動かしていたら復元しない', () async {
      final nav = container.read(navProvider.notifier);
      nav.openRoom('!manual:example.org', spaceId: '!space:example.org');

      final restored = nav.restore(
        const NavLocation(
          spaceId: '!saved-space:example.org',
          roomId: '!saved:example.org',
        ),
      );

      expect(restored, isFalse);
      expect(container.read(navProvider).spaceId, '!space:example.org');
      expect(container.read(navProvider).roomId, '!manual:example.org');
      await store.idle;
    });
  });

  group('resolveStartupNavLocation', () {
    test('参加中のスペースとルームはそのまま復元する', () {
      final space = _room('!space:example.org', isSpace: true);
      final room = _room('!room:example.org', isSpace: false);
      final client = _clientWith([space, room]);

      expect(
        resolveStartupNavLocation(
          const NavLocation(
            spaceId: '!space:example.org',
            roomId: '!room:example.org',
          ),
          client,
        ),
        const NavLocation(
          spaceId: '!space:example.org',
          roomId: '!room:example.org',
        ),
      );
    });

    test('招待中のルームは捨ててスペースは残す', () {
      final space = _room('!space:example.org', isSpace: true);
      final room = _room(
        '!room:example.org',
        isSpace: false,
        membership: Membership.invite,
      );
      final client = _clientWith([space, room]);

      expect(
        resolveStartupNavLocation(
          const NavLocation(
            spaceId: '!space:example.org',
            roomId: '!room:example.org',
            mainView: MainView.voice,
          ),
          client,
        ),
        const NavLocation(spaceId: '!space:example.org'),
      );
    });

    test('存在しないルームは捨てる', () {
      final space = _room('!space:example.org', isSpace: true);
      final client = _clientWith([space]);

      expect(
        resolveStartupNavLocation(
          const NavLocation(
            spaceId: '!space:example.org',
            roomId: '!gone:example.org',
          ),
          client,
        ),
        const NavLocation(spaceId: '!space:example.org'),
      );
    });

    test('roomId がスペースを指していたら捨ててスペースは残す', () {
      final space = _room('!space:example.org', isSpace: true);
      final subSpace = _room('!subspace:example.org', isSpace: true);
      final client = _clientWith([space, subSpace]);

      expect(
        resolveStartupNavLocation(
          const NavLocation(
            spaceId: '!space:example.org',
            roomId: '!subspace:example.org',
            mainView: MainView.voice,
          ),
          client,
        ),
        const NavLocation(spaceId: '!space:example.org'),
      );
    });

    test('消えた・退出したスペースはホームに戻す', () {
      final missing = _clientWith([]);
      expect(
        resolveStartupNavLocation(
          const NavLocation(
            spaceId: '!space:example.org',
            roomId: '!room:example.org',
          ),
          missing,
        ),
        const NavLocation(),
      );

      final leftSpace = _room(
        '!space:example.org',
        isSpace: true,
        membership: Membership.leave,
      );
      final room = _room('!room:example.org', isSpace: false);
      final client = _clientWith([leftSpace, room]);
      expect(
        resolveStartupNavLocation(
          const NavLocation(
            spaceId: '!space:example.org',
            roomId: '!room:example.org',
          ),
          client,
        ),
        const NavLocation(),
      );
    });

    test('ボイス表示はボイスルームでだけ残す', () {
      final space = _room('!space:example.org', isSpace: true);
      final voice = _room('!voice:example.org', isSpace: false, voice: true);
      final text = _room('!text:example.org', isSpace: false);
      final client = _clientWith([space, voice, text]);

      expect(
        resolveStartupNavLocation(
          const NavLocation(
            spaceId: '!space:example.org',
            roomId: '!voice:example.org',
            mainView: MainView.voice,
          ),
          client,
        ),
        const NavLocation(
          spaceId: '!space:example.org',
          roomId: '!voice:example.org',
          mainView: MainView.voice,
        ),
      );

      expect(
        resolveStartupNavLocation(
          const NavLocation(
            spaceId: '!space:example.org',
            roomId: '!text:example.org',
            mainView: MainView.voice,
          ),
          client,
        ),
        const NavLocation(
          spaceId: '!space:example.org',
          roomId: '!text:example.org',
        ),
      );
    });

    test('ホームでも参加中のルームは復元する', () {
      final room = _room('!room:example.org', isSpace: false);
      final client = _clientWith([room]);

      expect(
        resolveStartupNavLocation(
          const NavLocation(
            roomId: '!room:example.org',
            mainView: MainView.voice,
          ),
          client,
        ),
        const NavLocation(roomId: '!room:example.org'),
      );
    });

    test('空の保存値は空のまま', () {
      expect(
        resolveStartupNavLocation(const NavLocation(), _clientWith([])),
        const NavLocation(),
      );
    });
  });

  group('loadStartupNavLocation', () {
    test('未ログインなら保存値があっても null', () async {
      await NavLocationStore().save(
        const NavLocation(roomId: '!room:example.org'),
      );
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(false);

      expect(await loadStartupNavLocation(client, NavLocationStore()), isNull);
    });

    test('保存値がなければ null', () async {
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading).thenAnswer((_) => Future<void>.value());

      expect(await loadStartupNavLocation(client, NavLocationStore()), isNull);
    });

    test('roomsLoading が null でもルームが見つからなければ復元しない', () async {
      await NavLocationStore().save(
        const NavLocation(roomId: '!room:example.org'),
      );
      final client = _clientWith([]);
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading).thenReturn(null);

      expect(
        await loadStartupNavLocation(client, NavLocationStore()),
        const NavLocation(),
      );
    });

    test('roomsLoading が失敗したら復元しない', () async {
      await NavLocationStore().save(
        const NavLocation(roomId: '!room:example.org'),
      );
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading)
          .thenAnswer((_) => Future<void>.error(Exception('load failed')));

      expect(await loadStartupNavLocation(client, NavLocationStore()), isNull);
    });

    test('ルーム一覧の読み込み後に保存値を検証して返す', () async {
      final room = _room('!room:example.org', isSpace: false);
      final client = _clientWith([room]);
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading).thenAnswer((_) => Future<void>.value());
      final store = NavLocationStore();
      await store.save(const NavLocation(roomId: '!room:example.org'));

      expect(
        await loadStartupNavLocation(client, store),
        const NavLocation(roomId: '!room:example.org'),
      );
    });
  });
}
