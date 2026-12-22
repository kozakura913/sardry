// Issue #113: 画像の自動読み込み条件・モバイル回線判定・容量表示付き手動読み込みのテスト。

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file/file.dart' as pfile;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/chat/attachment_cache.dart';
import 'package:sardry/features/chat/attachments.dart';
import 'package:sardry/features/settings/general_settings.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sardry/platform/network_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockEvent extends Mock implements Event {}

final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class _FakeCacheManager extends Fake implements BaseCacheManager {
  _FakeCacheManager(this.directory);

  final Directory directory;
  final entries = <String, FileInfo>{};

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) async => entries[key];

  @override
  Future<pfile.File> putFile(
    String url,
    Uint8List fileBytes, {
    String? key,
    String? eTag,
    Duration maxAge = const Duration(days: 30),
    String fileExtension = 'file',
  }) async {
    final cacheKey = key ?? url;
    final safeName = cacheKey.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File('${directory.path}/$safeName.$fileExtension');
    file.writeAsBytesSync(fileBytes, flush: true);
    final cached = const LocalFileSystem().file(file.path);
    entries[cacheKey] = FileInfo(
      cached,
      FileSource.Cache,
      DateTime.now().add(maxAge),
      url,
    );
    return cached;
  }

  @override
  Future<void> removeFile(String key) async {
    entries.remove(key);
  }
}

class _FixedGeneralSettingsNotifier extends GeneralSettingsNotifier {
  _FixedGeneralSettingsNotifier(this._initial);
  final GeneralSettings _initial;

  @override
  Future<GeneralSettings> build() async => _initial;
}

MatrixFile _imageFile(String name) =>
    MatrixFile(bytes: _pngBytes, name: name, mimeType: 'image/png');

