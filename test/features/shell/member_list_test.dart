// 右カラムとルーム情報の表示に関する回帰テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/member_list.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

const _roomId = '!room:example.org';

_MockRoom _room() {
  final room = _MockRoom();
  when(() => room.id).thenReturn(const RoomId(_roomId));
  when(() => room.encrypted).thenReturn(true);
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  return room;
}

_MockClient _client(Room room) {
  final client = _MockClient();
  when(() => client.rooms).thenReturn(const <Room>[]);
  when(() => client.getRoomById(const RoomId(_roomId))).thenReturn(room);
  return client;
}

Future<ProviderContainer> _pumpRoomInfo(
  WidgetTester tester, {
  required Room room,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(_client(room)),
      voiceCallStateProvider.overrideWith(
        (ref) => Stream.value(
          const VoiceCallState(
            roomId: _roomId,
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
        theme: buildMvTheme(),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Center(
            child: SizedBox(width: 240, child: RoomInfoWidget(roomId: _roomId)),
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
        theme: buildMvTheme(),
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

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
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
  });
}
