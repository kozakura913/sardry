// ログアウト / アカウント切り替え時のセッション状態リセット（Issue #4）のテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/session_reset.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/composer_state.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/e2ee/bootstrap_wizard.dart';
import 'package:sardry/features/e2ee/key_backup.dart';
import 'package:sardry/features/spaces/space_hierarchy_cache.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/attachment_cache_test_helpers.dart';
import 'auth_gate_test_helpers.dart';

void main() {
  setUpAll(registerAuthGateFallbacks);
  setUp(useFakeAttachmentCache);

  test('resetSessionProviders が E2EE スキップ・ナビ・コンポーザ・暗号化情報・VoiceController をすべて初期化する', () async {
    var cryptoLoads = 0;
    var voiceCreated = 0;

    final container = ProviderContainer(
      overrides: [
        cryptoSetupInfoProvider.overrideWith((ref) async {
          cryptoLoads++;
          return const CryptoSetupInfo(
            status: CryptoSetupStatus.ready,
            hasSsss: true,
            hasKeyBackup: true,
            hasOtherDevices: false,
          );
        }),
        voiceControllerProvider.overrideWith((ref) {
          voiceCreated++;
          final v = MockVoiceController();
          when(() => v.dispose()).thenAnswer((_) async {});
          ref.onDispose(() => unawaited(v.dispose()));
          return v;
        }),
      ],
    );
    addTearDown(container.dispose);

    // 各セッション状態を変更・初期化しておく
    container.read(e2eeSetupSkippedProvider.notifier).skip();
    container
        .read(navProvider.notifier)
        .openRoom('!room:example.org', spaceId: '!space:example.org');
    container.read(navProvider.notifier).openThread(r'$root');
    final ev = MockEvent();
    container
        .read(composerTargetProvider('!room:example.org').notifier)
        .reply(ev);
    container
        .read(composerUiProvider('!room:example.org').notifier)
        .setDragging(true);
    await container.read(cryptoSetupInfoProvider.future);
    final firstVoice = container.read(voiceControllerProvider);

    expect(container.read(e2eeSetupSkippedProvider), isTrue);
    expect(container.read(navProvider).roomId, '!room:example.org');
    expect(
      container.read(composerTargetProvider('!room:example.org')).replyTo,
      ev,
    );
    expect(cryptoLoads, 1);
    expect(voiceCreated, 1);

    // リセット実行
    await resetSessionProviders(container);

    expect(container.read(e2eeSetupSkippedProvider), isFalse);
    final nav = container.read(navProvider);
    expect(nav.spaceId, isNull);
    expect(nav.roomId, isNull);
    expect(nav.threadRootId, isNull);
    expect(nav.lastRoomBySpace, isEmpty);
    expect(
      container.read(composerTargetProvider('!room:example.org')).isEmpty,
      isTrue,
    );
    expect(
      container.read(composerUiProvider('!room:example.org')).dragging,
      isFalse,
    );

    await container.read(cryptoSetupInfoProvider.future);
    expect(cryptoLoads, 2);

    final secondVoice = container.read(voiceControllerProvider);
    expect(identical(firstVoice, secondVoice), isFalse);
    expect(voiceCreated, 2);
    verify(() => firstVoice.dispose()).called(1);
  });

  test('resetSessionProviders が保存した画面位置を消し、次の操作から保存を再開する', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final store = container.read(navLocationStoreProvider);
    // 実アプリでは platform_init が navProvider を listen し続けている。
    final sub = container.listen(navProvider, (_, _) {});
    addTearDown(sub.close);

    container
        .read(navProvider.notifier)
        .openRoom('!room:example.org', spaceId: '!space:example.org');
    await store.idle;
    expect(await store.load(), isNotNull);

    await resetSessionProviders(container);
    // リセット後も画面は navProvider を読む。ここで空の位置が保存されないこと。
    expect(container.read(navProvider).roomId, isNull);
    await store.idle;
    expect(await store.load(), isNull);

    // 再ログイン後の操作で保存が再開する。
    container
        .read(navProvider.notifier)
        .openRoom('!after:example.org', spaceId: '!space:example.org');
    await store.idle;
    expect(
      await store.load(),
      const NavLocation(
        spaceId: '!space:example.org',
        roomId: '!after:example.org',
      ),
    );
  });

  test('resetSessionProviders がスペース階層キャッシュを消去する', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final store = container.read(spaceHierarchyCacheStoreProvider);
    final cache = container.read(spaceHierarchyCacheProvider.notifier);
    // 初回ロード完了後に put して、保存先へ反映されることを確認する。
    await pumpEventQueue();
    cache.put('!space:example.org', {
      '!room:example.org': const SpaceRoomInfo(
        id: '!room:example.org',
        name: 'room',
      ),
    });
    await store.idle;
    expect(await store.load(), isNotEmpty);

    await resetSessionProviders(container);
    expect(container.read(spaceHierarchyCacheProvider), isEmpty);
    await store.idle;
    expect(await store.load(), isEmpty);
  });

  test(
    'performLogout は通話中なら client.logout() より先に voice.leave() を呼び状態をリセットする',
    () async {
      final callOrder = <String>[];
      var loggedIn = true;

      final client = MockClient();
      when(() => client.isLogged()).thenAnswer((_) => loggedIn);
      when(() => client.logout()).thenAnswer((_) async {
        callOrder.add('logout');
        loggedIn = false;
      });

      final voice = MockVoiceController();
      when(() => voice.state).thenReturn(
        const VoiceCallState(
          roomId: '!voice:example.org',
          status: VoiceConnectionStatus.connected,
        ),
      );
      when(() => voice.leave()).thenAnswer((_) async {
        callOrder.add('leave');
      });
      when(() => voice.dispose()).thenAnswer((_) async {});

      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          voiceControllerProvider.overrideWith((ref) {
            ref.onDispose(() => unawaited(voice.dispose()));
            return voice;
          }),
        ],
      );
      addTearDown(container.dispose);

      container.read(e2eeSetupSkippedProvider.notifier).skip();
      container.read(navProvider.notifier).openRoom('!room:example.org');

      await performLogout(container: container, client: client);

      expect(callOrder, ['leave', 'logout']);
      expect(container.read(e2eeSetupSkippedProvider), isFalse);
      expect(container.read(navProvider).roomId, isNull);
    },
  );

  test(
    'performLogout は voice.leave() が失敗しても client.logout() とリセットを続行する',
    () async {
      var loggedIn = true;
      final client = MockClient();
      when(() => client.isLogged()).thenAnswer((_) => loggedIn);
      when(() => client.logout()).thenAnswer((_) async {
        loggedIn = false;
      });

      final voice = MockVoiceController();
      when(() => voice.state).thenReturn(
        const VoiceCallState(
          roomId: '!voice:example.org',
          status: VoiceConnectionStatus.connected,
        ),
      );
      when(() => voice.leave()).thenThrow(Exception('leave failed'));
      when(() => voice.dispose()).thenAnswer((_) async {});

      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          voiceControllerProvider.overrideWith((ref) {
            ref.onDispose(() => unawaited(voice.dispose()));
            return voice;
          }),
        ],
      );
      addTearDown(container.dispose);

      container.read(e2eeSetupSkippedProvider.notifier).skip();

      await performLogout(container: container, client: client);

      verify(() => client.logout()).called(1);
      expect(container.read(e2eeSetupSkippedProvider), isFalse);
    },
  );

  test('performLogout は非通話時に voice.leave() を呼ばない', () async {
    var loggedIn = true;
    final client = MockClient();
    when(() => client.isLogged()).thenAnswer((_) => loggedIn);
    when(() => client.logout()).thenAnswer((_) async {
      loggedIn = false;
    });

    final voice = MockVoiceController();
    when(() => voice.state).thenReturn(const VoiceCallState());
    when(() => voice.dispose()).thenAnswer((_) async {});

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        voiceControllerProvider.overrideWith((ref) {
          ref.onDispose(() => unawaited(voice.dispose()));
          return voice;
        }),
      ],
    );
    addTearDown(container.dispose);

    await performLogout(container: container, client: client);

    verifyNever(() => voice.leave());
    verify(() => client.logout()).called(1);
  });

  test(
    'performLogout で client.logout() が例外を投げた場合、isLogged() に応じてリセットする',
    () async {
      final clientStillLoggedIn = MockClient();
      when(() => clientStillLoggedIn.isLogged()).thenReturn(true);
      when(() => clientStillLoggedIn.logout()).thenThrow(Exception('network'));

      final voice1 = MockVoiceController();
      when(() => voice1.state).thenReturn(const VoiceCallState());
      when(() => voice1.dispose()).thenAnswer((_) async {});

      final c1 = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(clientStillLoggedIn),
          voiceControllerProvider.overrideWith((ref) {
            ref.onDispose(() => unawaited(voice1.dispose()));
            return voice1;
          }),
        ],
      );
      addTearDown(c1.dispose);
      c1.read(e2eeSetupSkippedProvider.notifier).skip();

      await expectLater(
        performLogout(container: c1, client: clientStillLoggedIn),
        throwsA(isA<Exception>()),
      );
      expect(c1.read(e2eeSetupSkippedProvider), isTrue);

      final clientLoggedOut = MockClient();
      when(() => clientLoggedOut.isLogged()).thenReturn(false);
      when(() => clientLoggedOut.logout()).thenThrow(Exception('server error'));

      final voice2 = MockVoiceController();
      when(() => voice2.state).thenReturn(const VoiceCallState());
      when(() => voice2.dispose()).thenAnswer((_) async {});

      final c2 = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(clientLoggedOut),
          voiceControllerProvider.overrideWith((ref) {
            ref.onDispose(() => unawaited(voice2.dispose()));
            return voice2;
          }),
        ],
      );
      addTearDown(c2.dispose);
      c2.read(e2eeSetupSkippedProvider.notifier).skip();

      await expectLater(
        performLogout(container: c2, client: clientLoggedOut),
        throwsA(isA<Exception>()),
      );
      expect(c2.read(e2eeSetupSkippedProvider), isFalse);
    },
  );

  testWidgets(
    'リモートログアウト時にルートが閉じられ、再ログイン時に新しい VoiceController へ AudioSettings が再適用される',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'general_settings.v1': '{"autoWatchVideoStreams":true}',
      });
      final loginCtrl = StreamController<LoginState>();
      addTearDown(loginCtrl.close);

      final realClient = Client('test_session_reset', database: FakeDb());
      final client = mockClient(realClient);

      final voices = <MockVoiceController>[];
      const customSettings = AudioSettings(
        inputMode: VoiceInputMode.pushToTalk,
      );
      await AudioSettingsStore().save(customSettings);
      const customBroadcast = BroadcastSettings(frontCameraEnabled: false);
      await BroadcastSettingsStore().save(customBroadcast);

      final container = createAuthGateContainer(
        client: client,
        initialLoginState: LoginState.loggedIn,
        loginController: loginCtrl,
        createVoice: () {
          final v = MockVoiceController();
          var currentSettings = const AudioSettings();
          var currentBroadcast = const BroadcastSettings();
          var currentAutoWatch = false;
          when(() => v.state).thenReturn(const VoiceCallState());
          when(() => v.stateStream).thenAnswer((_) => const Stream.empty());
          when(() => v.settings).thenAnswer((_) => currentSettings);
          when(() => v.broadcastSettings).thenAnswer((_) => currentBroadcast);
          when(() => v.autoWatchVideoStreams)
              .thenAnswer((_) => currentAutoWatch);
          when(() => v.setAutoWatchVideoStreams(any())).thenAnswer((inv) {
            currentAutoWatch = inv.positionalArguments.first as bool;
          });
          when(() => v.updateSettings(any())).thenAnswer((inv) async {
            currentSettings = inv.positionalArguments.first as AudioSettings;
          });
          when(() => v.updateBroadcastSettings(any())).thenAnswer((inv) async {
            currentBroadcast =
                inv.positionalArguments.first as BroadcastSettings;
          });
          when(() => v.dispose()).thenAnswer((_) async {});
          voices.add(v);
          return v;
        },
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SardryApp(),
        ),
      );
      await tester.pump();
      await tester.pump();

      // 設定画面相当のルートを push しておく
      rootNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('pushed-settings')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('pushed-settings'), findsOneWidget);

      container.read(e2eeSetupSkippedProvider.notifier).skip();
      container.read(navProvider.notifier).openRoom('!room:example.org');
      expect(voices.length, 1);

      // リモートログアウトで loggedOut へ遷移
      loginCtrl.add(LoginState.loggedOut);
      await tester.pumpAndSettle();

      expect(find.text('pushed-settings'), findsNothing);
      expect(container.read(e2eeSetupSkippedProvider), isFalse);
      expect(container.read(navProvider).roomId, isNull);
      verify(() => voices.first.dispose()).called(1);

      // 別アカウントで再ログイン
      loginCtrl.add(LoginState.loggedIn);
      await tester.pump();
      await tester.pump();

      expect(voices.length, 2);
      verify(() => voices.last.updateSettings(customSettings)).called(1);
      verify(() => voices.last.updateBroadcastSettings(customBroadcast))
          .called(1);
      verify(() => voices.last.setAutoWatchVideoStreams(true)).called(1);
    },
  );
}