_MockEvent _imageEvent(
  String eventId, {
  bool hasThumbnail = false,
  Map<String, Object?> info = const {},
}) {
  final event = _MockEvent();
  when(() => event.eventId).thenReturn(EventId(eventId));
  when(() => event.roomId).thenReturn(const RoomId('!room:example.org'));
  when(() => event.messageType).thenReturn(MessageTypes.Image);
  when(() => event.hasThumbnail).thenReturn(hasThumbnail);
  when(() => event.infoMap).thenReturn(info);
  when(() => event.content).thenReturn(const <String, Object?>{});
  when(() => event.body).thenReturn('photo.png');
  when(() => event.isAttachmentEncrypted).thenReturn(false);
  return event;
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() predicate) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump();
    if (predicate()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  group('isMobileConnectivity', () {
    test('モバイル回線のみ（VPN 併用含む）のとき true を返す', () {
      expect(isMobileConnectivity([ConnectivityResult.mobile]), isTrue);
      expect(
        isMobileConnectivity([
          ConnectivityResult.mobile,
          ConnectivityResult.vpn,
        ]),
        isTrue,
      );
    });

    test('Wi-Fi / Ethernet があるときやオフライン時は false を返す', () {
      expect(isMobileConnectivity([ConnectivityResult.wifi]), isFalse);
      expect(
        isMobileConnectivity([
          ConnectivityResult.wifi,
          ConnectivityResult.mobile,
        ]),
        isFalse,
      );
      expect(
        isMobileConnectivity([
          ConnectivityResult.ethernet,
          ConnectivityResult.mobile,
        ]),
        isFalse,
      );
      expect(isMobileConnectivity([ConnectivityResult.none]), isFalse);
      expect(isMobileConnectivity(const []), isFalse);
    });
  });

  group('shouldAutoLoadImage', () {
    test('モードとモバイル回線状態に応じて正しく判定する', () {
      expect(
        shouldAutoLoadImage(
          mode: ImageAutoLoadMode.always,
          isMobileNetwork: true,
        ),
        isTrue,
      );
      expect(
        shouldAutoLoadImage(
          mode: ImageAutoLoadMode.always,
          isMobileNetwork: null,
        ),
        isTrue,
      );
      expect(
        shouldAutoLoadImage(
          mode: ImageAutoLoadMode.wifiOnly,
          isMobileNetwork: false,
        ),
        isTrue,
      );
      expect(
        shouldAutoLoadImage(
          mode: ImageAutoLoadMode.wifiOnly,
          isMobileNetwork: true,
        ),
        isFalse,
      );
      expect(
        shouldAutoLoadImage(
          mode: ImageAutoLoadMode.wifiOnly,
          isMobileNetwork: null,
        ),
        isFalse,
      );
      expect(
        shouldAutoLoadImage(
          mode: ImageAutoLoadMode.never,
          isMobileNetwork: false,
        ),
        isFalse,
      );
    });
  });

  group('imageAttachmentByteSize', () {
    test('サムネイルありの場合は thumbnail_info.size を優先し、無ければ info.size にフォールバックする', () {
      final withThumbSize = _imageEvent(
        r'$t1',
        hasThumbnail: true,
        info: {
          'size': 2500000,
          'thumbnail_info': {'size': 45000},
        },
      );
      expect(imageAttachmentByteSize(withThumbSize, thumbnail: true), 45000);
      expect(imageAttachmentByteSize(withThumbSize, thumbnail: false), 2500000);

      final withoutThumbSize = _imageEvent(
        r'$t2',
        hasThumbnail: true,
        info: {
          'size': 1500000,
          'thumbnail_info': {'w': 320, 'h': 240},
        },
      );
      expect(
        imageAttachmentByteSize(withoutThumbSize, thumbnail: true),
        1500000,
      );
    });

    test('サムネイルなしの場合は info.size を返し、不明・0 以下は null を返す', () {
      final full = _imageEvent(r'$f1', info: {'size': 512000});
      expect(imageAttachmentByteSize(full, thumbnail: true), 512000);

      final unknown = _imageEvent(r'$f2', info: const {});
      expect(imageAttachmentByteSize(unknown, thumbnail: true), isNull);

      final zero = _imageEvent(r'$f3', info: const {'size': 0});
      expect(imageAttachmentByteSize(zero, thumbnail: true), isNull);

      final negative = _imageEvent(r'$f4', info: const {'size': -10});
      expect(imageAttachmentByteSize(negative, thumbnail: true), isNull);

      final invalidType = _imageEvent(
        r'$f5',
        hasThumbnail: true,
        info: const {
          'size': '1024',
          'thumbnail_info': {'size': true},
        },
      );
      expect(imageAttachmentByteSize(invalidType, thumbnail: true), isNull);
    });
  });

  group('formatBytes', () {
    test('0 バイトは 0 B を返し、null・負数は空文字を返す', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(512), '512 B');
      expect(formatBytes(null), '');
      expect(formatBytes(-1), '');
    });

    test('KB・MB・GB を桁区切りして返す', () {
      expect(formatBytes(1536), '2 KB');
      expect(formatBytes(12 * 1024 * 1024 + 300 * 1024), '12.3 MB');
      expect(formatBytes(1536 * 1024 * 1024), '1.5 GB');
      expect(formatBytes(1024 * 1024 * 1024), '1.0 GB');
    });
  });

  group('AttachmentView 自動読み込み制御と手動表示', () {
    late Directory tempDir;
    late _FakeCacheManager manager;
    late AttachmentCache cache;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      tempDir = Directory.systemTemp.createTempSync('sardry_autoload_test_');
      manager = _FakeCacheManager(tempDir);
      cache = AttachmentCache(cacheManagerFactory: () => manager);
      AttachmentCache.instance = cache;
    });

    tearDown(() {
      resetAttachmentCacheForTest();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<ProviderContainer> pumpAttachment(
      WidgetTester tester, {
      required Event event,
      required ImageAutoLoadMode mode,
      required Stream<List<ConnectivityResult>?> connectivityStream,
    }) async {
      final container = ProviderContainer(
        overrides: [
          generalSettingsProvider.overrideWith(
            () => _FixedGeneralSettingsNotifier(
              GeneralSettings(imageAutoLoadMode: mode),
            ),
          ),
          networkConnectivityProvider.overrideWith((_) => connectivityStream),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: AttachmentView(event: event)),
          ),
        ),
      );
      return container;
    }

    testWidgets('wifiOnly + モバイル回線では自動ダウンロードせず容量付き「表示する」ボタンを出し、押下で読み込む', (
      tester,
    ) async {
      final event = _imageEvent(
        r'$mobileWithSize',
        info: const {'size': 1572864, 'w': 800, 'h': 600},
      );
      var downloads = 0;
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async {
            downloads++;
            return _imageFile('photo.png');
          });

      await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.wifiOnly,
        connectivityStream: Stream.value([ConnectivityResult.mobile]),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$mobileWithSize'))
            .evaluate()
            .isNotEmpty,
      );

      expect(downloads, 0);
      expect(find.byType(Image), findsNothing);
      expect(
        find.text(l10n.chatImageLoadButtonWithSize('1.5 MB')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key(r'chat.imageLoadButton.$mobileWithSize')),
      );
      await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);

      expect(downloads, 1);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('容量が特定できない場合は容量を付けずに「表示する」ボタンを表示する', (tester) async {
      final event = _imageEvent(r'$noSize', info: const {});
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async => _imageFile('photo.png'));

      await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.never,
        connectivityStream: Stream.value([ConnectivityResult.wifi]),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$noSize'))
            .evaluate()
            .isNotEmpty,
      );

      expect(find.text(l10n.chatImageLoadButton), findsOneWidget);
      verifyNever(
        () => event.downloadAndDecryptAttachment(getThumbnail: false),
      );
    });

    testWidgets('キャッシュ済み画像はモバイル回線 + wifiOnly でもダウンロードせずに即表示する', (tester) async {
      final event = _imageEvent(
        r'$alreadyCached',
        info: const {'size': 500000},
      );
      var downloads = 0;
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async {
            downloads++;
            return _imageFile('cached.png');
          });

      // 事前にキャッシュへ保存する（1 回だけダウンロード）。
      await cache.load(event, thumbnail: false);
      expect(downloads, 1);

      await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.wifiOnly,
        connectivityStream: Stream.value([ConnectivityResult.mobile]),
      );
      await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);

      expect(find.byType(Image), findsOneWidget);
      expect(
        find.byKey(const Key(r'chat.imageLoadButton.$alreadyCached')),
        findsNothing,
      );
      expect(downloads, 1);
    });

    testWidgets('always 設定ではモバイル回線でも自動で読み込む', (tester) async {
      final event = _imageEvent(r'$alwaysMobile', info: const {'size': 102400});
      var downloads = 0;
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async {
            downloads++;
            return _imageFile('auto.png');
          });

      await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.always,
        connectivityStream: Stream.value([ConnectivityResult.mobile]),
      );
      await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);

      expect(downloads, 1);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('wifiOnly でモバイル回線から Wi-Fi へ切り替わると自動で読み込まれる', (tester) async {
      final event = _imageEvent(r'$switchToWifi', info: const {'size': 204800});
      var downloads = 0;
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async {
            downloads++;
            return _imageFile('wifi.png');
          });

      final controller = StreamController<List<ConnectivityResult>>();
      addTearDown(controller.close);
      controller.add([ConnectivityResult.mobile]);

      await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.wifiOnly,
        connectivityStream: controller.stream,
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$switchToWifi'))
            .evaluate()
            .isNotEmpty,
      );
      expect(downloads, 0);

      controller.add([ConnectivityResult.wifi]);
      await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);
      expect(downloads, 1);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('小サイズ画像や横長バナーでもオーバーフローせずプレースホルダーを表示する', (tester) async {
      final banner = _imageEvent(
        r'$banner',
        info: const {'size': 129394278, 'w': 360, 'h': 40},
      );
      when(() => banner.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async => _imageFile('banner.png'));

      await pumpAttachment(
        tester,
        event: banner,
        mode: ImageAutoLoadMode.never,
        connectivityStream: Stream.value([ConnectivityResult.wifi]),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$banner'))
            .evaluate()
            .isNotEmpty,
      );

      expect(tester.takeException(), isNull);
      expect(
        find.text(l10n.chatImageLoadButtonWithSize('123.4 MB')),
        findsOneWidget,
      );
    });

    testWidgets('表示中に設定を never から always に変更すると自動で読み込みが始まる', (tester) async {
      final event = _imageEvent(r'$settingChange', info: const {'size': 50000});
      var downloads = 0;
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async {
            downloads++;
            return _imageFile('auto.png');
          });

      final container = await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.never,
        connectivityStream: Stream.value([ConnectivityResult.wifi]),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$settingChange'))
            .evaluate()
            .isNotEmpty,
      );
      expect(downloads, 0);

      await container
          .read(generalSettingsProvider.notifier)
          .change(
            (s) => s.copyWith(imageAutoLoadMode: ImageAutoLoadMode.always),
          );
      await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);
      expect(downloads, 1);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('didUpdateWidget で別イベントに切り替わると手動読み込み状態がリセットされる', (
      tester,
    ) async {
      final event1 = _imageEvent(r'$ev1', info: const {'size': 10240});
      final event2 = _imageEvent(r'$ev2', info: const {'size': 20480});
      when(() => event1.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async => _imageFile('ev1.png'));
      when(() => event2.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async => _imageFile('ev2.png'));

      final container = ProviderContainer(
        overrides: [
          generalSettingsProvider.overrideWith(
            () => _FixedGeneralSettingsNotifier(
              const GeneralSettings(imageAutoLoadMode: ImageAutoLoadMode.never),
            ),
          ),
          networkConnectivityProvider.overrideWith(
            (_) => Stream.value([ConnectivityResult.wifi]),
          ),
        ],
      );
      addTearDown(container.dispose);

      Widget buildApp(Event event) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: AttachmentView(event: event)),
        ),
      );

      await tester.pumpWidget(buildApp(event1));
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$ev1'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.tap(find.byKey(const Key(r'chat.imageLoadButton.$ev1')));
      await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);

      // 別イベントへ差し替えると未読み込みのプレースホルダーに戻る。
      await tester.pumpWidget(buildApp(event2));
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$ev2'))
            .evaluate()
            .isNotEmpty,
      );
      expect(find.byType(Image), findsNothing);
      verifyNever(
        () => event2.downloadAndDecryptAttachment(getThumbnail: false),
      );
    });

    testWidgets('wifiOnly で回線判定エラー時は自動ダウンロードせず手動表示ボタンを出す', (tester) async {
      final event = _imageEvent(r'$netError', info: const {'size': 65536});
      var downloads = 0;
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async {
            downloads++;
            return _imageFile('err.png');
          });

      await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.wifiOnly,
        connectivityStream: Stream.error(Exception('connectivity failed')),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$netError'))
            .evaluate()
            .isNotEmpty,
      );

      expect(downloads, 0);
      expect(
        find.text(l10n.chatImageLoadButtonWithSize('64 KB')),
        findsOneWidget,
      );
    });

    testWidgets('読み込み失敗後に再試行ボタンで再読み込みできる', (tester) async {
      final event = _imageEvent(r'$retryManual', info: const {'size': 32768});
      var downloads = 0;
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async {
            downloads++;
            if (downloads == 1) throw Exception('temporary network error');
            return _imageFile('ok.png');
          });

      await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.never,
        connectivityStream: Stream.value([ConnectivityResult.wifi]),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$retryManual'))
            .evaluate()
            .isNotEmpty,
      );

      await tester.tap(
        find.byKey(const Key(r'chat.imageLoadButton.$retryManual')),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageRetryButton.$retryManual'))
            .evaluate()
            .isNotEmpty,
      );
      expect(downloads, 1);
      expect(find.text(l10n.chatAttachmentLoadFailed), findsOneWidget);

      await tester.tap(
        find.byKey(const Key(r'chat.imageRetryButton.$retryManual')),
      );
      await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);
      expect(downloads, 2);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('wifiOnly + モバイルで手動読み込み失敗後、Wi-Fi へ切り替わると自動で再読み込みされる', (
      tester,
    ) async {
      final event = _imageEvent(r'$retryOnWifi', info: const {'size': 40960});
      var downloads = 0;
      when(() => event.downloadAndDecryptAttachment(getThumbnail: false))
          .thenAnswer((_) async {
            downloads++;
            if (downloads == 1) throw Exception('mobile timeout');
            return _imageFile('recovered.png');
          });

      final controller = StreamController<List<ConnectivityResult>>();
      addTearDown(controller.close);
      controller.add([ConnectivityResult.mobile]);

      await pumpAttachment(
        tester,
        event: event,
        mode: ImageAutoLoadMode.wifiOnly,
        connectivityStream: controller.stream,
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageLoadButton.$retryOnWifi'))
            .evaluate()
            .isNotEmpty,
      );

      await tester.tap(
        find.byKey(const Key(r'chat.imageLoadButton.$retryOnWifi')),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const Key(r'chat.imageRetryButton.$retryOnWifi'))
            .evaluate()
            .isNotEmpty,
      );
      expect(downloads, 1);

      controller.add([ConnectivityResult.wifi]);
      await _pumpUntil(tester, () => find.byType(Image).evaluate().isNotEmpty);
      expect(downloads, 2);
      expect(find.byType(Image), findsOneWidget);
    });
  });
}
