// Android フォアグラウンドサービスの開始・更新・停止結果の扱い（Issue #29）のテスト。

import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sardry/l10n/generated/app_localizations_ja.dart';
import 'package:sardry/platform/android_call_service.dart';

class _FakeEnLocalizations extends AppLocalizationsJa {
  _FakeEnLocalizations() : super('en');

  @override
  String get callNotificationMute => 'Mute';

  @override
  String get callNotificationDisconnect => 'Disconnect';
}

class _FakeBackend implements CallServiceBackend {
  final calls = <String>[];
  final texts = <String>[];
  List<NotificationButton> lastButtons = const [];
  final startResults = <ServiceRequestResult>[];
  final updateResults = <ServiceRequestResult>[];
  final stopResults = <ServiceRequestResult>[];
  Completer<void>? startGate;
  bool running = false;
  Object? isRunningError;

  ServiceRequestResult _next(List<ServiceRequestResult> results) =>
      results.isEmpty ? const ServiceRequestSuccess() : results.removeAt(0);

  @override
  Future<ServiceRequestResult> start({
    required String text,
    required List<NotificationButton> buttons,
  }) async {
    calls.add('start');
    texts.add(text);
    lastButtons = buttons;
    await startGate?.future;
    return _next(startResults);
  }

  @override
  Future<ServiceRequestResult> update({
    required String text,
    required List<NotificationButton> buttons,
  }) async {
    calls.add('update');
    texts.add(text);
    lastButtons = buttons;
    return _next(updateResults);
  }

  @override
  Future<ServiceRequestResult> stop() async {
    calls.add('stop');
    return _next(stopResults);
  }

  @override
  Future<bool> isRunning() async {
    calls.add('isRunning');
    final error = isRunningError;
    if (error != null) throw error;
    return running;
  }
}

