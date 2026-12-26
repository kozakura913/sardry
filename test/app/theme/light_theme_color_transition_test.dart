// ライトテーマで状態遷移アニメーション中に黒経由の暗色フラッシュが起きないことを検証する。

import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/mention_list.dart';
import 'package:sardry/features/chat/message_actions.dart';
import 'package:sardry/features/chat/message_tile.dart';
import 'package:sardry/features/shell/sidebar_tile.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockTimeline extends Mock implements Timeline {}

class _MockEvent extends Mock implements Event {}

class _MockUser extends Mock implements User {}

class _FakeMatrixLocalizations extends Fake implements MatrixLocalizations {}

void _expectSameRgb(Color actual, Color expected) {
  expect(actual.r, closeTo(expected.r, 1e-3));
  expect(actual.g, closeTo(expected.g, 1e-3));
  expect(actual.b, closeTo(expected.b, 1e-3));
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeMatrixLocalizations());
  });

  final lightPalette = AppBuiltinThemes.green.light;

  Widget wrapLight(Widget child, {List<dynamic> overrides = const []}) =>
      ProviderScope(
        overrides: overrides.cast(),
        child: MaterialApp(
          theme: buildAppTheme(lightPalette),
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      );

  group('ライトテーマの色遷移アニメーション', () {
    testWidgets(
      'MessageTile のホバー開始・終了の中間フレームで暗色を経由せず、HoverToolbar がテーマの影色を使う',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final client = _MockClient();
        final room = _MockRoom();
        final timeline = _MockTimeline();
        final event = _MockEvent();
        final sender = _MockUser();

        when(() => client.userID).thenReturn(const UserId('@bob:example.org'));
        when(() => room.id).thenReturn(const RoomId('!room:example.org'));
        when(() => room.client).thenReturn(client);
        when(() => room.canSendDefaultMessages).thenReturn(true);
        when(() => room.canSendEvent(any())).thenReturn(true);
        when(() => room.getPowerLevelByUserId(any()))
            .thenReturn(PowerLevel(PowerLevel.defaultUserLevel));
        when(() => timeline.events).thenReturn(const []);
        when(() => timeline.aggregatedEvents).thenReturn(const {});

        when(() => sender.id).thenReturn(const UserId('@alice:example.org'));
        when(() => sender.displayName).thenReturn('Alice');
        when(() => sender.calcDisplayname()).thenReturn('Alice');
        when(() => sender.avatarUrl).thenReturn(null);

        when(() => event.eventId).thenReturn(const EventId(r'$ev1'));
        when(() => event.room).thenReturn(room);
        when(() => event.senderId)
            .thenReturn(const UserId('@alice:example.org'));
        when(() => event.senderFromMemoryOrFallback).thenReturn(sender);
        when(() => event.type).thenReturn(EventTypes.Message);
        when(() => event.messageType).thenReturn(MessageTypes.Text);
        when(() => event.body).thenReturn('こんにちは');
        when(() => event.formattedText).thenReturn('');
        when(() => event.content).thenReturn(const {'body': 'こんにちは'});
        when(() => event.redacted).thenReturn(false);
        when(() => event.isUnableToDecrypt).thenReturn(false);
        when(() => event.hasAttachment).thenReturn(false);
        when(() => event.status).thenReturn(EventStatus.sent);
        when(() => event.originServerTs)
            .thenReturn(DateTime(2026, 12, 22, 20, 0));
        when(() => event.canRedact).thenReturn(false);
        when(() => event.unsigned).thenReturn(null);
        when(() => event.inReplyToEventId()).thenReturn(null);
        when(() => event.getDisplayEvent(timeline)).thenReturn(event);
        when(() => event.hasAggregatedEvents(timeline, any()))
            .thenReturn(false);
        when(() => event.aggregatedEvents(timeline, any()))
            .thenReturn(const {});
        when(() => event.mentions)
            .thenReturn((userIds: const <String>[], room: false));
        when(
          () => event.calcLocalizedBody(
            any(),
            hideReply: any(named: 'hideReply'),
            hideEdit: any(named: 'hideEdit'),
          ),
        ).thenReturn('こんにちは');

        await tester.pumpWidget(
          wrapLight(
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                height: 120,
                child: MessageTile(
                  event: event,
                  timeline: timeline,
                  isGroupStart: true,
                ),
              ),
            ),
            overrides: [
              emojiCatalogProvider(room.id)
                  .overrideWithValue(EmojiCatalog.empty),
            ],
          ),
        );

        Color currentTileColor() {
          final container = tester.widget<Container>(
            find
                .descendant(
                  of: find.byType(AnimatedContainer),
                  matching: find.byType(Container),
                )
                .first,
          );
          return (container.decoration! as BoxDecoration).color!;
        }

        // 初期状態（非ホバー）: 透明だが RGB は cardRaised と一致する。
        final initial = currentTileColor();
        expect(initial.a, closeTo(0, 1e-3));
        _expectSameRgb(initial, lightPalette.cardRaised);

        // ホバー開始 → 中間フレーム（40ms / 80ms）。
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: const Offset(0, 500));
        addTearDown(gesture.removePointer);
        await tester.pump();

        await gesture.moveTo(tester.getCenter(find.byType(MessageTile)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));

        final entering = currentTileColor();
        expect(entering.a, greaterThan(0.1));
        expect(entering.a, lessThan(0.9));
        _expectSameRgb(entering, lightPalette.cardRaised);

        // HoverToolbar の影色がテーマパレットの shadow を使っていること。
        final toolbarContainer = tester.widget<Container>(
          find.descendant(
            of: find.byType(HoverToolbar),
            matching: find.byType(Container),
          ),
        );
        final toolbarDecoration = toolbarContainer.decoration! as BoxDecoration;
        expect(toolbarDecoration.boxShadow?.single.color, lightPalette.shadow);

        // ホバー完了 → ホバー終了の中間フレーム（40ms / 80ms）。
        await tester.pumpAndSettle();
        await gesture.moveTo(const Offset(0, 500));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));

        final exiting = currentTileColor();
        expect(exiting.a, greaterThan(0.1));
        expect(exiting.a, lessThan(0.9));
        _expectSameRgb(exiting, lightPalette.cardRaised);
      },
    );

    testWidgets('SidebarTile の非選択・選択時ともテーマ色 RGB を維持し暗色を経由しない', (tester) async {
      Widget buildTile(bool selected) => wrapLight(
        SidebarTile(
          selected: selected,
          onTap: () {},
          leading: const Icon(Icons.tag),
          title: const Text('general'),
        ),
      );

      await tester.pumpWidget(buildTile(false));
      final unselected = tester.widget<Material>(
        find.descendant(
          of: find.byType(SidebarTile),
          matching: find.byType(Material),
        ),
      );
      expect(unselected.color!.a, closeTo(0, 1e-3));
      _expectSameRgb(unselected.color!, lightPalette.accentSurface);
      final unselectedBorder = unselected.shape! as RoundedRectangleBorder;
      expect(unselectedBorder.side.style, BorderStyle.none);
      expect(unselectedBorder.side.color.a, closeTo(0, 1e-3));
      _expectSameRgb(unselectedBorder.side.color, lightPalette.accent);

      await tester.pumpWidget(buildTile(true));
      await tester.pump(const Duration(milliseconds: 100));
      final selectedShape = tester.widget<PhysicalShape>(
        find.descendant(
          of: find.byType(SidebarTile),
          matching: find.byType(PhysicalShape),
        ),
      );
      expect(selectedShape.color.a, greaterThan(0));
      _expectSameRgb(selectedShape.color, lightPalette.accentSurface);
    });

    testWidgets('MentionList の非選択・選択時ともテーマ色 RGB を維持し暗色を経由しない', (tester) async {
      final alice = _MockUser();
      when(() => alice.id).thenReturn(const UserId('@alice:example.org'));
      when(() => alice.calcDisplayname()).thenReturn('Alice');
      when(() => alice.avatarUrl).thenReturn(null);

      final candidates = <MentionCandidate>[
        const RoomMentionCandidate(),
        UserMentionCandidate(alice),
      ];

      Widget buildList(int selected) => wrapLight(
        MentionList(
          candidates: candidates,
          selected: selected,
          onSelect: (_) {},
        ),
      );

      await tester.pumpWidget(buildList(0));
      final materials = tester
          .widgetList<Material>(
            find.descendant(
              of: find.byType(MentionList),
              matching: find.byType(Material),
            ),
          )
          .toList();
      expect(materials, hasLength(2));
      expect(materials[0].color!.a, closeTo(1, 1e-3));
      expect(materials[1].color!.a, closeTo(0, 1e-3));
      for (final material in materials) {
        _expectSameRgb(material.color!, lightPalette.hover);
      }

      await tester.pumpWidget(buildList(1));
      await tester.pump(const Duration(milliseconds: 100));
      final shapes = tester
          .widgetList<PhysicalShape>(
            find.descendant(
              of: find.byType(MentionList),
              matching: find.byType(PhysicalShape),
            ),
          )
          .toList();
      expect(shapes, hasLength(2));
      for (final shape in shapes) {
        _expectSameRgb(shape.color, lightPalette.hover);
      }
    });
  });
}
