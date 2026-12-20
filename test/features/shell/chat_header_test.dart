// チャットヘッダーのボタン表示に関するウィジェットテスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/chat/chat_header.dart';
import 'package:sardry/features/chat/members_toggle.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockRoom extends Mock implements Room {}

_MockRoom _room() {
  final room = _MockRoom();
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.getLocalizedDisplayname()).thenReturn('general');
  when(() => room.topic).thenReturn('');
  when(() => room.encrypted).thenReturn(false);
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  return room;
}

Future<ProviderContainer> _pumpChatHeader(
  WidgetTester tester, {
  required Room room,
  required Size size,
  bool showRightPanel = true,
  bool isDesktop = true,
  VoidCallback? onOpenMembers,
}) async {
  final container = ProviderContainer(
    overrides: [isDesktopPlatformProvider.overrideWithValue(isDesktop)],
  );
  addTearDown(container.dispose);
  if (!showRightPanel) {
    container.read(navProvider.notifier).toggleRightPanel();
  }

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
        home: Scaffold(
          body: ChatHeader(room: room, onOpenMembers: onOpenMembers),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('スレッドボタンを表示しない', (tester) async {
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(1200, 700),
      showRightPanel: true,
    );

    expect(find.byIcon(Icons.forum_outlined), findsNothing);
    expect(find.byTooltip(l10n.chatThreads), findsNothing);
  });

  testWidgets('デスクトップで右パネルが閉じているときはメンバーボタンを右端に表示する', (tester) async {
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(1200, 700),
      showRightPanel: false,
    );

    expect(find.byType(MembersToggle), findsOneWidget);
    expect(find.byTooltip(l10n.chatMembers), findsOneWidget);
    final headerRect = tester.getRect(find.byType(ChatHeader));
    final toggleRect = tester.getRect(find.byType(MembersToggle));
    expect(headerRect.right - toggleRect.right, closeTo(12, 0.1));
  });

  testWidgets('デスクトップで右パネルが開いていてもチャットヘッダー右端にメンバーボタンを表示する', (tester) async {
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(1200, 700),
      showRightPanel: true,
    );

    expect(find.byType(MembersToggle), findsOneWidget);
    final headerRect = tester.getRect(find.byType(ChatHeader));
    final toggleRect = tester.getRect(find.byType(MembersToggle));
    expect(headerRect.right - toggleRect.right, closeTo(12, 0.1));
  });

  testWidgets('デスクトップのコンパクトレイアウトではメンバーボタンを右端に表示しドロワーを開く', (tester) async {
    var opened = false;
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(800, 700),
      showRightPanel: true,
      onOpenMembers: () => opened = true,
    );

    expect(find.byType(MembersToggle), findsOneWidget);
    final headerRect = tester.getRect(find.byType(ChatHeader));
    final toggleRect = tester.getRect(find.byType(MembersToggle));
    expect(headerRect.right - toggleRect.right, closeTo(12, 0.1));

    await tester.tap(find.byType(MembersToggle));
    expect(opened, isTrue);
  });

  testWidgets('モバイルではコンパクトレイアウトでメンバーボタンを表示しない', (tester) async {
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(800, 700),
      showRightPanel: true,
      isDesktop: false,
    );

    expect(find.byType(MembersToggle), findsNothing);
    expect(find.byIcon(Icons.group_outlined), findsNothing);
  });
}
