import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'package:sardry/features/voice/whip/whip_webrtc_init.dart';

// WHIP パススルー配信の field trial を固定するテスト。
// 文字列は libwebrtc の m150 で確認した Group/params/ 形式
// (rtc_base/experiments/rate_control_settings.cc の既定値
// QueueSize:350,MinBitrate:30000,DropFrame:true に対して
// DropFrame だけを反転する。QueueSize / MinBitrate を省略すると
// trial が非空のため既定値にフォールバックせず、輻輳ウィンドウの
// プッシュバック自体が無効になる)。プラグイン側はこれらの文字列を
// InitializeWithFieldTrials() へそのまま渡すだけなので、
// 形式が変われば黙って間引きが復活する。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('FlutterWebRTC.Method');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    rtc.WebRTC.initialized = false;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    rtc.WebRTC.initialized = false;
  });

  test('間引きだけをオフにする trial 文字列 (m150 の Group/params/ 形式)', () {
    expect(whipFieldTrials, <String>[
      'WebRTC-CongestionWindow/QueueSize:350,MinBitrate:30000,DropFrame:false/',
    ]);
  });

  test('initializeWebRtcForWhip は fieldTrials を options で渡す', () async {
    await initializeWebRtcForWhip();

    expect(calls, hasLength(1));
    expect(calls.single.method, 'initialize');
    final options =
        (calls.single.arguments as Map<dynamic, dynamic>)['options']
            as Map<dynamic, dynamic>;
    expect(options['fieldTrials'], whipFieldTrials);
  });

  test('LiveKit 側の後続の initialize は既定値で上書きされない', () async {
    // flutter_webrtc の invokeMethod は最初のメソッド呼び出しで
    // initialize() を呼ぼうとする。アプリが先に初期化していれば
    // これは no-op で、プロセスグローバルな field trial が
    // 既定オプションで決まり直すことはない。
    await initializeWebRtcForWhip();
    await rtc.WebRTC.initialize();
    await rtc.WebRTC.invokeMethod<void, void>('getSources');

    expect(calls.where((call) => call.method == 'initialize'), hasLength(1));
    expect(rtc.WebRTC.initialized, isTrue);
  });
}
