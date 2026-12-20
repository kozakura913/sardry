// PttService の押下状態解除（Issue #8）・フォーカス喪失・並行 configure / dispose 競合の単体テスト。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/voice/ptt_service.dart';
import 'package:sardry/features/voice/voice_controller.dart';

class _MockVoiceController extends Mock implements VoiceController {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockVoiceController controller;
  late List<bool> pressedHistory;

  setUp(() {
    controller = _MockVoiceController();
    pressedHistory = [];
    when(() => controller.setPttPressed(any())).thenAnswer((inv) {
      pressedHistory.add(inv.positionalArguments.first as bool);
    });
  });

  test(
    'グローバル PTT 押下中に無効化すると setPttPressed(false) が呼ばれ、古いコールバックは無視される',
    () async {
      HotKeyHandler? onDown;
      HotKeyHandler? onUp;
      final unregistered = <HotKey>[];

      final service = PttService(
        controller,
        globalSupported: true,
        registerHotKey: (hk, {keyDownHandler, keyUpHandler}) async {
          onDown = keyDownHandler;
          onUp = keyUpHandler;
        },
        unregisterHotKey: (hk) async => unregistered.add(hk),
      );
      addTearDown(service.dispose);

      await service.configure(keyName: 'altRight', enabled: true);
      expect(onDown, isNotNull);
      expect(onUp, isNotNull);

      onDown!(HotKey(key: PhysicalKeyboardKey.altRight));
      expect(pressedHistory, [true]);

      // キーを離す前に PTT を無効化する
      await service.configure(keyName: 'altRight', enabled: false);
      expect(pressedHistory, [true, false]);
      expect(unregistered, hasLength(1));

      // 無効化後に古いコールバックが遅延発火しても無視される
      onDown!(HotKey(key: PhysicalKeyboardKey.altRight));
      onUp!(HotKey(key: PhysicalKeyboardKey.altRight));
      expect(pressedHistory, [true, false]);
    },
  );

  test(
    '未押下状態での configure() や dispose() では setPttPressed(false) を不要に呼ばない',
    () async {
      final service = PttService(
        controller,
        globalSupported: true,
        registerHotKey: (_, {keyDownHandler, keyUpHandler}) async {},
        unregisterHotKey: (_) async {},
      );
      addTearDown(service.dispose);

      await service.configure(keyName: 'altRight', enabled: true);
      await service.configure(keyName: 'altRight', enabled: false);
      await service.dispose();

      expect(pressedHistory, isEmpty);
    },
  );

  test(
    'PTT キー押下中に別キーへ変更・または dispose() すると解除され、旧キーの keyUp は新キーを邪魔しない',
    () async {
      final downHandlers = <HotKeyHandler>[];
      final upHandlers = <HotKeyHandler>[];

      final service = PttService(
        controller,
        globalSupported: true,
        registerHotKey: (hk, {keyDownHandler, keyUpHandler}) async {
          downHandlers.add(keyDownHandler!);
          upHandlers.add(keyUpHandler!);
        },
        unregisterHotKey: (_) async {},
      );
      addTearDown(service.dispose);

      await service.configure(keyName: 'altRight', enabled: true);
      downHandlers[0](HotKey(key: PhysicalKeyboardKey.altRight));
      expect(pressedHistory.last, isTrue);

      // 別キーへ再設定すると押下状態が解除される
      await service.configure(keyName: 'altLeft', enabled: true);
      expect(pressedHistory.last, isFalse);

      // 新しいキーを押下した状態で旧キーの keyUp が遅延発火しても解除されない
      downHandlers[1](HotKey(key: PhysicalKeyboardKey.altLeft));
      expect(pressedHistory.last, isTrue);
      upHandlers[0](HotKey(key: PhysicalKeyboardKey.altRight));
      expect(pressedHistory.last, isTrue);

      // dispose() で解除される
      await service.dispose();
      expect(pressedHistory.last, isFalse);
    },
  );

