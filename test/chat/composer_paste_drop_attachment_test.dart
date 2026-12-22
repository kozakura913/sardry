// Composer の貼り付け・ドラッグ＆ドロップ添付経路の Widget テスト。

import 'dart:convert';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';
import 'package:sardry/platform/heic_converter.dart';

import 'composer_attachment_test_helpers.dart';

void main() {
  setUpAll(registerComposerTestFallbacks);

  late ComposerTestHarness harness;
  late MockRoom room;

  setUp(() {
    harness = ComposerTestHarness();
    room = harness.room;
  });

  tearDown(() {
    harness.restore();
  });

  Widget buildApp(ProviderContainer container) =>
      buildComposerApp(container, room);

  testWidgets('貼り付け経路でも EXIF 除去前処理が通る', (tester) async {
    const channel = MethodChannel('pasteboard');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'image') {
        return fixtureBytes('sample_exif_gps_orient6.jpg');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byKey(const Key('composer.input')));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await waitForPump(
      tester,
      () => find.byType(PendingAttachmentTile).evaluate().isNotEmpty,
      reason: 'PendingAttachmentTile',
    );

    expect(find.byType(AlertDialog), findsNothing);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending, hasLength(1));
    expect(pending.single.name, startsWith('pasted_'));
    final exif = img.decodeJpgExif(pending.single.bytes);
    expect(exif, isNotNull);
    expect(exif!.imageIfd.orientation, 6);
    expect(exif.imageIfd.keys.toList(), [0x0112]);
    expect(
      latin1.decode(pending.single.bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
  });

  testWidgets('ドラッグ＆ドロップ経路でも前処理が通り dragging が解除される', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        null;
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));

    final dropTarget = tester.widget<DropTarget>(find.byType(DropTarget));
    dropTarget.onDragEntered?.call(
      DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero),
    );
    await tester.pump();
    expect(
      container.read(composerUiProvider('!room:example.org')).dragging,
      isTrue,
    );

    dropTarget.onDragDone?.call(
      DropDoneDetails(
        files: [
          DropItemFile.fromData(
            fixtureBytes('sample_exif_gps_orient6.jpg'),
            path: 'dropped.jpg',
          ),
          DropItemFile.fromData(
            fixtureBytes('sample_with_gps.heic'),
            path: 'dropped.heic',
          ),
        ],
        localPosition: Offset.zero,
        globalPosition: Offset.zero,
      ),
    );
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();
    expect(
      container.read(composerUiProvider('!room:example.org')).dragging,
      isFalse,
    );
    expect(find.text('HEIC を除外'), findsOneWidget);

    await tester.tap(find.text('HEIC を除外'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending, hasLength(1));
    expect(pending.single.name, 'dropped.jpg');
    final exif = img.decodeJpgExif(pending.single.bytes);
    expect(exif, isNotNull);
    expect(exif!.imageIfd.orientation, 6);
    expect(
      latin1.decode(pending.single.bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
  });
}
