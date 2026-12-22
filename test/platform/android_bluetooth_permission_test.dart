// Android 12+ の BLUETOOTH_CONNECT 実行時権限ヘルパーのテスト。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/platform/android_bluetooth_permission.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.tomadoi.app.sardry/permissions');
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  void mockHandler(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          calls.add(call);
          return handler(call);
        });
  }

  test('Android 以外ではチャネルを呼ばず true を返す', () async {
    final permission = AndroidBluetoothPermission(
      channel: channel,
      isAndroid: () => false,
    );
    expect(await permission.request(), isTrue);
    expect(calls, isEmpty);
  });

  test('Android では requestBluetoothConnect を呼び、許可結果を返す', () async {
    mockHandler((call) async => true);
    final permission = AndroidBluetoothPermission(
      channel: channel,
      isAndroid: () => true,
    );
    expect(await permission.request(), isTrue);
    expect(calls.map((c) => c.method), ['requestBluetoothConnect']);
  });

  test('拒否された場合は false を返す', () async {
    mockHandler((call) async => false);
    final permission = AndroidBluetoothPermission(
      channel: channel,
      isAndroid: () => true,
    );
    expect(await permission.request(), isFalse);
  });

  test('null の結果は false として扱う', () async {
    mockHandler((call) async => null);
    final permission = AndroidBluetoothPermission(
      channel: channel,
      isAndroid: () => true,
    );
    expect(await permission.request(), isFalse);
  });

  test('PlatformException でも例外を投げず false を返す', () async {
    mockHandler((call) async {
      throw PlatformException(code: 'denied');
    });
    final permission = AndroidBluetoothPermission(
      channel: channel,
      isAndroid: () => true,
    );
    expect(await permission.request(), isFalse);
  });

  test('同時呼び出しはネイティブへの 1 回の要求結果を共有する', () async {
    final completer = Completer<Object?>();
    mockHandler((call) => completer.future);
    final permission = AndroidBluetoothPermission(
      channel: channel,
      isAndroid: () => true,
    );

    final first = permission.request();
    final second = permission.request();
    await Future<void>.delayed(Duration.zero);
    expect(calls, hasLength(1));

    completer.complete(true);
    expect(await Future.wait([first, second]), [isTrue, isTrue]);
  });

  test('完了後の次の呼び出しは再度ネイティブに確認する', () async {
    mockHandler((call) async => true);
    final permission = AndroidBluetoothPermission(
      channel: channel,
      isAndroid: () => true,
    );

    expect(await permission.request(), isTrue);
    expect(await permission.request(), isTrue);
    expect(calls, hasLength(2));
  });
}
