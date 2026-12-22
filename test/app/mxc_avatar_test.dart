// MxcImage 再試行・MvAvatar プロフィールフォールバック・音声参加者プロフィール更新（Issue #24）のテスト。

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/session_reset.dart';
import 'package:sardry/app/widgets/mv_avatar.dart';
import 'package:sardry/app/widgets/mxc_image.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/core/image_disk_cache.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../chat/attachment_cache_test_helpers.dart';

class _MockClient extends Mock implements Client {}

class _RecordingCacheManager extends Fake implements CacheManager {
  final removed = <String>[];

  @override
  Future<void> removeFile(String key) async {
    removed.add(key);
  }

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => const Stream<FileResponse>.empty();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    registerFallbackValue(const UserId('@fallback:example.org'));
  });

  setUp(() {
    clearMxcThumbCache();
    useFakeAttachmentCache();
  });

  group('MxcImage', () {
    testWidgets('サムネイル URI 解決の初回失敗はキャッシュされず、自動リトライで表示される', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var resolveCalls = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/abc'),
                size: 40,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async {
                  resolveCalls++;
                  if (resolveCalls == 1) throw Exception('504');
                  return Uri.parse('https://example.org/media/abc');
                },
                imageBuilder: (_, url, _, _, _, _) => Text('IMG:$url'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(resolveCalls, 1);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      expect(resolveCalls, 2);
      expect(find.text('IMG:https://example.org/media/abc'), findsOneWidget);
    });

    testWidgets('画像取得エラー (401/404/504) 後に自動リトライし成功する', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var renderCount = 0;
      final evicted = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/xyz'),
                size: 40,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                evictCache: (url, {cacheKey}) async =>
                    evicted.add(cacheKey ?? url),
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/xyz'),
                imageBuilder: (_, url, _, _, fallback, onError) {
                  renderCount++;
                  if (renderCount == 1) {
                    onError();
                    return fallback;
                  }
                  return Text('LOADED:$url');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(evicted, hasLength(1));
      expect(renderCount, greaterThanOrEqualTo(2));
      expect(find.text('LOADED:https://example.org/media/xyz'), findsOneWidget);
    });

    testWidgets('親の再ビルドではバックオフをバイパスせず maxRetries で停止する', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var resolveCalls = 0;
      Widget buildTree(int tick) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Text('tick:$tick'),
                MxcImage(
                  uri: Uri.parse('mxc://example.org/always_fail'),
                  size: 40,
                  placeholder: const Text('FALLBACK'),
                  retryDelay: (_) => const Duration(milliseconds: 50),
                  resolveUri: (_, _, _) async {
                    resolveCalls++;
                    throw Exception('fail');
                  },
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree(0));
      await tester.pump();
      expect(resolveCalls, 1);

      // バックオフ待機中に親が再ビルドされても即座に再実行されない
      await tester.pumpWidget(buildTree(1));
      await tester.pump();
      expect(resolveCalls, 1);

      // maxRetries (3回) 分リトライして合計 4 回で停止する
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump();
      }
      expect(resolveCalls, 1 + MxcImage.maxRetries);
    });

    testWidgets('accessToken が null から非 null に変わると即座に再試行される', (tester) async {
      final client = _MockClient();
      String? token;
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenAnswer((_) => token);

      var renderCount = 0;
      Widget buildTree() => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: Uri.parse('mxc://example.org/auth_retry'),
              size: 40,
              placeholder: const Text('FALLBACK'),
              retryDelay: (_) => const Duration(seconds: 30),
              evictCache: (_, {cacheKey}) async {},
              resolveUri: (_, _, _) async =>
                  Uri.parse('https://example.org/media/auth_retry'),
              imageBuilder: (_, url, _, headers, fallback, onError) {
                renderCount++;
                if (headers['authorization'] == null) {
                  onError();
                  return fallback;
                }
                return Text('OK:${headers['authorization']}');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree());
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(renderCount, 1);

      // トークンが設定されると 30 秒待たずに即座に再描画・成功する
      token = 'fresh_token';
      await tester.pumpWidget(buildTree());
      await tester.pump();
      expect(find.text('OK:Bearer fresh_token'), findsOneWidget);
    });

    testWidgets('空 URI が返った場合はキャッシュせずリトライで成功する', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var calls = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/empty_first'),
                size: 40,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async {
                  calls++;
                  if (calls == 1) return Uri();
                  return Uri.parse('https://example.org/media/ok');
                },
                imageBuilder: (_, url, _, _, _, _) => Text('IMG:$url'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(calls, 2);
      expect(find.text('IMG:https://example.org/media/ok'), findsOneWidget);
    });

    testWidgets('thumbnailMethod と animated でキャッシュキーが分かれる', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      final keys = <String>[];
      Widget image(ThumbnailMethod method, bool animated) => MxcImage(
        uri: Uri.parse('mxc://example.org/shared'),
        size: 20,
        thumbnailMethod: method,
        animated: animated,
        resolveUri: (_, _, _) async =>
            Uri.parse('https://example.org/media/shared'),
        imageBuilder: (_, url, cacheKey, _, _, _) {
          keys.add(cacheKey);
          return Text(cacheKey);
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  image(ThumbnailMethod.crop, false),
                  image(ThumbnailMethod.scale, false),
                  image(ThumbnailMethod.scale, true),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(keys.toSet(), hasLength(3));
      expect(keys.any((k) => k.contains('#crop')), isTrue);
      expect(keys.any((k) => k.contains('#scale')), isTrue);
      expect(keys.any((k) => k.contains('-animated')), isTrue);
    });

    testWidgets('animated はサムネイル URI に animated=true を付ける', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.authenticatedMediaSupported())
          .thenAnswer((_) async => false);

      String? requested;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/emoji'),
                size: 20,
                thumbnailMethod: ThumbnailMethod.scale,
                animated: true,
                imageBuilder: (_, url, _, _, _, _) {
                  requested = url;
                  return Text(url);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(requested, isNotNull);
      final query = Uri.parse(requested!).queryParameters;
      expect(query['animated'], 'true');
      expect(query['method'], 'scale');
    });

    testWidgets('cacheManager を渡すとエラー時のキャッシュ削除に removeFile を使う', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      final manager = _RecordingCacheManager();
      var renderCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/cached'),
                size: 40,
                cacheManager: manager,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/cached'),
                imageBuilder: (_, url, cacheKey, _, fallback, onError) {
                  renderCount++;
                  if (renderCount == 1) {
                    onError();
                    return fallback;
                  }
                  return Text('LOADED:$cacheKey');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(manager.removed, hasLength(1));
      expect(manager.removed.single, contains('mxc://example.org/cached@'));
      expect(find.textContaining('LOADED:'), findsOneWidget);
    });

    testWidgets('cacheManager 未指定時は ImageDiskCache のマネージャを使う', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      final manager = _RecordingCacheManager();
      ImageDiskCache.instance = ImageDiskCache(
        cacheManagerFactory: () => manager,
      );
      addTearDown(resetImageDiskCacheForTest);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/default_cache'),
                size: 40,
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/default_cache'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.cacheManager, same(manager));

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('cacheManager 未指定時のエラー eviction は ImageDiskCache のマネージャに向く', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      final manager = _RecordingCacheManager();
      ImageDiskCache.instance = ImageDiskCache(
        cacheManagerFactory: () => manager,
      );
      addTearDown(resetImageDiskCacheForTest);
      var renderCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/default_evict'),
                size: 40,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/default_evict'),
                imageBuilder: (_, url, cacheKey, _, fallback, onError) {
                  renderCount++;
                  if (renderCount == 1) {
                    onError();
                    return fallback;
                  }
                  return Text('LOADED:$cacheKey');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(manager.removed, hasLength(1));
      expect(
        manager.removed.single,
        contains('mxc://example.org/default_evict@'),
      );
      expect(find.textContaining('LOADED:'), findsOneWidget);
    });

    testWidgets('同じ cacheKey でも別の cacheManager なら重複排除しない', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      final firstManager = _RecordingCacheManager();
      final secondManager = _RecordingCacheManager();
      final errored = <_RecordingCacheManager>{};

      Widget image(_RecordingCacheManager manager) => MxcImage(
        uri: Uri.parse('mxc://example.org/shared-evict'),
        size: 40,
        cacheManager: manager,
        placeholder: const Text('FALLBACK'),
        retryDelay: (_) => const Duration(milliseconds: 50),
        resolveUri: (_, _, _) async =>
            Uri.parse('https://example.org/media/shared-evict'),
        imageBuilder: (_, url, cacheKey, _, fallback, onError) {
          if (errored.add(manager)) onError();
          return fallback;
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [image(firstManager), image(secondManager)],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      expect(firstManager.removed, hasLength(1));
      expect(secondManager.removed, hasLength(1));
      expect(firstManager.removed.single, secondManager.removed.single);
    });

    testWidgets('uri 切替の待機中に古い URL が新しい cacheKey で渡されない', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      final secondCompleter = Completer<Uri>();
      final calls = <(String url, String cacheKey)>[];

      Widget buildTree(Uri uri) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: uri,
              size: 22,
              placeholder: const Text('FALLBACK'),
              resolveUri: (_, target, _) {
                if (target.path == '/first') {
                  return Future.value(
                    Uri.parse('https://example.org/media/first'),
                  );
                }
                return secondCompleter.future;
              },
              imageBuilder: (_, url, cacheKey, _, _, _) {
                calls.add((url, cacheKey));
                return Text('IMG:$url');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree(Uri.parse('mxc://example.org/first')));
      await tester.pump();
      expect(find.text('IMG:https://example.org/media/first'), findsOneWidget);
      expect(calls, hasLength(1));
      expect(calls.single.$1, 'https://example.org/media/first');
      expect(calls.single.$2, startsWith('mxc://example.org/first@'));

      // 同一 MxcImage インスタンスの uri を未完了 Future の別画像へ差し替える。
      await tester.pumpWidget(buildTree(Uri.parse('mxc://example.org/second')));
      expect(find.text('FALLBACK'), findsOneWidget);
      // 待機中に古い URL + 新しい cacheKey で imageBuilder が呼ばれてはいけない。
      expect(calls, hasLength(1));

      secondCompleter.complete(Uri.parse('https://example.org/media/second'));
      await tester.pumpAndSettle();
      expect(find.text('IMG:https://example.org/media/second'), findsOneWidget);
      expect(calls, hasLength(2));
      expect(calls.last.$1, 'https://example.org/media/second');
      expect(calls.last.$2, startsWith('mxc://example.org/second@'));
    });

    testWidgets('uri 切替先がエラーになっても前の画像を表示し続けない', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      final secondCompleter = Completer<Uri>();
      final calls = <(String url, String cacheKey)>[];

      Widget buildTree(Uri uri) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: uri,
              size: 22,
              placeholder: const Text('FALLBACK'),
              retryDelay: (_) => const Duration(seconds: 30),
              resolveUri: (_, target, _) {
                if (target.path == '/first') {
                  return Future.value(
                    Uri.parse('https://example.org/media/first'),
                  );
                }
                return secondCompleter.future;
              },
              imageBuilder: (_, url, cacheKey, _, _, _) {
                calls.add((url, cacheKey));
                return Text('IMG:$url');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree(Uri.parse('mxc://example.org/first')));
      await tester.pump();
      expect(find.text('IMG:https://example.org/media/first'), findsOneWidget);
      expect(calls, hasLength(1));

      await tester.pumpWidget(buildTree(Uri.parse('mxc://example.org/broken')));
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(calls, hasLength(1));

      secondCompleter.completeError(Exception('404'));
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(calls, hasLength(1));
    });
  });

  group('userAvatarFallbackProvider / MvAvatar', () {
    test('プロフィール取得失敗は永続キャッシュされず次回再試行で成功する', () async {
      final client = _MockClient();
      var calls = 0;
      when(
        () => client.getProfileFromUserId(const UserId('@alice:example.org')),
      ).thenAnswer((_) async {
        calls++;
        if (calls == 1) throw Exception('temporary error');
        return Profile(
          userId: const UserId('@alice:example.org'),
          avatarUrl: Uri.parse('mxc://example.org/alice'),
        );
      });

      final container = ProviderContainer(
        overrides: [clientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);

      // 1 回目失敗
      await expectLater(
        container.read(userAvatarFallbackProvider('@alice:example.org').future),
        throwsA(isA<Exception>()),
      );

      // autoDispose により破棄されるため、再購読時に再試行して成功する
      await Future<void>.delayed(Duration.zero);
      final uri = await container.read(
        userAvatarFallbackProvider('@alice:example.org').future,
      );
      expect(uri, Uri.parse('mxc://example.org/alice'));
      expect(calls, 2);
    });

    testWidgets('roomId が seed の MvAvatar はプロフィール API を呼ばない', (tester) async {
      final client = _MockClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: const MaterialApp(
            home: Scaffold(
              body: MvAvatar(name: 'General', seed: '!room:example.org'),
            ),
          ),
        ),
      );
      await tester.pump();

      verifyNever(() => client.getProfileFromUserId(any()));
      expect(find.text('G'), findsOneWidget);
    });

    test(
      'resetSessionProviders が userAvatarFallbackProvider を invalidate する',
      () async {
        final client = _MockClient();
        var calls = 0;
        when(
          () => client.getProfileFromUserId(const UserId('@alice:example.org')),
        ).thenAnswer((_) async {
          calls++;
          return Profile(
            userId: const UserId('@alice:example.org'),
            avatarUrl: Uri.parse('mxc://example.org/v$calls'),
          );
        });

        final container = ProviderContainer(
          overrides: [clientProvider.overrideWithValue(client)],
        );
        addTearDown(container.dispose);

        expect(
          await container.read(
            userAvatarFallbackProvider('@alice:example.org').future,
          ),
          Uri.parse('mxc://example.org/v1'),
        );
        await resetSessionProviders(container);
        expect(
          await container.read(
            userAvatarFallbackProvider('@alice:example.org').future,
          ),
          Uri.parse('mxc://example.org/v2'),
        );
      },
    );
  });

  test('VoiceController は m.room.member のプロフィール更新で roomParticipantsChanged を通知し新アバターを返す', () async {
    final client = Client(
      'voice-avatar-test',
      database: await MatrixSdkDatabase.init(
        'voice_avatar_${DateTime.now().microsecondsSinceEpoch}',
        database: await databaseFactoryFfi.openDatabase(
          ':memory:',
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    addTearDown(() => client.dispose(closeDatabase: true));

    const roomId = '!voice:example.org';
    final now = DateTime.now().millisecondsSinceEpoch;
    final vc = VoiceController(client);
    addTearDown(vc.dispose);

    await client.handleSync(
      SyncUpdate.fromJson({
        'next_batch': '1',
        'rooms': {
          'join': {
            roomId: {
              'state': {
                'events': [
                  {
                    'type': 'm.room.create',
                    'state_key': '',
                    'sender': '@alice:example.org',
                    'event_id': r'$create',
                    'origin_server_ts': 1,
                    'content': {'type': kCallRoomType, 'room_version': '10'},
                  },
                  {
                    'type': 'm.room.member',
                    'state_key': '@alice:example.org',
                    'sender': '@alice:example.org',
                    'event_id': r'$m1',
                    'origin_server_ts': 1,
                    'content': {'membership': 'join', 'displayname': 'Alice'},
                  },
                  {
                    'type': kCallMemberEventType,
                    'state_key': '_@alice:example.org_DEV1_m.call',
                    'sender': '@alice:example.org',
                    'event_id': r'$c1',
                    'origin_server_ts': now,
                    'content': buildSessionMembershipContent(
                      userId: '@alice:example.org',
                      deviceId: 'DEV1',
                      transports: [
                        RtcTransport.livekit(
                          livekitServiceUrl: 'https://livekit.example.org',
                        ),
                      ],
                      expires: 600000,
                    ),
                  },
                ],
              },
              'timeline': {'events': <Object?>[]},
            },
          },
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);

    final room = client.getRoomById(const RoomId(roomId))!;
    expect(vc.roomParticipants(room).single.avatarUrl, isNull);
    await Future<void>.delayed(Duration.zero);

    final changed = <String>[];
    final sub = vc.roomParticipantsChanged.listen(changed.add);
    addTearDown(sub.cancel);

    // 通話に参加していない別メンバーの m.room.member では通知されない
    await client.handleSync(
      SyncUpdate.fromJson({
        'next_batch': '2',
        'rooms': {
          'join': {
            roomId: {
              'state': {
                'events': [
                  {
                    'type': 'm.room.member',
                    'state_key': '@bob:example.org',
                    'sender': '@bob:example.org',
                    'event_id': r'$m_bob',
                    'origin_server_ts': now + 500,
                    'content': {
                      'membership': 'join',
                      'displayname': 'Bob',
                      'avatar_url': 'mxc://example.org/bob',
                    },
                  },
                ],
              },
              'timeline': {'events': <Object?>[]},
            },
          },
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(changed, isEmpty);

    // 通話参加中メンバーのプロフィール（avatar_url）が更新された m.room.member が届く
    await client.handleSync(
      SyncUpdate.fromJson({
        'next_batch': '3',
        'rooms': {
          'join': {
            roomId: {
              'state': {
                'events': [
                  {
                    'type': 'm.room.member',
                    'state_key': '@alice:example.org',
                    'sender': '@alice:example.org',
                    'event_id': r'$m2',
                    'origin_server_ts': now + 1000,
                    'content': {
                      'membership': 'join',
                      'displayname': 'Alice New',
                      'avatar_url': 'mxc://example.org/new_avatar',
                    },
                  },
                ],
              },
              'timeline': {'events': <Object?>[]},
            },
          },
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);

    expect(changed, contains(roomId));
    final updated = vc.roomParticipants(room).single;
    expect(updated.displayName, 'Alice New');
    expect(updated.avatarUrl, Uri.parse('mxc://example.org/new_avatar'));
  });
}
