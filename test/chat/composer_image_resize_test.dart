// Composer 送信時の画像自動リサイズ・WebP 変換（長辺 2048px 超の縮小・設定 ON/OFF）の Widget テスト。

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:logging/logging.dart' as lg;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/features/chat/attachment_preprocessor.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';
import 'package:sardry/features/settings/general_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'composer_attachment_test_helpers.dart';

class _ControllableGeneralSettingsNotifier extends GeneralSettingsNotifier {
  _ControllableGeneralSettingsNotifier(this._build);

  final Future<GeneralSettings> Function() _build;

  @override
  Future<GeneralSettings> build() => _build();
}

void main() {
  setUpAll(registerComposerTestFallbacks);

  late ComposerTestHarness harness;
  late MockRoom room;
  late FakeFilePicker fakePicker;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    harness = ComposerTestHarness();
    room = harness.room;
    fakePicker = harness.fakePicker;
  });

  tearDown(() {
    harness.restore();
  });

  Widget buildApp(ProviderContainer container) =>
      buildComposerApp(container, room);

  final jpegCache = <(int, int), Uint8List>{};
  final pngCache = <(int, int), Uint8List>{};
  final apngCache = <(int, int), Uint8List>{};

  Uint8List makeJpeg(int width, int height) {
    final cached = jpegCache[(width, height)] ??= () {
      final image = img.Image(width: width, height: height);
      img.fill(image, color: img.ColorRgb8(120, 80, 200));
      return img.encodeJpg(image, quality: 80);
    }();
    return Uint8List.fromList(cached);
  }

  Uint8List makePng(int width, int height) {
    final cached = pngCache[(width, height)] ??= () {
      final image = img.Image(width: width, height: height);
      img.fill(image, color: img.ColorRgb8(120, 80, 200));
      return img.encodePng(image);
    }();
    return Uint8List.fromList(cached);
  }

  Uint8List makeApng(int width, int height) {
    final cached = apngCache[(width, height)] ??= () {
      final first = img.Image(width: width, height: height)
        ..frameDuration = 100;
      img.fill(first, color: img.ColorRgb8(255, 0, 0));
      final second = img.Image(width: width, height: height)
        ..frameDuration = 100;
      img.fill(second, color: img.ColorRgb8(0, 255, 0));
      first.addFrame(second);
      return img.encodePng(first);
    }();
    return Uint8List.fromList(cached);
  }

  bool isWebp(Uint8List bytes) =>
      bytes.length >= 16 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';

  String webpChunk(Uint8List bytes) =>
      String.fromCharCodes(bytes.sublist(12, 16));

  Future<void> attachFiles(
    WidgetTester tester,
    List<({String name, Uint8List bytes})> files,
  ) async {
    fakePicker.nextFiles = [
      for (final f in files) FakePlatformFile(name: f.name, bytes: f.bytes),
    ];
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () =>
          find.byType(PendingAttachmentTile).evaluate().length == files.length,
      reason: 'PendingAttachmentTile x${files.length}',
    );
  }

  Future<Uint8List> attachImage(
    WidgetTester tester,
    ProviderContainer container,
    Uint8List bytes, {
    String name = 'photo.jpg',
  }) async {
    await attachFiles(tester, [(name: name, bytes: bytes)]);
    return container
        .read(composerUiProvider('!room:example.org'))
        .pending
        .single
        .bytes;
  }

  /// sendFileEvent をモックし、送信された MatrixFile を順に記録して返す。
  /// [failAtCall] を指定すると、その呼び出し回数目で例外を投げる。
  List<MatrixFile> mockSendFileEvents({int? failAtCall}) {
    final sentFiles = <MatrixFile>[];
    var callCount = 0;
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((invocation) async {
      callCount++;
      if (failAtCall != null && callCount == failAtCall) {
        throw Exception('upload failed');
      }
      final file = invocation.positionalArguments.first as MatrixFile;
      sentFiles.add(file);
      return EventId('\$sent${sentFiles.length}');
    });
    return sentFiles;
  }

  Future<void> tapSendAndWait(
    WidgetTester tester,
    bool Function() done, {
    String reason = 'send complete',
  }) async {
    await tester.tap(find.byKey(const Key('composer.send')));
    await waitForPump(tester, done, reason: reason);
    await tester.pumpAndSettle();
  }

  testWidgets('テキストのみの送信は一般設定の読み込みを待たずに送信される', (tester) async {
    final settingsCompleter = Completer<GeneralSettings>();
    var textSent = false;
    var processorCalls = 0;
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) async {
      textSent = true;
      return const EventId(r'$text');
    });

    final container = ProviderContainer(
      overrides: [
        generalSettingsProvider.overrideWith(
          () => _ControllableGeneralSettingsNotifier(
            () => settingsCompleter.future,
          ),
        ),
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          processorCalls++;
          return (bytes: bytes, name: name);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await tester.enterText(find.byKey(const Key('composer.input')), 'テキストのみ');
    await tapSendAndWait(tester, () => textSent, reason: 'sendTextEvent');

    expect(textSent, isTrue);
    expect(processorCalls, 0);
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
  });

  testWidgets('添付送信は一般設定の読み込み完了を待ち、OFF ならリサイズせず元バイト列を送信する', (tester) async {
    final settingsCompleter = Completer<GeneralSettings>();
    var resizeCalls = 0;
    final container = ProviderContainer(
      overrides: [
        generalSettingsProvider.overrideWith(
          () => _ControllableGeneralSettingsNotifier(
            () => settingsCompleter.future,
          ),
        ),
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          resizeCalls++;
          return (bytes: Uint8List.fromList([9]), name: name);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final pendingBytes = await attachImage(
      tester,
      container,
      makeJpeg(2100, 100),
    );
    final sentFiles = mockSendFileEvents();

    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pump();

    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isTrue,
    );
    expect(sentFiles, isEmpty);
    expect(resizeCalls, 0);

    settingsCompleter.complete(
      const GeneralSettings(autoResizeUploadImages: false),
    );
    await waitForPump(
      tester,
      () => sentFiles.isNotEmpty,
      reason: 'sendFileEvent',
    );
    await tester.pumpAndSettle();

    expect(resizeCalls, 0);
    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
  });

  testWidgets('一般設定の読み込み失敗時は既定値（自動リサイズ ON）にフォールバックして送信する', (tester) async {
    var resizeCalls = 0;
    final container = ProviderContainer(
      overrides: [
        generalSettingsProvider.overrideWith(
          () => _ControllableGeneralSettingsNotifier(
            () async => throw StateError('settings load failed'),
          ),
        ),
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          resizeCalls++;
          return (bytes: Uint8List.fromList([7, 7]), name: name);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachImage(tester, container, makeJpeg(100, 100));
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(resizeCalls, 1);
    expect(sentFiles.single.bytes, orderedEquals([7, 7]));
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(find.textContaining('送信できませんでした'), findsNothing);
  });

  testWidgets('リサイズ処理が例外を投げても元バイト列で送信しエラー通知しない', (tester) async {
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          throw StateError('resize failed');
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final pendingBytes = await attachImage(
      tester,
      container,
      makeJpeg(100, 100),
    );
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
    expect(find.textContaining('送信できませんでした'), findsNothing);
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('自動リサイズ ON で長辺 2048px 超の画像は縮小されて送信される', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final original = makeJpeg(2100, 100);
    await attachImage(tester, container, original);
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(sentFiles, hasLength(1));
    final decoded = img.decodeImage(sentFiles.single.bytes);
    expect(decoded, isNotNull);
    expect(decoded!.width, lessThanOrEqualTo(2048));
    expect(decoded.height, lessThanOrEqualTo(2048));
    expect(decoded.width, 2048);
  });

  testWidgets('自動リサイズ ON でも長辺 2048px 以下の画像は元バイト列のまま送信される', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final original = makeJpeg(320, 240);
    final pendingBytes = await attachImage(tester, container, original);
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
  });

  testWidgets('自動リサイズ OFF では長辺 2048px 超の画像もリサイズせず元バイト列のまま送信される', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1': '{"autoResizeUploadImages":false}',
    });
    var resizeCalls = 0;
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          resizeCalls++;
          return (bytes: Uint8List.fromList([0]), name: name);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final original = makeJpeg(2100, 100);
    final pendingBytes = await attachImage(tester, container, original);
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(resizeCalls, 0);
    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
  });

  testWidgets('複数添付は自動リサイズ ON で各ファイルを 2048px 指定でリサイズし順番に送信する', (tester) async {
    final resizedInputs = <Uint8List>[];
    final maxDimensions = <int>[];
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          resizedInputs.add(bytes);
          maxDimensions.add(maxDimension!);
          return (bytes: Uint8List.fromList([...bytes, 0xFF]), name: name);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.jpg', bytes: makeJpeg(120, 120)),
    ]);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final firstBytes = pending[0].bytes;
    final secondBytes = pending[1].bytes;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(maxDimensions, [2048, 2048]);
    expect(sentFiles.map((f) => f.name), ['first.jpg', 'second.jpg']);
    expect(resizedInputs[0], orderedEquals(firstBytes));
    expect(resizedInputs[1], orderedEquals(secondBytes));
    expect(sentFiles[0].bytes, orderedEquals([...firstBytes, 0xFF]));
    expect(sentFiles[1].bytes, orderedEquals([...secondBytes, 0xFF]));
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
  });

  testWidgets('複数添付で 2 件目の送信に失敗すると未送信の 2 件目と本文のみ復元され送信状態が解除される', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          return (bytes: Uint8List.fromList([...bytes, 0xEE]), name: name);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.jpg', bytes: makeJpeg(120, 120)),
    ]);
    final pendingBefore = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final sentFiles = mockSendFileEvents(failAtCall: 2);

    await tester.enterText(find.byKey(const Key('composer.input')), '添付付き本文');
    await tester.tap(find.byKey(const Key('composer.send')));
    await waitForPump(
      tester,
      () =>
          !container.read(composerUiProvider('!room:example.org')).sending &&
          container
              .read(composerUiProvider('!room:example.org'))
              .pending
              .isNotEmpty,
      reason: 'restore after failure',
    );
    await tester.pumpAndSettle();

    expect(sentFiles.map((f) => f.name), ['first.jpg']);
    final remaining = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(remaining.map((f) => f.name), ['second.jpg']);
    expect(remaining.single.bytes, orderedEquals(pendingBefore[1].bytes));
    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, '添付付き本文');
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(find.textContaining('送信できませんでした'), findsOneWidget);
  });

  testWidgets('リサイズ待機中に Composer を dispose しても送信せず例外も起きない', (tester) async {
    final resizeCompleter = Completer<Uint8List>();
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue(
          (
            bytes, {
            required name,
            required maxDimension,
            required convertJpegAndPngToWebp,
          }) async => (bytes: await resizeCompleter.future, name: name),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachImage(tester, container, makeJpeg(100, 100));
    final sentFiles = mockSendFileEvents();

    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pump();
    expect(resizeCompleter.isCompleted, isFalse);

    // リサイズ完了前に Composer を破棄する。
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          scaffoldMessengerKey: rootMessengerKey,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );

    resizeCompleter.complete(Uint8List.fromList([1, 2, 3]));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(sentFiles, isEmpty);
    verifyNever(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    );
  });

  testWidgets('送信中に別ルームへ切り替わっても例外なく完了する', (tester) async {
    final textCompleter = Completer<EventId?>();
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) => textCompleter.future);

    final room2 = MockRoom();
    configureMockRoom(room2, harness.client);
    when(() => room2.id).thenReturn(const RoomId('!room2:example.org'));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildComposerApp(container, room));
    await tester.enterText(
      find.byKey(const Key('composer.input')),
      '送信中にルーム切替',
    );
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pump();

    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isTrue,
    );

    // 同じ State を再利用して別ルームへ切り替える。
    await tester.pumpWidget(buildComposerApp(container, room2));
    await tester.pump();

    textCompleter.complete(const EventId(r'$sentText'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(
      container.read(composerUiProvider('!room2:example.org')).sending,
      isFalse,
    );
  });

  testWidgets(
    'リサイズ OFF + WebP ON で長辺 2048px 超の JPEG / PNG が原寸のまま WebP 変換されて送信される',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'general_settings.v1':
            '{"autoResizeUploadImages":false,"convertUploadImagesToWebp":true}',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await attachFiles(tester, [
        (name: 'large.jpg', bytes: makeJpeg(2100, 100)),
        (name: 'large.png', bytes: makePng(2100, 100)),
      ]);
      final sentFiles = mockSendFileEvents();

      await tapSendAndWait(tester, () => sentFiles.length == 2);

      expect(sentFiles.map((f) => f.name), ['large.webp', 'large.webp']);
      for (final f in sentFiles) {
        expect(f.mimeType, 'image/webp');
        expect(isWebp(f.bytes), isTrue);
        final decoded = img.decodeImage(f.bytes);
        expect(decoded, isNotNull);
        expect(decoded!.width, 2100);
        expect(decoded.height, 100);
      }
      expect(webpChunk(sentFiles[0].bytes), 'VP8 ');
      expect(webpChunk(sentFiles[1].bytes), 'VP8L');
    },
  );

  testWidgets(
    'リサイズ ON + WebP ON で長辺 2048px 超の JPEG / PNG が 1 パスで縮小・WebP 変換・.webp リネームされる',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'general_settings.v1': '{"convertUploadImagesToWebp":true}',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await attachFiles(tester, [
        (name: 'large.jpg', bytes: makeJpeg(2100, 100)),
        (name: 'large.png', bytes: makePng(2100, 100)),
      ]);
      final sentFiles = mockSendFileEvents();

      await tapSendAndWait(tester, () => sentFiles.length == 2);

      expect(sentFiles.map((f) => f.name), ['large.webp', 'large.webp']);
      for (final f in sentFiles) {
        expect(f.mimeType, 'image/webp');
        expect(isWebp(f.bytes), isTrue);
        final decoded = img.decodeImage(f.bytes);
        expect(decoded, isNotNull);
        expect(decoded!.width, 2048);
        expect(decoded.height, lessThanOrEqualTo(2048));
      }
      expect(webpChunk(sentFiles[0].bytes), 'VP8 ');
      expect(webpChunk(sentFiles[1].bytes), 'VP8L');
    },
  );

  testWidgets('リサイズ ON + WebP ON で長辺 2048px 以下の JPEG / PNG が原寸 WebP で送信される', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1': '{"convertUploadImagesToWebp":true}',
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'small.jpg', bytes: makeJpeg(320, 240)),
      (name: 'small.png', bytes: makePng(320, 240)),
    ]);
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(sentFiles.map((f) => f.name), ['small.webp', 'small.webp']);
    for (final f in sentFiles) {
      expect(f.mimeType, 'image/webp');
      expect(isWebp(f.bytes), isTrue);
      final decoded = img.decodeImage(f.bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 320);
      expect(decoded.height, 240);
    }
  });

  testWidgets('APNG と非画像ファイルは WebP ON でもファイル名・バイト列そのままで送信される', (tester) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1': '{"convertUploadImagesToWebp":true}',
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'anim.png', bytes: makeApng(100, 100)),
      (name: 'note.txt', bytes: Uint8List.fromList([1, 2, 3, 4])),
    ]);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(sentFiles.map((f) => f.name), ['anim.png', 'note.txt']);
    expect(sentFiles[0].bytes, orderedEquals(pending[0].bytes));
    expect(sentFiles[1].bytes, orderedEquals(pending[1].bytes));
  });

  testWidgets('WebP 変換が例外を投げても警告ログを出して元のバイト列・元のファイル名で送信を継続する', (tester) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1': '{"convertUploadImagesToWebp":true}',
    });
    final records = <lg.LogRecord>[];
    final sub = lg.Logger('chat').onRecord.listen(records.add);
    addTearDown(sub.cancel);
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          throw StateError('webp failed');
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachImage(tester, container, makeJpeg(100, 100), name: 'photo.jpg');
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending
        .single;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(sentFiles.single.name, 'photo.jpg');
    expect(sentFiles.single.bytes, orderedEquals(pending.bytes));
    expect(
      records.any(
        (r) =>
            r.level == lg.Level.WARNING &&
            r.message.contains('画像の前処理に失敗したため元の画像を送信します'),
      ),
      isTrue,
    );
    expect(find.textContaining('送信できませんでした'), findsNothing);
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('リサイズ OFF + WebP OFF では画像プロセッサーが呼ばれず元のまま送信される', (tester) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1':
          '{"autoResizeUploadImages":false,"convertUploadImagesToWebp":false}',
    });
    var processorCalls = 0;
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          processorCalls++;
          return (bytes: Uint8List.fromList([0]), name: 'processed-$name');
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.png', bytes: makePng(120, 120)),
    ]);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(processorCalls, 0);
    expect(sentFiles.map((f) => f.name), ['first.jpg', 'second.png']);
    expect(sentFiles[0].bytes, orderedEquals(pending[0].bytes));
    expect(sentFiles[1].bytes, orderedEquals(pending[1].bytes));
  });

  testWidgets('リサイズ ON + WebP OFF では各ファイルを 1 回ずつ 2048px・WebP 変換なしで処理して送信する', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1':
          '{"autoResizeUploadImages":true,"convertUploadImagesToWebp":false}',
    });
    final calls = <({String name, int? maxDimension, bool convert})>[];
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          calls.add((
            name: name,
            maxDimension: maxDimension,
            convert: convertJpegAndPngToWebp,
          ));
          return (
            bytes: Uint8List.fromList([...bytes, 0xAA]),
            name: 'processed-$name',
          );
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.png', bytes: makePng(120, 120)),
    ]);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(calls, hasLength(2));
    expect(calls.map((c) => c.name), ['first.jpg', 'second.png']);
    for (final c in calls) {
      expect(c.maxDimension, kDefaultMaxImageDimension);
      expect(c.convert, isFalse);
    }
    expect(sentFiles.map((f) => f.name), [
      'processed-first.jpg',
      'processed-second.png',
    ]);
    expect(sentFiles[0].bytes, orderedEquals([...pending[0].bytes, 0xAA]));
    expect(sentFiles[1].bytes, orderedEquals([...pending[1].bytes, 0xAA]));
  });

  testWidgets('リサイズ OFF + WebP ON では各ファイルを 1 回ずつ最大辺指定なし・WebP 変換ありで処理して送信する', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1':
          '{"autoResizeUploadImages":false,"convertUploadImagesToWebp":true}',
    });
    final calls = <({String name, int? maxDimension, bool convert})>[];
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          calls.add((
            name: name,
            maxDimension: maxDimension,
            convert: convertJpegAndPngToWebp,
          ));
          final stem = name.substring(0, name.lastIndexOf('.'));
          return (
            bytes: Uint8List.fromList([...bytes, 0xBB]),
            name: '$stem.webp',
          );
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.png', bytes: makePng(120, 120)),
    ]);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(calls, hasLength(2));
    expect(calls.map((c) => c.name), ['first.jpg', 'second.png']);
    for (final c in calls) {
      expect(c.maxDimension, isNull);
      expect(c.convert, isTrue);
    }
    expect(sentFiles.map((f) => f.name), ['first.webp', 'second.webp']);
    expect(sentFiles[0].bytes, orderedEquals([...pending[0].bytes, 0xBB]));
    expect(sentFiles[1].bytes, orderedEquals([...pending[1].bytes, 0xBB]));
  });

  testWidgets('リサイズ ON + WebP ON では各ファイルを 1 回ずつ 2048px・WebP 変換ありで処理して送信する', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1':
          '{"autoResizeUploadImages":true,"convertUploadImagesToWebp":true}',
    });
    final calls = <({String name, int? maxDimension, bool convert})>[];
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          calls.add((
            name: name,
            maxDimension: maxDimension,
            convert: convertJpegAndPngToWebp,
          ));
          final stem = name.substring(0, name.lastIndexOf('.'));
          return (
            bytes: Uint8List.fromList([...bytes, 0xCC]),
            name: '$stem.webp',
          );
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.png', bytes: makePng(120, 120)),
    ]);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(calls, hasLength(2));
    expect(calls.map((c) => c.name), ['first.jpg', 'second.png']);
    for (final c in calls) {
      expect(c.maxDimension, kDefaultMaxImageDimension);
      expect(c.convert, isTrue);
    }
    expect(sentFiles.map((f) => f.name), ['first.webp', 'second.webp']);
    expect(sentFiles[0].bytes, orderedEquals([...pending[0].bytes, 0xCC]));
    expect(sentFiles[1].bytes, orderedEquals([...pending[1].bytes, 0xCC]));
  });

  testWidgets('複数添付で 1 件目の WebP 変換だけ例外になっても 1 件目は元のまま・2 件目は変換結果で順番に送信する', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1': '{"convertUploadImagesToWebp":true}',
    });
    final records = <lg.LogRecord>[];
    final sub = lg.Logger('chat').onRecord.listen(records.add);
    addTearDown(sub.cancel);
    var processorCalls = 0;
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          processorCalls++;
          if (processorCalls == 1) {
            throw StateError('first conversion failed');
          }
          final stem = name.substring(0, name.lastIndexOf('.'));
          return (
            bytes: Uint8List.fromList([...bytes, 0xDD]),
            name: '$stem.webp',
          );
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.jpg', bytes: makeJpeg(120, 120)),
    ]);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(processorCalls, 2);
    expect(sentFiles.map((f) => f.name), ['first.jpg', 'second.webp']);
    expect(sentFiles[0].bytes, orderedEquals(pending[0].bytes));
    expect(sentFiles[1].bytes, orderedEquals([...pending[1].bytes, 0xDD]));
    expect(
      records.any(
        (r) =>
            r.level == lg.Level.WARNING &&
            r.message.contains('画像の前処理に失敗したため元の画像を送信します (first.jpg)'),
      ),
      isTrue,
    );
    expect(find.textContaining('送信できませんでした'), findsNothing);
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('1 件目の送信待機中に Composer を dispose すると 2 件目の画像処理と送信を行わない', (
    tester,
  ) async {
    var processorCalls = 0;
    var sendCalls = 0;
    final firstSendCompleter = Completer<EventId?>();
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((invocation) {
      sendCalls++;
      if (sendCalls == 1) return firstSendCompleter.future;
      return Future.value(EventId('\$sent$sendCalls'));
    });
    final container = ProviderContainer(
      overrides: [
        uploadImageProcessorProvider.overrideWithValue((
          bytes, {
          required name,
          required maxDimension,
          required convertJpegAndPngToWebp,
        }) async {
          processorCalls++;
          return (bytes: bytes, name: name);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.jpg', bytes: makeJpeg(120, 120)),
    ]);

    await tester.tap(find.byKey(const Key('composer.send')));
    await waitForPump(
      tester,
      () => sendCalls == 1,
      reason: 'first sendFileEvent',
    );
    expect(processorCalls, 1);

    // 1 件目の送信待機中に Composer を破棄する。
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          scaffoldMessengerKey: rootMessengerKey,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );

    firstSendCompleter.complete(const EventId(r'$first'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(processorCalls, 1);
    expect(sendCalls, 1);
  });

  test('既定の uploadImageProcessorProvider は破損・非画像データをそのまま返す', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final process = container.read(uploadImageProcessorProvider);
    final samples = [
      Uint8List.fromList([1, 2, 3, 4]),
      Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        1,
        2,
        3,
      ]),
    ];
    for (final bytes in samples) {
      final result = await process(
        bytes,
        name: 'broken.png',
        maxDimension: kDefaultMaxImageDimension,
        convertJpegAndPngToWebp: true,
      );
      expect(result.bytes, orderedEquals(bytes));
      expect(result.name, 'broken.png');
    }
  });
}
