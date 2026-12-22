// 既定の heicConverterProvider と既定 MethodChannel の連携テスト。

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/platform/heic_converter.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart'
    show OsHeicToJpegConverter;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final input = Uint8List.fromList([1, 2, 3, 4]);
  final output = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 5, 6]);

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('既定の heicConverterProvider は Android で既定チャネルを呼ぶ', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = <MethodCall>[];
    const channel = MethodChannel(OsHeicToJpegConverter.defaultChannelName);
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return output;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final converter = container.read(heicConverterProvider);
    final result = await converter(input);

    expect(
      OsHeicToJpegConverter.defaultChannelName,
      'com.tomadoi.app.sardry/image',
    );
    expect(result, output);
    expect(calls, hasLength(1));
    expect(calls.single.method, 'convertHeicToJpeg');
    expect(calls.single.method, OsHeicToJpegConverter.defaultMethodName);
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['bytes'], input);
    expect(args['quality'], 90);
  });

  test('既定の heicConverterProvider は非対応プラットフォームでチャネルを呼ばず null を返す', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    var called = false;
    const channel = MethodChannel(OsHeicToJpegConverter.defaultChannelName);
    messenger.setMockMethodCallHandler(channel, (call) async {
      called = true;
      return output;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final converter = container.read(heicConverterProvider);

    expect(await converter(input), isNull);
    expect(called, isFalse);
  });
}