void main() {
  late _FakeBackend backend;
  late AndroidCallService service;

  setUp(() {
    backend = _FakeBackend();
    service = AndroidCallService(
      onToggleMute: () {},
      onDisconnect: () {},
      backend: backend,
    );
  });

  test('開始に失敗したら稼働扱いにせず、次の更新で開始を再試行する', () async {
    backend.startResults.add(
      ServiceRequestFailure(error: ServiceTimeoutException()),
    );

    await service.update(inCall: true, muted: false, roomName: 'a');
    expect(service.isRunning, isFalse);

    await service.update(inCall: true, muted: false, roomName: 'a');
    expect(backend.calls, ['start', 'start']);
    expect(service.isRunning, isTrue);
  });

  test('開始失敗後に通話を抜けると、遅れて起動した場合に備えて停止を呼ぶ', () async {
    backend.startResults.add(
      ServiceRequestFailure(error: ServiceTimeoutException()),
    );

    await service.update(inCall: true, muted: false, roomName: 'a');
    expect(service.isRunning, isFalse);
    await service.update(inCall: false, muted: false);
    await service.dispose();
    expect(backend.calls, ['start', 'stop']);
  });

  test('開始失敗のあと停止できたら、以後は停止を呼ばない', () async {
    backend.startResults.add(ServiceRequestFailure(error: Exception('denied')));

    await service.update(inCall: true, muted: false, roomName: 'a');
    await service.update(inCall: false, muted: false);
    await service.update(inCall: false, muted: false);
    await service.dispose();
    expect(backend.calls, ['start', 'stop']);
  });

  test('再試行時に既に起動済みなら稼働扱いにして通知を更新する', () async {
    backend.startResults
      ..add(ServiceRequestFailure(error: ServiceTimeoutException()))
      ..add(ServiceRequestFailure(error: ServiceAlreadyStartedException()));

    await service.update(inCall: true, muted: false, roomName: 'a');
    await service.update(inCall: true, muted: true, roomName: 'a');
    expect(backend.calls, ['start', 'start', 'update']);
    expect(backend.texts.last, '#a（ミュート中）');
    expect(service.isRunning, isTrue);
  });

  test('更新時にサービスが止まっていたら開始からやり直す', () async {
    await service.update(inCall: true, muted: false, roomName: 'a');
    backend.updateResults.add(
      ServiceRequestFailure(error: ServiceNotStartedException()),
    );

    await service.update(inCall: true, muted: true, roomName: 'a');
    expect(backend.calls, ['start', 'update', 'start']);
    expect(backend.texts.last, '#a（ミュート中）');
    expect(service.isRunning, isTrue);
  });

  test('更新時に止まっていて再開始も失敗したら、次回また開始を試みる', () async {
    await service.update(inCall: true, muted: false, roomName: 'a');
    backend.updateResults.add(
      ServiceRequestFailure(error: ServiceNotStartedException()),
    );
    backend.startResults.add(
      ServiceRequestFailure(error: ServiceTimeoutException()),
    );

    await service.update(inCall: true, muted: true, roomName: 'a');
    expect(service.isRunning, isFalse);

    await service.update(inCall: true, muted: true, roomName: 'a');
    expect(backend.calls, ['start', 'update', 'start', 'start']);
    expect(service.isRunning, isTrue);
  });

  test('更新失敗（その他）は次回同じ内容でも更新を再試行する', () async {
    await service.update(inCall: true, muted: false, roomName: 'a');
    backend.updateResults.add(ServiceRequestFailure(error: Exception('x')));

    await service.update(inCall: true, muted: true, roomName: 'a');
    await service.update(inCall: true, muted: true, roomName: 'a');
    expect(backend.calls, ['start', 'update', 'update']);
    expect(service.isRunning, isTrue);
  });

  test('停止に失敗したら稼働扱いのまま、次回の停止で再試行する', () async {
    await service.update(inCall: true, muted: false, roomName: 'a');
    backend.stopResults.add(
      ServiceRequestFailure(error: ServiceTimeoutException()),
    );

    await service.update(inCall: false, muted: false);
    expect(service.isRunning, isTrue);

    await service.dispose();
    expect(backend.calls, ['start', 'stop', 'stop']);
    expect(service.isRunning, isFalse);
  });

  test('停止時に既に止まっていれば停止済みとして扱う', () async {
    await service.update(inCall: true, muted: false, roomName: 'a');
    backend.stopResults.add(
      ServiceRequestFailure(error: ServiceNotStartedException()),
    );

    await service.update(inCall: false, muted: false);
    expect(service.isRunning, isFalse);
  });

  test('開始待ちの間に来た状態変化は直列に処理され二重開始しない', () async {
    final gate = backend.startGate = Completer<void>();

    final first = service.update(inCall: true, muted: false, roomName: 'a');
    final second = service.update(inCall: true, muted: true, roomName: 'a');
    await Future<void>.delayed(Duration.zero);
    expect(backend.calls, ['start']);

    gate.complete();
    await Future.wait([first, second]);
    expect(backend.calls, ['start', 'update']);
  });

  test('buildCallForegroundTaskOptions は stopWithTask を指定せずロックを有効にする', () {
    final options = buildCallForegroundTaskOptions();
    expect(options.stopWithTask, isNull);
    expect(options.allowWakeLock, isTrue);
    expect(options.allowWifiLock, isTrue);
    expect(options.allowAutoRestart, isFalse);
  });

  test('syncIfInCall: 通話中でサービスが止まっていれば開始する', () async {
    backend.running = false;

    await service.syncIfInCall(inCall: true, muted: false, roomName: 'a');
    expect(backend.calls, ['isRunning', 'start']);
    expect(service.isRunning, isTrue);
  });

  test('syncIfInCall: 稼働扱いでも実際に止まっていれば開始し直す（OS 停止からの復帰）', () async {
    await service.update(inCall: true, muted: false, roomName: 'a');
    backend.running = false;

    await service.syncIfInCall(inCall: true, muted: false, roomName: 'a');
    expect(backend.calls, ['start', 'isRunning', 'start']);
    expect(service.isRunning, isTrue);
  });

  test('syncIfInCall: 稼働中なら開始も更新もせず、二重に通知を作らない', () async {
    await service.update(inCall: true, muted: false, roomName: 'a');
    backend.running = true;

    await service.syncIfInCall(inCall: true, muted: false, roomName: 'a');
    expect(backend.calls, ['start', 'isRunning']);
    expect(service.isRunning, isTrue);
  });

  test('syncIfInCall: 通話外では何もしない', () async {
    await service.syncIfInCall(inCall: false, muted: false);
    expect(backend.calls, isEmpty);
  });

  test('syncIfInCall: タイムアウト後でも実際に稼働していれば稼働扱いにして通知を更新する', () async {
    backend.startResults.add(
      ServiceRequestFailure(error: ServiceTimeoutException()),
    );

    await service.update(inCall: true, muted: false, roomName: 'a');
    expect(service.isRunning, isFalse);

    backend.running = true;
    await service.syncIfInCall(inCall: true, muted: true, roomName: 'a');
    expect(backend.calls, ['start', 'isRunning', 'update']);
    expect(backend.texts.last, '#a（ミュート中）');
    expect(service.isRunning, isTrue);
  });

  test('syncIfInCall: isRunning 確認で例外が出たら現在状態を維持して何もしない', () async {
    await service.update(inCall: true, muted: false, roomName: 'a');
    backend.isRunningError = Exception('channel error');

    await service.syncIfInCall(inCall: true, muted: false, roomName: 'a');
    expect(backend.calls, ['start', 'isRunning']);
    expect(service.isRunning, isTrue);
  });

  test('非ミュート通話中にロケールが変わったら本文が同じでも通知を更新する', () async {
    AppLocalizations current = AppLocalizationsJa();
    final localizedService = AndroidCallService(
      onToggleMute: () {},
      onDisconnect: () {},
      backend: backend,
      l10n: () => current,
    );

    await localizedService.update(inCall: true, muted: false, roomName: 'a');
    expect(backend.calls, ['start']);
    expect(backend.lastButtons.map((b) => b.text).toList(), ['ミュート', '切断']);

    // 非ミュート時は本文（#a）が同じでも、ロケールが変わっていれば update する。
    current = _FakeEnLocalizations();
    await localizedService.update(inCall: true, muted: false, roomName: 'a');
    expect(backend.calls, ['start', 'update']);
    expect(backend.lastButtons.map((b) => b.text).toList(), [
      'Mute',
      'Disconnect',
    ]);

    // 同じロケール・同じ本文なら余計な update はしない。
    await localizedService.update(inCall: true, muted: false, roomName: 'a');
    expect(backend.calls, ['start', 'update']);
  });

  test('shouldRunAndroidCallService は接続確立後だけ true', () {
    bool run(VoiceConnectionStatus status) =>
        shouldRunAndroidCallService(VoiceCallState(status: status));

    expect(run(VoiceConnectionStatus.disconnected), isFalse);
    expect(run(VoiceConnectionStatus.connecting), isFalse);
    expect(run(VoiceConnectionStatus.failed), isFalse);
    expect(run(VoiceConnectionStatus.connected), isTrue);
    expect(run(VoiceConnectionStatus.reconnecting), isTrue);
  });
}
