// Composer の IME 変換確定 Enter ガード（Issue #9）および送信キー設定・設定画面の Widget テスト。

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/chat_settings.dart';
import 'package:sardry/features/chat/composer.dart';
import 'package:sardry/features/chat/composer_state.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockRoom extends Mock implements Room {}

class _MockClient extends Mock implements Client {}

class _MockEvent extends Mock implements Event {}

class _MockUser extends Mock implements User {}

/// 保存済み設定を読まずに既定値を返す（一般節は音声設定を watch するだけ）。
class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

void main() {
  late _MockRoom room;
  late _MockClient client;

  setUpAll(() {
    registerFallbackValue(const MatrixDefaultLocalizations());
  });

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

  Widget buildComposer(
    ProviderContainer container, {
    String? threadRootId,
    String? Function()? threadLastEventId,
  }) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      scaffoldMessengerKey: rootMessengerKey,
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Composer(
          room: room,
          threadRootId: threadRootId,
          threadLastEventId: threadLastEventId,
        ),
      ),
    ),
  );

  Event mockEvent(String id, String body) {
    final event = _MockEvent();
    final user = _MockUser();
    when(() => user.calcDisplayname()).thenReturn('Alice');
    when(() => event.eventId).thenReturn(EventId(id));
    when(() => event.body).thenReturn(body);
    when(() => event.content).thenReturn({'body': body});
    when(
      () => event.calcLocalizedBody(
        any(),
        hideReply: any(named: 'hideReply'),
        hideEdit: any(named: 'hideEdit'),
      ),
    ).thenReturn(body);
    when(() => event.senderFromMemoryOrFallback).thenReturn(user);
    return event;
  }

  KeyDownEvent keyDownEvent(LogicalKeyboardKey key) => KeyDownEvent(
    physicalKey: PhysicalKeyboardKey.enter,
    logicalKey: key,
    timeStamp: Duration.zero,
  );

  KeyRepeatEvent keyRepeatEvent(LogicalKeyboardKey key) => KeyRepeatEvent(
    physicalKey: PhysicalKeyboardKey.enter,
    logicalKey: key,
    timeStamp: Duration.zero,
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
    '既定の SendKeyMode.enter では Shift+Enter で送信されず、通常 Enter で送信・KeyRepeat で二重送信されない',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildComposer(container));
      await tester.pumpAndSettle();

      final inputFinder = find.byKey(const Key('composer.input'));
      await tester.enterText(inputFinder, '既定モード送信');
      await tester.pump();

      // Shift+Enter では送信されず、入力欄の内容が保持される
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
      expect(tester.widget<TextField>(inputFinder).controller!.text, '既定モード送信');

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

  testWidgets(
    'モバイルでは全送信キーモードの Enter / NumpadEnter / Shift+Enter / Ctrl+Enter で送信されない',
    (tester) async {
      final container = ProviderContainer(
        overrides: [isMobilePlatformProvider.overrideWithValue(true)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildComposer(container));
      await tester.pumpAndSettle();

      final inputFinder = find.byKey(const Key('composer.input'));
      for (final mode in SendKeyMode.values) {
        await container
            .read(chatSettingsProvider.notifier)
            .change((s) => s.copyWith(sendKeyMode: mode));
        await tester.pumpAndSettle();

        final originalText = 'モバイル本文-${mode.name}';
        await tester.enterText(inputFinder, originalText);
        await tester.pump();

        final tf = tester.widget<TextField>(inputFinder);
        expect(tf.textInputAction, TextInputAction.newline);
        final focus = tf.focusNode!;

        for (final key in [
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.numpadEnter,
        ]) {
          expect(
            focus.onKeyEvent!(focus, keyDownEvent(key)),
            KeyEventResult.ignored,
            reason: 'mode=$mode key=$key KeyDown',
          );
          expect(
            focus.onKeyEvent!(focus, keyRepeatEvent(key)),
            KeyEventResult.ignored,
            reason: 'mode=$mode key=$key KeyRepeat',
          );
        }

        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        expect(
          focus.onKeyEvent!(focus, keyDownEvent(LogicalKeyboardKey.enter)),
          KeyEventResult.ignored,
          reason: 'mode=$mode Shift+Enter',
        );
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        expect(
          focus.onKeyEvent!(focus, keyDownEvent(LogicalKeyboardKey.enter)),
          KeyEventResult.ignored,
          reason: 'mode=$mode Ctrl+Enter',
        );
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(
          tester.widget<TextField>(inputFinder).controller!.text,
          originalText,
          reason: 'mode=$mode',
        );
      }

      verifyNever(
        () => room.sendTextEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      );
    },
  );

  testWidgets('モバイルでは送信ボタンのタップでのみ改行を含む本文が送信される', (tester) async {
    final container = ProviderContainer(
      overrides: [isMobilePlatformProvider.overrideWithValue(true)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildComposer(container));
    await tester.pumpAndSettle();

    final inputFinder = find.byKey(const Key('composer.input'));
    const body = '1行目\n2行目';
    await tester.enterText(inputFinder, body);
    await tester.pump();

    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pumpAndSettle();

    verify(
      () => room.sendTextEvent(
        body,
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).called(1);
    expect(tester.widget<TextField>(inputFinder).controller!.text, isEmpty);
  });

  testWidgets('モバイルでは返信・編集・スレッドでも送信ボタンのタップで送信される', (tester) async {
    final inputFinder = find.byKey(const Key('composer.input'));
    final sendFinder = find.byKey(const Key('composer.send'));

    // 返信
    final replyContainer = ProviderContainer(
      overrides: [isMobilePlatformProvider.overrideWithValue(true)],
    );
    addTearDown(replyContainer.dispose);
    await tester.pumpWidget(buildComposer(replyContainer));
    await tester.pumpAndSettle();
    final replyEvent = mockEvent(r'$reply1', '返信先');
    replyContainer
        .read(composerTargetProvider('!room:example.org').notifier)
        .reply(replyEvent);
    await tester.pumpAndSettle();
    await tester.enterText(inputFinder, '返信本文');
    await tester.pump();
    clearInteractions(room);
    await tester.tap(sendFinder);
    await tester.pumpAndSettle();
    verify(
      () => room.sendTextEvent(
        '返信本文',
        inReplyTo: replyEvent,
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).called(1);

    // 編集
    final editContainer = ProviderContainer(
      overrides: [isMobilePlatformProvider.overrideWithValue(true)],
    );
    addTearDown(editContainer.dispose);
    await tester.pumpWidget(buildComposer(editContainer));
    await tester.pumpAndSettle();
    final editEvent = mockEvent(r'$edit1', '編集前');
    editContainer
        .read(composerTargetProvider('!room:example.org').notifier)
        .edit(editEvent);
    await tester.pumpAndSettle();
    await tester.enterText(inputFinder, '編集後');
    await tester.pump();
    clearInteractions(room);
    await tester.tap(sendFinder);
    await tester.pumpAndSettle();
    verify(
      () => room.sendTextEvent(
        '編集後',
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: const EventId(r'$edit1'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).called(1);

    // スレッド
    final threadContainer = ProviderContainer(
      overrides: [isMobilePlatformProvider.overrideWithValue(true)],
    );
    addTearDown(threadContainer.dispose);
    await tester.pumpWidget(
      buildComposer(
        threadContainer,
        threadRootId: r'$root',
        threadLastEventId: () => r'$last',
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(inputFinder, 'スレッド本文');
    await tester.pump();
    clearInteractions(room);
    await tester.tap(sendFinder);
    await tester.pumpAndSettle();
    verify(
      () => room.sendTextEvent(
        'スレッド本文',
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: const EventId(r'$root'),
        threadLastEventId: const EventId(r'$last'),
      ),
    ).called(1);
  });

  testWidgets('モバイルでは送信・保存ボタンの Tooltip にショートカット表記が付かない', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('ja'));
    final container = ProviderContainer(
      overrides: [isMobilePlatformProvider.overrideWithValue(true)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildComposer(container));
    await tester.pumpAndSettle();

    expect(find.byTooltip(l10n.chatSend), findsOneWidget);
    expect(find.byTooltip(l10n.chatSendWithShortcut('Enter')), findsNothing);

    container
        .read(composerTargetProvider('!room:example.org').notifier)
        .edit(mockEvent(r'$edit1', '編集前の本文'));
    await tester.pumpAndSettle();

    expect(find.byTooltip(l10n.commonSave), findsOneWidget);
    expect(find.byTooltip(l10n.chatSaveWithShortcut('Enter')), findsNothing);
  });

  testWidgets('非モバイルでは送信・保存ボタンの Tooltip にショートカット表記が付く', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('ja'));
    final container = ProviderContainer(
      overrides: [isMobilePlatformProvider.overrideWithValue(false)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildComposer(container));
    await tester.pumpAndSettle();

    expect(find.byTooltip(l10n.chatSendWithShortcut('Enter')), findsOneWidget);
    expect(find.byTooltip(l10n.chatSend), findsNothing);

    container
        .read(composerTargetProvider('!room:example.org').notifier)
        .edit(mockEvent(r'$edit1', '編集前の本文'));
    await tester.pumpAndSettle();

    expect(find.byTooltip(l10n.chatSaveWithShortcut('Enter')), findsOneWidget);
    expect(find.byTooltip(l10n.commonSave), findsNothing);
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
