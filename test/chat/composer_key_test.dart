// Composer の IME 変換確定 Enter ガード（Issue #9）および送信キー設定・設定画面の Widget テスト。

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/chat_settings.dart';
import 'package:sardry/features/chat/composer.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockRoom extends Mock implements Room {}

class _MockClient extends Mock implements Client {}

/// 保存済み設定を読まずに既定値を返す（一般節は音声設定を watch するだけ）。
class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

void main() {
  late _MockRoom room;
  late _MockClient client;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    room = _MockRoom();
    client = _MockClient();
    when(() => room.id).thenReturn(const RoomId('!room:example.org'));
    when(() => room.client).thenReturn(client);
    when(() => room.canSendDefaultMessages).thenReturn(true);
    when(() => room.encrypted).thenReturn(false);
    when(() => room.getLocalizedDisplayname()).thenReturn('general');
    when(() => room.getParticipants(any())).thenReturn([]);
    when(() => room.requestParticipants(any(), any()))
        .thenAnswer((_) async => []);
    when(
      () => room.canSendNotification(
        any(),
        notificationType: any(named: 'notificationType'),
      ),
    ).thenReturn(false);
    when(() => client.userID).thenReturn(const UserId('@me:example.org'));
    when(() => client.encryptionEnabled).thenReturn(true);
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) async => const EventId(r'$sent'));
  });

  Widget buildComposer(ProviderContainer container) =>
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          scaffoldMessengerKey: rootMessengerKey,
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: Composer(room: room)),
        ),
      );

  testWidgets('IME 変換中 (composing 有効) の Enter では送信されない', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildComposer(container));
    await tester.pumpAndSettle();

    final inputFinder = find.byKey(const Key('composer.input'));
    await tester.tap(inputFinder);
    await tester.pump();

    final tf = tester.widget<TextField>(inputFinder);
    tf.controller!.value = const TextEditingValue(
      text: 'にほんご',
      selection: TextSelection.collapsed(offset: 4),
      composing: TextRange(start: 0, end: 4),
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    verifyNever(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    );

    // IME 変換確定後（composing が空または collapsed に戻った後）の Enter では送信される
    tf.controller!.value = const TextEditingValue(
      text: '日本語',
      selection: TextSelection.collapsed(offset: 3),
      composing: TextRange.collapsed(3),
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    verify(
      () => room.sendTextEvent(
        '日本語',
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).called(1);
  });

  testWidgets(
    '既定の SendKeyMode.enter では Shift+Enter で送信されず、通常 Enter で送信・KeyRepeat で改行挿入されない',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildComposer(container));
      await tester.pumpAndSettle();

      final inputFinder = find.byKey(const Key('composer.input'));
      await tester.enterText(inputFinder, '既定モード送信');
      await tester.pump();

      // Shift+Enter では送信されない
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      verifyNever(
        () => room.sendTextEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      );

      // Enter の KeyDown + KeyRepeat で 1 回のみ送信され、入力欄に改行が残らない
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      verify(
        () => room.sendTextEvent(
          '既定モード送信',
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).called(1);
      final tf = tester.widget<TextField>(inputFinder);
      expect(tf.controller!.text, isEmpty);
    },
  );

  testWidgets('SendKeyMode.ctrlEnter では Enter で送信されず Ctrl+Enter で送信される', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildComposer(container));
    await container
        .read(chatSettingsProvider.notifier)
        .change((s) => s.copyWith(sendKeyMode: SendKeyMode.ctrlEnter));
    await tester.pumpAndSettle();

    final inputFinder = find.byKey(const Key('composer.input'));
    await tester.enterText(inputFinder, 'テスト本文');
    await tester.pump();

    // 通常の Enter では送信されない
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    verifyNever(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    );

    // Ctrl+Enter で送信される
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    verify(
      () => room.sendTextEvent(
        'テスト本文',
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).called(1);
  });

  testWidgets('SendKeyMode.shiftEnter では Enter で送信されず Shift+Enter で送信される', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildComposer(container));
    await container
        .read(chatSettingsProvider.notifier)
        .change((s) => s.copyWith(sendKeyMode: SendKeyMode.shiftEnter));
    await tester.pumpAndSettle();

    final inputFinder = find.byKey(const Key('composer.input'));
    await tester.enterText(inputFinder, 'シフト送信');
    await tester.pump();

    // 通常の Enter では送信されない
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    verifyNever(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    );

    // Shift+Enter で送信される
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();

    verify(
      () => room.sendTextEvent(
        'シフト送信',
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).called(1);
  });

  testWidgets('設定画面のチャットセクションで送信キーを切り替えられる', (tester) async {
    when(() => client.fetchOwnProfile()).thenAnswer(
      (_) async =>
          Profile(userId: const UserId('@me:example.org'), displayName: 'Me'),
    );
    when(() => client.homeserver).thenReturn(Uri.parse('https://example.org'));
    when(() => client.deviceID).thenReturn(const DeviceId('DEV1'));

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        // このファイルはチャット節のテストなので、ホスト OS によって画面共有の
        // 節が増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('チャット'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings.sendKey.ctrlEnter')));
    await tester.pumpAndSettle();
    expect(
      container.read(chatSettingsProvider).value?.sendKeyMode,
      SendKeyMode.ctrlEnter,
    );

    await tester.tap(find.byKey(const Key('settings.sendKey.shiftEnter')));
    await tester.pumpAndSettle();
    expect(
      container.read(chatSettingsProvider).value?.sendKeyMode,
      SendKeyMode.shiftEnter,
    );
  });

  testWidgets('設定画面の狭幅レイアウトでもチャットセクションへ遷移して送信キーを切り替えられる', (tester) async {
    when(() => client.fetchOwnProfile()).thenAnswer(
      (_) async =>
          Profile(userId: const UserId('@me:example.org'), displayName: 'Me'),
    );
    when(() => client.homeserver).thenReturn(Uri.parse('https://example.org'));
    when(() => client.deviceID).thenReturn(const DeviceId('DEV1'));

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        // ホスト OS によって画面共有の節が増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('チャット'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings.sendKey.ctrlEnter')));
    await tester.pumpAndSettle();
    expect(
      container.read(chatSettingsProvider).value?.sendKeyMode,
      SendKeyMode.ctrlEnter,
    );
  });
}
