// 右カラムとルーム情報の表示に関する回帰テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// `SpaceChild` は SDK の公開 API から export されていないが、
// `Room.spaceChildren` の要素型として組み立てる必要がある。
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_avatar.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/member_list.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockUser extends Mock implements User {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

class _MockEvent extends Mock implements Event {}

const _roomId = '!room:example.org';
const _voiceRoomId = '!voice:example.org';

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
  Map<String, PowerLevel> powerLevels = const {},
  bool isSpace = false,
  Membership membership = Membership.join,
  String? displayName,
  List<SpaceChild> spaceChildren = const [],
  String canonicalAlias = '',
  String? createSenderId,
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.isSpace).thenReturn(isSpace);
  when(() => room.membership).thenReturn(membership);
  when(() => room.spaceChildren).thenReturn(spaceChildren);
  when(() => room.encrypted).thenReturn(true);
  when(() => room.canonicalAlias).thenReturn(RoomAlias(canonicalAlias));
  if (createSenderId != null) {
    final createEvent = _MockEvent();
    when(() => createEvent.senderId).thenReturn(UserId(createSenderId));
    when(() => createEvent.content).thenReturn(const <String, Object?>{});
    when(() => room.getState(EventTypes.RoomCreate)).thenReturn(createEvent);
  } else {
    when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  }
  when(() => room.getLocalizedDisplayname()).thenReturn(displayName ?? id);
  when(() => room.getPowerLevelByUserId(any())).thenAnswer((invocation) {
    final userId = invocation.positionalArguments.first as UserId;
    return powerLevels[userId.toString()] ?? PowerLevel.user;
  });
  return room;
}

_MockUser _user(String id, String displayName) {
  final user = _MockUser();
  when(() => user.id).thenReturn(UserId(id));
  when(() => user.calcDisplayname()).thenReturn(displayName);
  when(() => user.avatarUrl).thenReturn(null);
  return user;
}

_MockClient _mockClient({
  String? userId,
  List<Room> rooms = const <Room>[],
  Map<String, Room> roomById = const {},
}) {
  final client = _MockClient();
  when(() => client.userID).thenReturn(userId == null ? null : UserId(userId));
  when(() => client.rooms).thenReturn(rooms);
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    return roomById[id];
  });
  return client;
}

_MockClient _client(
  Room? room, {
  String? userId,
  List<Room> rooms = const <Room>[],
}) {
  return _mockClient(userId: userId, rooms: rooms, roomById: {_roomId: ?room});
}

