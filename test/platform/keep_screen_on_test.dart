// 配信視聴中の画面常時点灯（Issue #182）のテスト。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart' as lg;
import 'package:sardry/app/navigation.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/platform/keep_screen_on.dart';

VoiceVideoStream _stream(String streamId) => VoiceVideoStream(
  streamId: streamId,
  userId: '@alice:example.org',
  deviceId: 'DEVICE',
  displayName: 'Alice',
  source: VoiceVideoSource.screenShare,
);

VoiceCallState _call({
  VoiceConnectionStatus status = VoiceConnectionStatus.connected,
  String? roomId = '!room:example.org',
  List<VoiceVideoStream> videoStreams = const [],
  Set<String> watchedStreamIds = const {},
}) => VoiceCallState(
  status: status,
  roomId: roomId,
  videoStreams: videoStreams,
  watchedStreamIds: watchedStreamIds,
);

NavState _nav({
  String? roomId = '!room:example.org',
  MainView mainView = MainView.voice,
}) => NavState(roomId: roomId, mainView: mainView);

void main() {
  group('shouldKeepScreenOn', () {
    final s1 = _stream('s1');
    final s2 = _stream('s2');

    test('通話中にボイス画面で視聴中の配信があれば true', () {
      for (final status in [
        VoiceConnectionStatus.connecting,
        VoiceConnectionStatus.connected,
        VoiceConnectionStatus.reconnecting,
      ]) {
        expect(
          shouldKeepScreenOn(
            call: _call(
              status: status,
              videoStreams: [s1, s2],
              watchedStreamIds: {'s2'},
            ),
            nav: _nav(),
          ),
          isTrue,
        );
      }
    });

    test('未接続または roomId が未設定なら false', () {
      for (final status in [
        VoiceConnectionStatus.disconnected,
        VoiceConnectionStatus.failed,
      ]) {
        expect(
          shouldKeepScreenOn(
            call: _call(
              status: status,
              videoStreams: [s1],
              watchedStreamIds: {'s1'},
            ),
            nav: _nav(),
          ),
          isFalse,
        );
      }
      expect(
        shouldKeepScreenOn(
          call: _call(
            roomId: null,
            videoStreams: [s1],
            watchedStreamIds: {'s1'},
          ),
          nav: _nav(roomId: null),
        ),
        isFalse,
      );
    });

    test('視聴中の配信が存在しなければ false', () {
      // 未視聴
      expect(
        shouldKeepScreenOn(
          call: _call(videoStreams: [s1]),
          nav: _nav(),
        ),
        isFalse,
      );
      // 配信が終了して videoStreams が空
      expect(
        shouldKeepScreenOn(
          call: _call(watchedStreamIds: {'s1'}),
          nav: _nav(),
        ),
        isFalse,
      );
      // watchedStreamIds が別 ID
      expect(
        shouldKeepScreenOn(
          call: _call(videoStreams: [s1], watchedStreamIds: {'s2'}),
          nav: _nav(),
        ),
        isFalse,
      );
    });

    test('ボイス画面以外または別ルーム表示中なら false', () {
      final watching = _call(videoStreams: [s1], watchedStreamIds: {'s1'});
      expect(
        shouldKeepScreenOn(
          call: watching,
          nav: _nav(mainView: MainView.chat),
        ),
        isFalse,
      );
      expect(
        shouldKeepScreenOn(
          call: watching,
          nav: _nav(roomId: '!other:example.org'),
        ),
        isFalse,
      );
      expect(
        shouldKeepScreenOn(call: watching, nav: _nav(roomId: null)),
        isFalse,
      );
    });
  });

  group('KeepScreenOn', () {
    test('初期状態の false や未有効化での dispose はネイティブを呼ばない', () async {
      final calls = <bool>[];
      final controller = KeepScreenOn(
        toggle: (enabled) async => calls.add(enabled),
      );

      await controller.setEnabled(false);
      await controller.dispose();

      expect(calls, isEmpty);
    });

    test('状態変化時だけ呼び、同じ状態の重複呼び出しは抑止する', () async {
      final calls = <bool>[];
      final controller = KeepScreenOn(
        toggle: (enabled) async => calls.add(enabled),
      );

      await controller.setEnabled(true);
      await controller.setEnabled(true);
      await controller.setEnabled(false);
      await controller.setEnabled(false);

      expect(calls, [true, false]);
    });

    test('進行中の連続遷移は最新の希望状態へ収束する', () async {
      final calls = <bool>[];
      final firstGate = Completer<void>();
      final controller = KeepScreenOn(
        toggle: (enabled) {
          calls.add(enabled);
          return calls.length == 1 ? firstGate.future : Future<void>.value();
        },
      );

      // true 実行中に false → true と戻った場合は余分な false を送らない。
      final f1 = controller.setEnabled(true);
      final f2 = controller.setEnabled(false);
      final f3 = controller.setEnabled(true);
      await Future<void>.delayed(Duration.zero);
      expect(calls, [true]);

      firstGate.complete();
      await Future.wait([f1, f2, f3]);
      expect(calls, [true]);

      // true 実行中に false へ切り替わった場合は完了後に false を適用する。
      final secondGate = Completer<void>();
      final controller2 = KeepScreenOn(
        toggle: (enabled) {
          calls.add(enabled);
          return calls.length == 2 ? secondGate.future : Future<void>.value();
        },
      );
      final g1 = controller2.setEnabled(true);
      final g2 = controller2.setEnabled(false);
      await Future<void>.delayed(Duration.zero);
      secondGate.complete();
      await Future.wait([g1, g2]);
      expect(calls, [true, true, false]);
    });

    test('失敗時は警告ログを出して握りつぶし、次回呼び出しで再試行する', () async {
      final calls = <bool>[];
      final controller = KeepScreenOn(
        toggle: (enabled) async {
          calls.add(enabled);
          if (calls.length == 1) {
            throw PlatformException(code: 'failed');
          }
        },
      );
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await controller.setEnabled(true);
      expect(calls, [true]);
      expect(
        records.any(
          (r) =>
              r.loggerName == 'keep-screen-on' && r.level == lg.Level.WARNING,
        ),
        isTrue,
      );

      await controller.setEnabled(true);
      expect(calls, [true, true]);
    });

    test('dispose で有効中（進行中含む）の常時点灯を解除し、破棄後は無視する', () async {
      final calls = <bool>[];
      final gate = Completer<void>();
      final controller = KeepScreenOn(
        toggle: (enabled) {
          calls.add(enabled);
          return calls.length == 1 ? gate.future : Future<void>.value();
        },
      );

      final enabling = controller.setEnabled(true);
      await Future<void>.delayed(Duration.zero);
      final disposing = controller.dispose();
      gate.complete();
      await Future.wait([enabling, disposing]);

      expect(calls, [true, false]);

      // 破棄後の再有効化や再 dispose は何もしない。
      await controller.setEnabled(true);
      await controller.dispose();
      expect(calls, [true, false]);
    });
  });
}
