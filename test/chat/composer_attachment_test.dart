// Composer の添付前処理（EXIF 除去・HEIC 変換・確認ダイアログ）の Widget テスト。

import 'dart:convert';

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
  late FakeFilePicker fakePicker;

  setUp(() {
    harness = ComposerTestHarness();
    room = harness.room;
    fakePicker = harness.fakePicker;
  });

  tearDown(() {
    harness.restore();
  });

  Widget buildApp(ProviderContainer container) =>
      buildComposerApp(container, room);

  testWidgets('実 JPEG 添付時に GPS 等の EXIF が消え Orientation=6 のみ残る', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'photo.jpg',
        bytes: fixtureBytes('sample_exif_gps_orient6.jpg'),
      ),
    ];

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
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
    expect(pending.single.name, 'photo.jpg');
    expect(img.decodeJpg(pending.single.bytes), isNotNull);
    final exif = img.decodeJpgExif(pending.single.bytes);
    expect(exif, isNotNull);
    expect(exif!.imageIfd.orientation, 6);
    expect(exif.imageIfd.keys.toList(), [0x0112]);
    expect(exif.hasTag(0x8825), isFalse);
    final text = latin1.decode(pending.single.bytes, allowInvalid: true);
    expect(text, isNot(contains('SardryCam')));
    expect(text, isNot(contains('Sardry Secret')));
  });

  testWidgets('HEIC を OS 変換できた場合は確認なしで .jpg にリネームし EXIF 除去する', (tester) async {
    var converterCalls = 0;
    Uint8List? received;
    int? receivedQuality;
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async {
      converterCalls++;
      received = bytes;
      receivedQuality = quality;
      return fixtureBytes('sample_exif_gps_orient6.jpg');
    }

    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'sample_with_gps.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(PendingAttachmentTile).evaluate().isNotEmpty,
      reason: 'PendingAttachmentTile',
    );

    expect(find.byType(AlertDialog), findsNothing);
    expect(converterCalls, 1);
    expect(receivedQuality, 90);
    expect(received, fixtureBytes('sample_with_gps.heic'));
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending, hasLength(1));
    expect(pending.single.name, 'sample_with_gps.jpg');
    final exif = img.decodeJpgExif(pending.single.bytes);
    expect(exif, isNotNull);
    expect(exif!.imageIfd.orientation, 6);
    expect(exif.imageIfd.keys.toList(), [0x0112]);
    final text = latin1.decode(pending.single.bytes, allowInvalid: true);
    expect(text, isNot(contains('SardryCam')));
  });

  testWidgets('HEIC 変換不可時は確認ダイアログを出しキャンセルで添付しない', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        null;
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'sample_with_gps.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    expect(find.text('HEIC 画像をそのまま添付しますか？'), findsOneWidget);
    expect(
      find.textContaining('「sample_with_gps.heic」を JPEG に変換できない'),
      findsOneWidget,
    );
    expect(find.textContaining('位置情報（GPS）'), findsOneWidget);
    expect(find.text('キャンセル'), findsOneWidget);
    expect(find.text('HEIC を除外'), findsNothing);
    expect(find.text('そのまま添付'), findsOneWidget);

    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
    expect(find.byType(PendingAttachmentTile), findsNothing);
  });

  testWidgets('HEIC 変換不可時は「そのまま添付」で元ファイルのまま添付される', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        null;
    final heic = fixtureBytes('sample_with_gps.heic');
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'sample_with_gps.heic', bytes: heic),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('そのまま添付'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending, hasLength(1));
    expect(pending.single.name, 'sample_with_gps.heic');
    expect(pending.single.bytes, heic);
  });

  testWidgets('確認ダイアログを外側タップで閉じた場合は HEIC を添付しない', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        null;
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'sample_with_gps.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
  });

  testWidgets('複数ファイルで確認は 1 回だけ表示され「HEIC を除外」で通常ファイルのみ残る', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        null;
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'photo.jpg',
        bytes: fixtureBytes('sample_exif_gps_orient6.jpg'),
      ),
      FakePlatformFile(
        name: 'a.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
      FakePlatformFile(
        name: 'b.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('HEIC 画像が 2 件含まれています'), findsOneWidget);
    expect(find.textContaining('a.heic、b.heic'), findsOneWidget);
    expect(find.text('HEIC を除外'), findsOneWidget);
    expect(find.text('キャンセル'), findsNothing);

    await tester.tap(find.text('HEIC を除外'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending, hasLength(1));
    expect(pending.single.name, 'photo.jpg');
    final exif = img.decodeJpgExif(pending.single.bytes);
    expect(exif, isNotNull);
    expect(exif!.imageIfd.orientation, 6);
    expect(exif.hasTag(0x8825), isFalse);
    expect(
      latin1.decode(pending.single.bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
  });

  testWidgets('複数ファイルで「そのまま添付」を選ぶと元順序で全件添付される', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        null;
    final heic = fixtureBytes('sample_with_gps.heic');
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'photo.jpg',
        bytes: fixtureBytes('sample_exif_gps_orient6.jpg'),
      ),
      FakePlatformFile(name: 'a.heic', bytes: heic),
      FakePlatformFile(name: 'b.heic', bytes: heic),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('そのまま添付'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending.map((f) => f.name).toList(), [
      'photo.jpg',
      'a.heic',
      'b.heic',
    ]);
    expect(pending[1].bytes, heic);
    expect(pending[2].bytes, heic);
    expect(
      latin1.decode(pending[0].bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
  });

  testWidgets('未変換 HEIC が 4 件以上ならファイル名を省略表示する', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        null;
    final heic = fixtureBytes('sample_with_gps.heic');
    fakePicker.nextFiles = [
      for (var i = 0; i < 4; i++)
        FakePlatformFile(name: 'h$i.heic', bytes: heic),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('HEIC 画像が 4 件含まれています'), findsOneWidget);
    expect(
      find.textContaining('h0.heic、h1.heic、h2.heic ほか 1 件'),
      findsOneWidget,
    );
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
  });

  testWidgets('heicConverter が例外を投げても確認ダイアログへフォールバックする', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async {
      throw PlatformException(code: 'decode_failed');
    }

    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'sample_with_gps.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('heicConverter が空バイト列を返しても確認ダイアログへフォールバックする', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        Uint8List(0);
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'sample_with_gps.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('heicConverter が JPEG 以外のバイト列を返したら確認ダイアログへフォールバックする', (
    tester,
  ) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        fixtureBytes('sample_exif_orient3.png');
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'sample_with_gps.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();
    expect(find.text('HEIC 画像をそのまま添付しますか？'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending, isEmpty);
  });

  testWidgets('heicConverter がテキストを返しても .jpg として添付しない', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        Uint8List.fromList(utf8.encode('not a jpeg'));
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'sample_with_gps.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('そのまま添付'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending, hasLength(1));
    expect(pending.single.name, 'sample_with_gps.heic');
    expect(pending.single.bytes, fixtureBytes('sample_with_gps.heic'));
  });
}
