// デスクトップ終了時の通話退出待機・タイムアウト・DB クローズ（Issue #13）のテスト。

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/voice/ptt_service.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/platform/desktop_shell.dart';
import 'package:sardry/platform/notifications.dart';
import 'package:sardry/platform/platform_init.dart';

class _MockVoiceController extends Mock implements VoiceController {}

class _MockClient extends Mock implements Client {}

class _MockPttService extends Mock implements PttService {}

class _MockNotificationService extends Mock implements NotificationService {}

void main() {
  group('DesktopShell.quit', () {
    test('既定タイムアウトは membership.leave (5秒) より長い', () {
      expect(
        DesktopShell.defaultQuitTimeout,
        greaterThan(const Duration(seconds: 5)),
      );
    });

    test('5 秒かかる beforeQuit 完了までプロセス終了を待機する', () {
      fakeAsync((async) {
        final exitCodes = <int>[];
        var beforeQuitDone = false;

        final shell = DesktopShell(
          closeToTray: () => true,
          onToggleMute: () {},
          onDisconnect: () {},
          beforeQuit: () async {
            await Future<void>.delayed(const Duration(seconds: 5));
            beforeQuitDone = true;
          },
          exitFn: exitCodes.add,
        );

        unawaited(shell.quit());
        async.elapse(const Duration(seconds: 4));
        expect(beforeQuitDone, isFalse);
        expect(exitCodes, isEmpty);

        async.elapse(const Duration(seconds: 1));
        expect(beforeQuitDone, isTrue);
        expect(exitCodes, [0]);
      });
    });

    test('beforeQuit がタイムアウトしても exit(0) が 1 回だけ実行される', () {
      fakeAsync((async) {
        final exitCodes = <int>[];
        var beforeQuitCalls = 0;

        final shell = DesktopShell(
          closeToTray: () => true,
          onToggleMute: () {},
          onDisconnect: () {},
          beforeQuit: () {
            beforeQuitCalls++;
            return Completer<void>().future;
          },
          quitTimeout: const Duration(seconds: 8),
          exitFn: exitCodes.add,
        );

        unawaited(shell.quit());
        unawaited(shell.quit()); // 重複呼び出しは無視される
        async.elapse(const Duration(seconds: 7));
        expect(exitCodes, isEmpty);

        async.elapse(const Duration(seconds: 1));
        expect(beforeQuitCalls, 1);
        expect(exitCodes, [0]);
      });
    });

    test('beforeQuit がタイムアウト以外の例外を投げても exit(0) が実行される', () {
      fakeAsync((async) {
        final exitCodes = <int>[];
        final shell = DesktopShell(
          closeToTray: () => true,
          onToggleMute: () {},
          onDisconnect: () {},
          beforeQuit: () async => throw StateError('unexpected shutdown error'),
          exitFn: exitCodes.add,
        );

        unawaited(shell.quit());
        async.flushMicrotasks();
        expect(exitCodes, [0]);
      });
    });
  });

  group('performDesktopShutdown', () {
    test('voice.dispose → ptt/notifications.dispose → client.dispose(closeDatabase: true) の順で実行される', () async {
      final order = <String>[];
      final voice = _MockVoiceController();
      final client = _MockClient();
      final ptt = _MockPttService();
      final notifications = _MockNotificationService();

      when(() => voice.dispose()).thenAnswer((_) async => order.add('voice'));
      when(() => ptt.dispose()).thenAnswer((_) async => order.add('ptt'));
      when(() => notifications.dispose())
          .thenAnswer((_) async => order.add('notifications'));
      when(() => client.dispose(closeDatabase: true))
          .thenAnswer((_) async => order.add('db'));

      await performDesktopShutdown(
        voice: voice,
        client: client,
        ptt: ptt,
        notifications: notifications,
      );

      expect(order, ['voice', 'ptt', 'notifications', 'db']);
    });

    test('voice.dispose や ptt.dispose が失敗しても client.dispose(closeDatabase: true) が必ず呼ばれる', () async {
      final voice = _MockVoiceController();
      final client = _MockClient();
      final ptt = _MockPttService();
      final notifications = _MockNotificationService();

      when(() => voice.dispose()).thenThrow(Exception('voice error'));
      when(() => ptt.dispose()).thenThrow(Exception('ptt error'));
      when(() => notifications.dispose()).thenThrow(Exception('notif error'));
      when(() => client.dispose(closeDatabase: true)).thenAnswer((_) async {});

      await performDesktopShutdown(
        voice: voice,
        client: client,
        ptt: ptt,
        notifications: notifications,
      );

      verify(() => client.dispose(closeDatabase: true)).called(1);
    });

    test('voice.dispose がハングしても個別タイムアウト後に DB クローズが完了してから exit(0) される', () {
      fakeAsync((async) {
        final voice = _MockVoiceController();
        final client = _MockClient();
        final exitCodes = <int>[];
        var dbClosed = false;

        when(() => voice.dispose()).thenAnswer((_) => Completer<void>().future);
        when(() => client.dispose(closeDatabase: true)).thenAnswer((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          dbClosed = true;
        });

        final shell = DesktopShell(
          closeToTray: () => true,
          onToggleMute: () {},
          onDisconnect: () {},
          beforeQuit: () =>
              performDesktopShutdown(voice: voice, client: client),
          exitFn: exitCodes.add,
        );

        unawaited(shell.quit());
        // 6 秒で voice.dispose がタイムアウトし、その後 DB クローズへ進む
        async.elapse(const Duration(seconds: 6));
        expect(dbClosed, isFalse);
        expect(exitCodes, isEmpty);

        async.elapse(const Duration(milliseconds: 500));
        expect(dbClosed, isTrue);
        expect(exitCodes, [0]);
      });
    });

    test('ptt/notifications が null で client.dispose が例外を投げても外に漏らさない', () async {
      final voice = _MockVoiceController();
      final client = _MockClient();

      when(() => voice.dispose()).thenAnswer((_) async {});
      when(() => client.dispose(closeDatabase: true))
          .thenThrow(Exception('db close error'));

      await expectLater(
        performDesktopShutdown(voice: voice, client: client),
        completes,
      );
      verify(() => client.dispose(closeDatabase: true)).called(1);
    });
  });
}
