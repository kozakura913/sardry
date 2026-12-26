// Composer の添付前処理（メタデータ除去の成功と失敗時の確認ダイアログ）の Widget テスト。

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
  final brokenTiff = Uint8List.fromList([
    0x49,
    0x49,
    0x2A,
    0x00,
    0xFF,
    0xFF,
    0xFF,
    0xFF,
  ]);
  final invalidSvg = Uint8List.fromList(utf8.encode('<svg><g></svg>'));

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

  testWidgets('メタデータ付き TIFF は確認なしで EXIF/GPS/Software を除去して添付される', (
    tester,
  ) async {
    final tiff = fixtureBytes('sample_tiff_with_metadata.tiff');
    fakePicker.nextFiles = [FakePlatformFile(name: 'photo.tiff', bytes: tiff)];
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
    expect(pending.single.name, 'photo.tiff');
    final output = pending.single.bytes;
    expect(output, isNot(tiff));

    final text = latin1.decode(output, allowInvalid: true);
    expect(text, isNot(contains('SecretSoftware')));
    expect(text, isNot(contains('SardryCam')));
    expect(text, isNot(contains('SecretGPSDatum')));

    final decoded = img.decodeTiff(output);
    expect(decoded, isNotNull);
    expect(decoded!.width, 4);
    expect(decoded.height, 3);
    expect(decoded.exif.imageIfd.orientation, 6);
    expect(decoded.exif.hasTag(0x0131), isFalse);
    expect(decoded.exif.hasTag(0x8769), isFalse);
    expect(decoded.exif.hasTag(0x8825), isFalse);
    final firstPixel = decoded.getPixel(0, 0);
    expect([firstPixel.r, firstPixel.g, firstPixel.b], [255, 0, 0]);
  });

  testWidgets('メタデータ付き SVG は確認なしでメタデータと埋め込み JPEG の EXIF を除去して添付される', (
    tester,
  ) async {
    final embeddedJpeg = fixtureBytes('sample_exif_gps_orient6.jpg');
    final svg = Uint8List.fromList(
      utf8.encode(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg"\n'
        '     xmlns:xlink="http://www.w3.org/1999/xlink"\n'
        '     xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape"\n'
        '     inkscape:version="1.2.3" width="40" height="30">\n'
        '  <!-- secret comment -->\n'
        '  <title>Secret Title</title>\n'
        '  <metadata><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">Secret</rdf:RDF></metadata>\n'
        '  <rect id="rect1" width="10" height="12" fill="#ff0000"/>\n'
        '  <image xlink:href="data:image/jpeg;base64,${base64.encode(embeddedJpeg)}"/>\n'
        '</svg>',
      ),
    );
    fakePicker.nextFiles = [FakePlatformFile(name: 'drawing.svg', bytes: svg)];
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
    expect(pending.single.name, 'drawing.svg');
    final output = utf8.decode(pending.single.bytes);
    expect(output, isNot(contains('secret comment')));
    expect(output, isNot(contains('Secret Title')));
    expect(output, isNot(contains('<metadata')));
    expect(output, isNot(contains('inkscape:')));
    expect(
      output,
      contains('<rect id="rect1" width="10" height="12" fill="#ff0000"/>'),
    );

    final match = RegExp(r'data:image/jpeg;base64,([A-Za-z0-9+/=]+)')
        .firstMatch(output);
    expect(match, isNotNull);
    final embedded = base64.decode(match!.group(1)!);
    final exif = img.decodeJpgExif(embedded);
    expect(exif?.imageIfd.orientation, 6);
    expect(exif?.hasTag(0x8825), isFalse);
    expect(
      latin1.decode(embedded, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
  });

  testWidgets('破損 TIFF と不正 SVG は確認ダイアログを出し除外で正常ファイルのみ残る', (tester) async {
    final goodSvg = Uint8List.fromList(
      utf8.encode(
        '<svg xmlns="http://www.w3.org/2000/svg">'
        '<title>Secret Title</title>'
        '<rect id="keep" width="2" height="3"/>'
        '</svg>',
      ),
    );
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'broken.tiff', bytes: brokenTiff),
      FakePlatformFile(name: 'broken.svg', bytes: invalidSvg),
      FakePlatformFile(name: 'good.svg', bytes: goodSvg),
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
    expect(find.textContaining('broken.tiff'), findsOneWidget);
    expect(find.textContaining('broken.svg'), findsOneWidget);

    await tester.tap(find.text('画像を除外'));
    await tester.pumpAndSettle();
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending.map((f) => f.name).toList(), ['good.svg']);
    final output = utf8.decode(pending.single.bytes);
    expect(output, isNot(contains('Secret Title')));
    expect(output, contains('<rect id="keep" width="2" height="3"/>'));
  });
}