Future<ProviderContainer> _pumpRoomInfo(
  WidgetTester tester, {
  required Room room,
}) async {
  final targetRoomId = room.id;
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(
        _mockClient(roomById: {targetRoomId: room}),
      ),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      voiceCallStateProvider.overrideWith(
        (ref) => Stream.value(
          VoiceCallState(
            roomId: targetRoomId,
            status: VoiceConnectionStatus.connected,
            e2ee: true,
          ),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);

  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              child: RoomInfoWidget(roomId: targetRoomId),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _pumpRightColumn(
  WidgetTester tester, {
  required Room room,
  required Size size,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(_client(room)),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      roomMembersProvider(_roomId).overrideWith((ref) async => const <User>[]),
      voiceCallStateProvider.overrideWith(
        (ref) => Stream.value(const VoiceCallState()),
      ),
    ],
  );
  addTearDown(container.dispose);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Center(child: RightColumn(roomId: _roomId)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _pumpMemberList(
  WidgetTester tester, {
  required Room? room,
  required List<User> users,
  String? selfUserId,
  String? spaceId,
  List<Room> rooms = const <Room>[],
  Map<String, List<VoiceParticipant>> voiceParticipants = const {},
  AppPalette? palette,
}) async {
  final roomById = <String, Room>{
    for (final r in [?room, ...rooms]) r.id: r,
  };
  final participants = <String, List<VoiceParticipant>>{
    _roomId: const <VoiceParticipant>[],
    for (final r in rooms) r.id: const <VoiceParticipant>[],
    ...voiceParticipants,
  };
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(
        _mockClient(userId: selfUserId, rooms: rooms, roomById: roomById),
      ),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      roomMembersProvider(_roomId).overrideWith((ref) async => users),
      for (final entry in participants.entries)
        roomVoiceParticipantsProvider(entry.key)
            .overrideWith((ref) => Stream.value(entry.value)),
    ],
  );
  addTearDown(container.dispose);
  if (spaceId != null) {
    container.read(navProvider.notifier).selectSpace(spaceId);
  }

  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(palette ?? AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SizedBox(width: 240, child: MemberList(roomId: _roomId)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  setUpAll(() {
    registerFallbackValue(const UserId('@fallback:example.org'));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('memberRoleGroupOf', () {
    test('オーナーおよび PL 100 以上を admin に分類する', () {
      expect(memberRoleGroupOf(PowerLevel.owner), MemberRoleGroup.admin);
      expect(memberRoleGroupOf(PowerLevel(150)), MemberRoleGroup.admin);
      expect(memberRoleGroupOf(PowerLevel(100)), MemberRoleGroup.admin);
    });

    test('PL 50 以上 100 未満を moderator に分類する', () {
      expect(memberRoleGroupOf(PowerLevel(99)), MemberRoleGroup.moderator);
      expect(memberRoleGroupOf(PowerLevel(50)), MemberRoleGroup.moderator);
    });

    test('PL 50 未満を member に分類する', () {
      expect(memberRoleGroupOf(PowerLevel(49)), MemberRoleGroup.member);
      expect(memberRoleGroupOf(PowerLevel(0)), MemberRoleGroup.member);
      expect(memberRoleGroupOf(PowerLevel(-10)), MemberRoleGroup.member);
    });
  });

  group('MemberList', () {
    testWidgets('ロールごとのセクションに分けて権限降順・表示名昇順で表示する', (tester) async {
      final users = <User>[
        _user('@member_b:example.org', 'Beta'),
        _user('@member_a:example.org', 'alpha'),
        _user('@mod_low:example.org', 'ModLow'),
        _user('@mod_high:example.org', 'ModHigh'),
        _user('@admin:example.org', 'AdminUser'),
        _user('@owner:example.org', 'OwnerUser'),
      ];
      final room = _room(
        powerLevels: {
          '@owner:example.org': PowerLevel.owner,
          '@admin:example.org': PowerLevel.admin,
          '@mod_high:example.org': PowerLevel(80),
          '@mod_low:example.org': PowerLevel.moderator,
          '@member_a:example.org': PowerLevel.user,
          '@member_b:example.org': PowerLevel.user,
        },
      );

      await _pumpMemberList(tester, room: room, users: users);

      expect(find.text(l10n.shellAdminsSection(2)), findsOneWidget);
      expect(find.text(l10n.shellModeratorsSection(2)), findsOneWidget);
      expect(find.text(l10n.shellMembersSection(2)), findsOneWidget);

      final orderedTexts = [
        l10n.shellAdminsSection(2),
        'OwnerUser',
        'AdminUser',
        l10n.shellModeratorsSection(2),
        'ModHigh',
        'ModLow',
        l10n.shellMembersSection(2),
        'alpha',
        'Beta',
      ];
      final ys = [
        for (final label in orderedTexts)
          tester.getTopLeft(find.text(label)).dy,
      ];
      for (var i = 1; i < ys.length; i++) {
        expect(
          ys[i],
          greaterThan(ys[i - 1]),
          reason: '${orderedTexts[i]} は ${orderedTexts[i - 1]} より下にあること',
        );
      }
    });

    testWidgets('該当者が 0 人のロールセクションは表示しない', (tester) async {
      final users = <User>[
        _user('@admin:example.org', 'AdminUser'),
        _user('@member:example.org', 'MemberUser'),
      ];
      final room = _room(
        powerLevels: {
          '@admin:example.org': PowerLevel.admin,
          '@member:example.org': PowerLevel.user,
        },
      );

      await _pumpMemberList(tester, room: room, users: users);

      expect(find.text(l10n.shellAdminsSection(1)), findsOneWidget);
      expect(find.text(l10n.shellModeratorsSection(0)), findsNothing);
      expect(find.text(l10n.shellMembersSection(1)), findsOneWidget);
    });

    testWidgets('オンラインドットやグレーアウトを付けず、自分表記と通話参加中表示を維持する', (tester) async {
      const spaceId = '!space:example.org';
      final voiceRoom = _room(id: _voiceRoomId, displayName: '雑談ボイス');
      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(_roomId), _spaceChild(_voiceRoomId)],
      );

      final users = <User>[
        _user('@me:example.org', 'Alice'),
        _user('@bob:example.org', 'Bob'),
      ];
      final room = _room(
        powerLevels: {
          '@me:example.org': PowerLevel.admin,
          '@bob:example.org': PowerLevel.user,
        },
      );

      await _pumpMemberList(
        tester,
        room: room,
        users: users,
        selfUserId: '@me:example.org',
        spaceId: spaceId,
        rooms: [space, voiceRoom],
        voiceParticipants: {
          _voiceRoomId: const [
            VoiceParticipant(
              userId: '@me:example.org',
              deviceId: 'DEV_ALICE',
              displayName: 'Alice',
              isLocal: true,
            ),
            VoiceParticipant(
              userId: '@bob:example.org',
              deviceId: 'DEV_BOB',
              displayName: 'Bob',
              isMuted: true,
            ),
          ],
        },
      );

      expect(find.text(l10n.shellSelf('Alice')), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text(l10n.shellInCall('雑談ボイス')), findsOneWidget);
      expect(find.text(l10n.shellInCallMuted('雑談ボイス')), findsOneWidget);

      final avatars = tester.widgetList<MvAvatar>(find.byType(MvAvatar));
      expect(avatars.length, 2);
      for (final avatar in avatars) {
        expect(avatar.presence, PresenceDot.none);
        expect(avatar.dim, isFalse);
      }
    });

    testWidgets('ルームが見つからない場合でもクラッシュせず全員をメンバーとして表示する', (tester) async {
      final users = <User>[
        _user('@member_b:example.org', 'Beta'),
        _user('@member_a:example.org', 'alpha'),
      ];

      await _pumpMemberList(tester, room: null, users: users);

      expect(tester.takeException(), isNull);
      expect(find.text(l10n.shellAdminsSection(2)), findsNothing);
      expect(find.text(l10n.shellModeratorsSection(2)), findsNothing);
      expect(find.text(l10n.shellMembersSection(2)), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('alpha')).dy,
        lessThan(tester.getTopLeft(find.text('Beta')).dy),
      );
    });

    testWidgets('メンバーが 0 人のときはセクション見出しを表示しない', (tester) async {
      await _pumpMemberList(tester, room: _room(), users: const <User>[]);

      expect(tester.takeException(), isNull);
      expect(find.text(l10n.shellAdminsSection(0)), findsNothing);
      expect(find.text(l10n.shellModeratorsSection(0)), findsNothing);
      expect(find.text(l10n.shellMembersSection(0)), findsNothing);
    });

    testWidgets('同一権限・同一表示名はユーザー ID 昇順で並べる', (tester) async {
      final users = <User>[
        _user('@b:example.org', 'SameName'),
        _user('@a:example.org', 'SameName'),
      ];

      await _pumpMemberList(tester, room: _room(), users: users);

      final seeds = tester
          .widgetList<MvAvatar>(find.byType(MvAvatar))
          .map((avatar) => avatar.seed)
          .toList();
      expect(seeds, ['@a:example.org', '@b:example.org']);
    });

    testWidgets('大文字小文字だけが異なる同名もユーザー ID 昇順で並べる', (tester) async {
      final users = <User>[
        _user('@b:example.org', 'alice'),
        _user('@a:example.org', 'ALICE'),
      ];

      await _pumpMemberList(tester, room: _room(), users: users);

      final seeds = tester
          .widgetList<MvAvatar>(find.byType(MvAvatar))
          .map((avatar) => avatar.seed)
          .toList();
      expect(seeds, ['@a:example.org', '@b:example.org']);
    });

    for (final (label, palette) in [
      ('ダークテーマ', AppBuiltinThemes.green.dark),
      ('ライトテーマ', AppBuiltinThemes.green.light),
    ]) {
      testWidgets('$labelで見出しとユーザー名にテーマの文字色トークンを使う', (tester) async {
        final users = <User>[
          _user('@admin:example.org', 'AdminUser'),
          _user('@member:example.org', 'Alice'),
        ];
        final room = _room(
          powerLevels: {
            '@admin:example.org': PowerLevel.admin,
            '@member:example.org': PowerLevel.user,
          },
        );

        await _pumpMemberList(
          tester,
          room: room,
          users: users,
          palette: palette,
        );

        final context = tester.element(find.byType(MemberList));
        expect(context.appColors.textStrong, palette.textStrong);
        expect(context.appColors.textDim, palette.textDim);

        final header = tester.widget<Text>(
          find.text(l10n.shellAdminsSection(1)),
        );
        expect(header.style?.color, context.appText.category.color);

        final userName = tester.widget<Text>(find.text('Alice'));
        expect(userName.style?.color, context.appText.user.color);
      });
    }

    testWidgets('同じスペース直下と子スペース配下の VC 参加中を表示する', (tester) async {
      const spaceId = '!space:example.org';
      const categoryId = '!category:example.org';
      const directVoiceId = '!direct-voice:example.org';
      const childVoiceId = '!child-voice:example.org';

      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(_roomId),
          _spaceChild(categoryId),
          _spaceChild(directVoiceId),
        ],
      );
      final category = _room(
        id: categoryId,
        isSpace: true,
        spaceChildren: [_spaceChild(childVoiceId)],
      );
      final directVoice = _room(id: directVoiceId, displayName: '直下ボイス');
      final childVoice = _room(id: childVoiceId, displayName: '子スペースボイス');
      final users = <User>[
        _user('@bob:example.org', 'Bob'),
        _user('@carol:example.org', 'Carol'),
      ];
      final room = _room();

      await _pumpMemberList(
        tester,
        room: room,
        users: users,
        spaceId: spaceId,
        rooms: [space, category, directVoice, childVoice],
        voiceParticipants: {
          directVoiceId: const [
            VoiceParticipant(
              userId: '@bob:example.org',
              deviceId: 'DEV_BOB',
              displayName: 'Bob',
            ),
          ],
          childVoiceId: const [
            VoiceParticipant(
              userId: '@carol:example.org',
              deviceId: 'DEV_CAROL',
              displayName: 'Carol',
              isMuted: true,
            ),
          ],
        },
      );

      expect(find.text(l10n.shellInCall('直下ボイス')), findsOneWidget);
      expect(find.text(l10n.shellInCallMuted('子スペースボイス')), findsOneWidget);
    });

    testWidgets('別スペースの VC に参加しているメンバーには参加中を表示しない', (tester) async {
      const spaceId = '!space-a:example.org';
      const otherSpaceId = '!space-b:example.org';
      const otherVoiceId = '!other-voice:example.org';

      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(_roomId)],
      );
      final otherSpace = _room(
        id: otherSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(otherVoiceId)],
      );
      final otherVoice = _room(id: otherVoiceId, displayName: '別スペースボイス');
      final users = <User>[_user('@bob:example.org', 'Bob')];
      final room = _room();

      await _pumpMemberList(
        tester,
        room: room,
        users: users,
        spaceId: spaceId,
        rooms: [space, otherSpace, otherVoice],
        voiceParticipants: {
          otherVoiceId: const [
            VoiceParticipant(
              userId: '@bob:example.org',
              deviceId: 'DEV_BOB',
              displayName: 'Bob',
            ),
          ],
        },
      );

      expect(find.text('Bob'), findsOneWidget);
      expect(find.text(l10n.shellInCall('別スペースボイス')), findsNothing);
    });

    testWidgets('ホームでは他スペースの VC 参加中を表示せず現在のルーム自身の通話だけ表示する', (tester) async {
      const otherSpaceId = '!space-a:example.org';
      const otherVoiceId = '!other-voice:example.org';

      final room = _room(displayName: '現在のルーム');
      final otherSpace = _room(
        id: otherSpaceId,
        isSpace: true,
        spaceChildren: [_spaceChild(otherVoiceId)],
      );
      final otherVoice = _room(id: otherVoiceId, displayName: '他スペースボイス');
      final users = <User>[
        _user('@alice:example.org', 'Alice'),
        _user('@bob:example.org', 'Bob'),
      ];

      await _pumpMemberList(
        tester,
        room: room,
        users: users,
        rooms: [otherSpace, otherVoice],
        voiceParticipants: {
          _roomId: const [
            VoiceParticipant(
              userId: '@alice:example.org',
              deviceId: 'DEV_ALICE',
              displayName: 'Alice',
            ),
          ],
          otherVoiceId: const [
            VoiceParticipant(
              userId: '@bob:example.org',
              deviceId: 'DEV_BOB',
              displayName: 'Bob',
            ),
          ],
        },
      );

      expect(find.text(l10n.shellInCall('現在のルーム')), findsOneWidget);
      expect(find.text(l10n.shellInCall('他スペースボイス')), findsNothing);
    });

    testWidgets('選択中スペースの範囲外ルームを表示中でも現在のルームの通話参加中を表示する', (tester) async {
      const spaceId = '!space:example.org';
      const unjoinedCategoryId = '!unjoined-category:example.org';
      const spaceVoiceId = '!space-voice:example.org';

      final room = _room(displayName: '現在のルーム');
      final space = _room(
        id: spaceId,
        isSpace: true,
        spaceChildren: [
          _spaceChild(unjoinedCategoryId),
          _spaceChild(spaceVoiceId),
        ],
      );
      final unjoinedCategory = _room(
        id: unjoinedCategoryId,
        isSpace: true,
        membership: Membership.leave,
        spaceChildren: [_spaceChild(_roomId)],
      );
      final spaceVoice = _room(id: spaceVoiceId, displayName: '選択スペースボイス');
      final users = <User>[
        _user('@alice:example.org', 'Alice'),
        _user('@bob:example.org', 'Bob'),
      ];

      await _pumpMemberList(
        tester,
        room: room,
        users: users,
        spaceId: spaceId,
        rooms: [space, unjoinedCategory, spaceVoice],
        voiceParticipants: {
          _roomId: const [
            VoiceParticipant(
              userId: '@alice:example.org',
              deviceId: 'DEV_ALICE',
              displayName: 'Alice',
            ),
          ],
          spaceVoiceId: const [
            VoiceParticipant(
              userId: '@bob:example.org',
              deviceId: 'DEV_BOB',
              displayName: 'Bob',
            ),
          ],
        },
      );

      expect(find.text(l10n.shellInCall('現在のルーム')), findsOneWidget);
      expect(find.text(l10n.shellInCall('選択スペースボイス')), findsNothing);
    });

    testWidgets('表示中に選択スペースを切り替えると通話参加中表示が新しいスコープへ更新される', (tester) async {
      const spaceAId = '!space-a:example.org';
      const spaceBId = '!space-b:example.org';
      const voiceAId = '!voice-a:example.org';
      const voiceBId = '!voice-b:example.org';

      final room = _room(displayName: '現在のルーム');
      final spaceA = _room(
        id: spaceAId,
        isSpace: true,
        spaceChildren: [_spaceChild(_roomId), _spaceChild(voiceAId)],
      );
      final spaceB = _room(
        id: spaceBId,
        isSpace: true,
        spaceChildren: [_spaceChild(_roomId), _spaceChild(voiceBId)],
      );
      final voiceA = _room(id: voiceAId, displayName: 'スペースAボイス');
      final voiceB = _room(id: voiceBId, displayName: 'スペースBボイス');
      final users = <User>[
        _user('@alice:example.org', 'Alice'),
        _user('@bob:example.org', 'Bob'),
      ];

      final container = await _pumpMemberList(
        tester,
        room: room,
        users: users,
        spaceId: spaceAId,
        rooms: [spaceA, spaceB, voiceA, voiceB],
        voiceParticipants: {
          voiceAId: const [
            VoiceParticipant(
              userId: '@alice:example.org',
              deviceId: 'DEV_ALICE',
              displayName: 'Alice',
            ),
          ],
          voiceBId: const [
            VoiceParticipant(
              userId: '@bob:example.org',
              deviceId: 'DEV_BOB',
              displayName: 'Bob',
            ),
          ],
        },
      );

      expect(find.text(l10n.shellInCall('スペースAボイス')), findsOneWidget);
      expect(find.text(l10n.shellInCall('スペースBボイス')), findsNothing);

      container.read(navProvider.notifier).selectSpace(spaceBId);
      await tester.pumpAndSettle();

      expect(find.text(l10n.shellInCall('スペースAボイス')), findsNothing);
      expect(find.text(l10n.shellInCall('スペースBボイス')), findsOneWidget);
    });
  });

  group('roomServerName', () {
    test('通常のドメインをそのまま返す', () {
      expect(roomServerName('!room:example.org'), 'example.org');
    });

    test('ポート付きドメインではポートまで含める', () {
      expect(roomServerName('!room:example.com:8448'), 'example.com:8448');
    });

    test('IPv6 リテラルを省略しない', () {
      expect(roomServerName('!room:[2001:db8::1]'), '[2001:db8::1]');
    });

    test('IPv6 リテラルとポートの組み合わせも省略しない', () {
      expect(roomServerName('!room:[2001:db8::1]:8448'), '[2001:db8::1]:8448');
    });

    test('Room v12 のドメインなしルーム ID では空文字を返す', () {
      expect(roomServerName('!abc123v12hash'), '');
    });
  });

  group('resolveRoomServerName', () {
    test('Room v1〜v11 ではルーム ID のドメインを最優先する', () {
      final room = _room(
        id: '!room:origin.example',
        createSenderId: '@alice:creator.example',
        canonicalAlias: '#general:alias.example',
      );
      expect(resolveRoomServerName(room), 'origin.example');
    });

    test('Room v12 では m.room.create の送信者ドメインへフォールバックする', () {
      final room = _room(
        id: '!v12hashroomid',
        createSenderId: '@alice:creator.example:8448',
        canonicalAlias: '#general:alias.example',
      );
      expect(resolveRoomServerName(room), 'creator.example:8448');
    });

    test('Room v12 で作成者イベントが未取得なら正規エイリアスのドメインを使う', () {
      final room = _room(
        id: '!v12hashroomid',
        canonicalAlias: '#general:[2001:db8::1]:8448',
      );
      expect(resolveRoomServerName(room), '[2001:db8::1]:8448');
    });

    test('いずれからもドメインを取得できない場合は空文字を返す', () {
      final room = _room(id: '!v12hashroomid');
      expect(resolveRoomServerName(room), '');
    });
  });

  group('RightColumn', () {
    testWidgets('ヘッダーにメンバータイトルを表示する', (tester) async {
      await _pumpRightColumn(
        tester,
        room: _room(),
        size: const Size(1200, 700),
      );

      expect(find.text(l10n.shellMembersTab), findsOneWidget);
    });

    testWidgets('コンパクトレイアウトでもヘッダーにメンバータイトルを表示する', (tester) async {
      await _pumpRightColumn(tester, room: _room(), size: const Size(800, 700));

      expect(find.text(l10n.shellMembersTab), findsOneWidget);
    });
  });

  group('NavController right panel', () {
    test('スレッドからメンバーへ切り替えると threadRootId をクリアする', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final nav = container.read(navProvider.notifier);

      nav.openRoom(_roomId);
      nav.openThread(r'$root');
      expect(container.read(navProvider).rightPanel, RightPanel.thread);

      nav.setRightPanel(RightPanel.members);
      final state = container.read(navProvider);
      expect(state.rightPanel, RightPanel.members);
      expect(state.threadRootId, isNull);
      expect(state.showRightPanel, isTrue);
    });

    test('スレッドのルートが無い状態でスレッドを指定してもメンバー一覧として扱う', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final nav = container.read(navProvider.notifier);

      nav.openRoom(_roomId);
      nav.setRightPanel(RightPanel.thread);
      final state = container.read(navProvider);
      expect(state.rightPanel, RightPanel.members);
      expect(state.threadRootId, isNull);
      expect(state.showRightPanel, isTrue);
    });
  });

  group('RoomInfoWidget', () {
    testWidgets('ラベルの長さが違っても値は右揃えで一致する', (tester) async {
      await _pumpRoomInfo(tester, room: _room());

      final labels = [
        find.text(l10n.shellEncryption),
        find.text('RTC SFU'),
        find.text(l10n.shellServer),
      ];
      final values = [
        find.text(l10n.shellEncryptionMegolm),
        find.text('LiveKit（E2EE）'),
        find.text('example.org'),
      ];
      for (final label in labels) {
        expect(label, findsOneWidget);
      }
      for (final value in values) {
        expect(value, findsOneWidget);
      }

      // ラベルは左揃え。
      final labelLeft = tester.getTopLeft(labels.first).dx;
      for (final label in labels.skip(1)) {
        expect(tester.getTopLeft(label).dx, closeTo(labelLeft, 0.1));
      }

      // 値はカードの右端に揃い、長い値は省略される設定になっている。
      final rightEdges = [
        for (final value in values) tester.getTopRight(value).dx,
      ];
      for (final right in rightEdges.skip(1)) {
        expect(right, closeTo(rightEdges.first, 0.1));
      }
      for (final value in values) {
        final text = tester.widget<Text>(value);
        expect(text.textAlign, TextAlign.right);
        expect(text.overflow, TextOverflow.ellipsis);
        expect(text.maxLines, 1);
      }
    });

    testWidgets('Room v12 ルームでは作成者のサーバー名を表示する', (tester) async {
      final room = _room(
        id: '!v12hashroomid',
        createSenderId: '@alice:b.example',
      );
      await _pumpRoomInfo(tester, room: room);

      expect(find.text(l10n.shellServer), findsOneWidget);
      expect(find.text('b.example'), findsOneWidget);
    });

    testWidgets('どの情報からもサーバー名を取得できない場合は不明と表示する', (tester) async {
      final room = _room(id: '!v12hashroomid');
      await _pumpRoomInfo(tester, room: room);

      expect(find.text(l10n.shellServer), findsOneWidget);
      expect(find.text(l10n.shellServerUnknown), findsOneWidget);
    });
  });
}
