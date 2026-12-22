// Composer の添付前処理（メタデータ除去失敗時の確認ダイアログ）の Widget テスト。

import 'dart:convert';
import 'dart:typed_data';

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

  final brokenJpeg = Uint8List.fromList([
    0xFF,
    0xD8,
    0xFF,
    0xE1,
    0x00,
    0xFF,
    0x45,
    0x78,
    0x69,
    0x66,
  ]);

  testWidgets('壊れた画像バイト列は確認ダイアログを出し「画像を除外」で除外される', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'broken.jpg', bytes: brokenJpeg),
      FakePlatformFile(name: 'good.txt', bytes: Uint8List.fromList([1, 2, 3])),
    ];
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    expect(find.text('画像をそのまま添付しますか？'), findsOneWidget);
    expect(
      find.textContaining('「broken.jpg」から位置情報（GPS）などの EXIF 情報を削除できませんでした'),
      findsOneWidget,
    );
    expect(find.text('画像を除外'), findsOneWidget);
    expect(find.text('キャンセル'), findsNothing);
    expect(find.text('そのまま添付'), findsOneWidget);

    await tester.tap(find.text('画像を除外'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending.map((f) => f.name).toList(), ['good.txt']);
    expect(pending.single.bytes, Uint8List.fromList([1, 2, 3]));
  });

  testWidgets('メタデータ除去失敗が単数のみの場合は「キャンセル」で添付しない', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'broken.jpg', bytes: brokenJpeg),
    ];
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    expect(find.text('画像をそのまま添付しますか？'), findsOneWidget);
    expect(find.textContaining('「broken.jpg」'), findsOneWidget);
    expect(find.text('キャンセル'), findsOneWidget);
    expect(find.text('画像を除外'), findsNothing);

    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
  });

  testWidgets('メタデータ除去失敗で「そのまま添付」を選ぶと元バイトのまま添付される', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'broken.jpg', bytes: brokenJpeg),
    ];
    final container = ProviderContainer();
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
    expect(pending.single.name, 'broken.jpg');
    expect(pending.single.bytes, brokenJpeg);
  });

  testWidgets('複数件のメタデータ除去失敗は 1 回の確認にまとめて表示する', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'broken1.jpg', bytes: brokenJpeg),
      FakePlatformFile(name: 'broken2.jpg', bytes: brokenJpeg),
    ];
    final container = ProviderContainer();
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
    expect(find.textContaining('EXIF 情報を削除できない画像が 2 件含まれています'), findsOneWidget);
    expect(find.textContaining('broken1.jpg、broken2.jpg'), findsOneWidget);
    expect(find.text('キャンセル'), findsOneWidget);
    expect(find.text('画像を除外'), findsNothing);

    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
  });

  testWidgets('正常画像と破損画像の混在で「画像を除外」なら正常画像のみ残る', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'photo.jpg',
        bytes: fixtureBytes('sample_exif_gps_orient6.jpg'),
      ),
      FakePlatformFile(name: 'broken.jpg', bytes: brokenJpeg),
    ];
    final container = ProviderContainer();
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
    expect(find.textContaining('「broken.jpg」'), findsOneWidget);
    expect(find.text('画像を除外'), findsOneWidget);

    await tester.tap(find.text('画像を除外'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending.map((f) => f.name).toList(), ['photo.jpg']);
    expect(img.decodeJpgExif(pending.single.bytes)?.hasTag(0x8825), isFalse);
  });

  testWidgets('正常画像と破損画像の混在で「そのまま添付」なら元順序で全件添付される', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'broken.jpg', bytes: brokenJpeg),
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
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
      reason: 'AlertDialog',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('そのまま添付'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending.map((f) => f.name).toList(), ['broken.jpg', 'photo.jpg']);
    expect(pending[0].bytes, brokenJpeg);
    expect(img.decodeJpgExif(pending[1].bytes)?.hasTag(0x8825), isFalse);
  });

  testWidgets('メタデータ除去失敗の確認ダイアログを外側タップで閉じると画像を添付しない', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'broken.jpg', bytes: brokenJpeg),
    ];
    final container = ProviderContainer();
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

  testWidgets('HEIC 変換後の JPEG が破損している場合は .jpg 名で確認され変換後バイトを添付する', (
    tester,
  ) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        brokenJpeg;
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'photo.heic',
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

    expect(find.text('画像をそのまま添付しますか？'), findsOneWidget);
    expect(
      find.textContaining('「photo.jpg」から位置情報（GPS）などの EXIF 情報を削除できませんでした'),
      findsOneWidget,
    );

    await tester.tap(find.text('そのまま添付'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending, hasLength(1));
    expect(pending.single.name, 'photo.jpg');
    expect(pending.single.bytes, brokenJpeg);
  });

  testWidgets('未変換 HEIC を除外した後のメタデータ失敗確認は他の添付が無いためキャンセル表示になる', (tester) async {
    Future<Uint8List?> converter(Uint8List bytes, {int quality = 90}) async =>
        null;
    fakePicker.nextFiles = [
      FakePlatformFile(
        name: 'photo.heic',
        bytes: fixtureBytes('sample_with_gps.heic'),
      ),
      FakePlatformFile(name: 'broken.jpg', bytes: brokenJpeg),
    ];
    final container = ProviderContainer(
      overrides: [heicConverterProvider.overrideWithValue(converter)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () => find.text('HEIC 画像をそのまま添付しますか？').evaluate().isNotEmpty,
      reason: 'HEIC AlertDialog',
    );
    await tester.pumpAndSettle();
    expect(find.text('HEIC を除外'), findsOneWidget);

    await tester.tap(find.text('HEIC を除外'));
    await waitForPump(
      tester,
      () => find.text('画像をそのまま添付しますか？').evaluate().isNotEmpty,
      reason: 'metadata AlertDialog',
    );
    await tester.pumpAndSettle();
    expect(find.text('画像を除外'), findsNothing);
    expect(find.text('キャンセル'), findsOneWidget);

    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
  });

  testWidgets('正常な非画像ファイルは確認なしで添付される', (tester) async {
    final text = Uint8List.fromList(utf8.encode('plain text file'));
    fakePicker.nextFiles = [FakePlatformFile(name: 'note.txt', bytes: text)];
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
    expect(pending.single.name, 'note.txt');
    expect(pending.single.bytes, text);
  });
}