  testWidgets('ローカル経路 (Wayland 等) 押下中の非アクティブ・無効化・dispose で押下状態が解除される', (
    tester,
  ) async {
    final service = PttService(
      controller,
      globalSupported: false,
      registerHotKey: (_, {keyDownHandler, keyUpHandler}) async {},
      unregisterHotKey: (_) async {},
    );
    addTearDown(service.dispose);

    await service.configure(keyName: 'altRight', enabled: true);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altRight);
    expect(pressedHistory.last, isTrue);

    // フォーカス喪失（KeyUpEvent が届かない）
    service.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(pressedHistory.last, isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altRight);

    // ローカル押下中に無効化しても解除される
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altRight);
    expect(pressedHistory.last, isTrue);
    await service.configure(keyName: 'altRight', enabled: false);
    expect(pressedHistory.last, isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altRight);
  });

  testWidgets(
    'globalSupported: true では非アクティブ時に _localPressed のみ解除され _globalPressed は維持される',
    (tester) async {
      HotKeyHandler? onDown;
      HotKeyHandler? onUp;

      final service = PttService(
        controller,
        globalSupported: true,
        registerHotKey: (hk, {keyDownHandler, keyUpHandler}) async {
          onDown = keyDownHandler;
          onUp = keyUpHandler;
        },
        unregisterHotKey: (_) async {},
      );
      addTearDown(service.dispose);

      await service.configure(keyName: 'altRight', enabled: true);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altRight);
      onDown!(HotKey(key: PhysicalKeyboardKey.altRight));
      expect(pressedHistory.last, isTrue);

      // 非アクティブで _localPressed は落ちるが _globalPressed により true を維持
      service.didChangeAppLifecycleState(AppLifecycleState.inactive);
      expect(pressedHistory.last, isTrue);

      // グローバル側が離されたら false に戻る
      onUp!(HotKey(key: PhysicalKeyboardKey.altRight));
      expect(pressedHistory.last, isFalse);

      await tester.sendKeyUpEvent(LogicalKeyboardKey.altRight);
    },
  );

  test('registerHotKey 完了前に dispose() された場合、遅延登録されたホットキーが即座に解除される', () async {
    final registerCompleter = Completer<void>();
    final unregistered = <HotKey>[];

    final service = PttService(
      controller,
      globalSupported: true,
      registerHotKey: (hk, {keyDownHandler, keyUpHandler}) =>
          registerCompleter.future,
      unregisterHotKey: (hk) async => unregistered.add(hk),
    );
    addTearDown(service.dispose);

    final configureFuture = service.configure(
      keyName: 'altRight',
      enabled: true,
    );
    await Future<void>.delayed(Duration.zero);
    await service.dispose();

    registerCompleter.complete();
    await configureFuture;

    expect(unregistered, hasLength(1));
  });

  test('並行 configure() は直列化され、古い登録のロールバック後にのみ新しいキーが登録される', () async {
    final firstRegister = Completer<void>();
    final events = <String>[];
    var registerCalls = 0;

    final service = PttService(
      controller,
      globalSupported: true,
      registerHotKey: (hk, {keyDownHandler, keyUpHandler}) async {
        registerCalls++;
        final id = registerCalls;
        events.add('register:$id:${(hk.key as PhysicalKeyboardKey).debugName}');
        if (id == 1) await firstRegister.future;
      },
      unregisterHotKey: (hk) async {
        events.add('unregister:${(hk.key as PhysicalKeyboardKey).debugName}');
      },
    );
    addTearDown(service.dispose);

    final f1 = service.configure(keyName: 'altRight', enabled: true);
    await Future<void>.delayed(Duration.zero);
    // 1 回目の register 待機中に 2 回目の configure が到着する
    final f2 = service.configure(keyName: 'altLeft', enabled: true);
    await Future<void>.delayed(Duration.zero);

    // まだ 2 回目の register は開始されていない
    expect(registerCalls, 1);

    firstRegister.complete();
    await Future.wait([f1, f2]);

    expect(events, [
      'register:1:Alt Right',
      'unregister:Alt Right',
      'register:2:Alt Left',
    ]);
  });

  test(
    'unregisterHotKey が未完了でも即座に setPttPressed(false) され、例外が出ても後続 configure が動く',
    () async {
      HotKeyHandler? onDown;
      final unregisterBlock = Completer<void>();
      var unregisterCount = 0;

      final service = PttService(
        controller,
        globalSupported: true,
        registerHotKey: (hk, {keyDownHandler, keyUpHandler}) async {
          onDown = keyDownHandler;
        },
        unregisterHotKey: (_) async {
          unregisterCount++;
          if (unregisterCount == 1) {
            await unregisterBlock.future;
            throw Exception('unregister failed');
          }
        },
      );
      addTearDown(service.dispose);

      await service.configure(keyName: 'altRight', enabled: true);
      onDown!(HotKey(key: PhysicalKeyboardKey.altRight));
      expect(pressedHistory.last, isTrue);

      final nextFuture = service.configure(keyName: 'altLeft', enabled: true);
      // unregister の完了を待たず同期的に押下解除されている
      expect(pressedHistory.last, isFalse);

      unregisterBlock.complete();
      await nextFuture;

      // 例外後も新しいキーが正常に動作する
      onDown!(HotKey(key: PhysicalKeyboardKey.altLeft));
      expect(pressedHistory.last, isTrue);
    },
  );
}
