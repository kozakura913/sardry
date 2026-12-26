import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:sardry/core/logging.dart';
import 'package:sardry/features/voice/whip/whip_webrtc_init.dart';

// WHIP パススルー配信の field trial を固定するテスト。
// 文字列は libwebrtc の m150 で確認した Group/params/ 形式。
// DropFrame をオフにしたうえで、MinBitrate を publish 上限と同じ
// 30 Mbps に引き上げる (下限が帯域推定より上になるため、
// 輻輳ウィンドウ・プッシュバックの係数が実質無効になる)。
// プラグイン側はこれらの文字列を InitializeWithFieldTrials() へ
// そのまま渡すだけなので、形式が変われば黙って間引きが復活する。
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
    resetWhipNativeLogsConfiguredForTest();
  });

  test('間引きとビットレート押し戻しをオフにする trial 文字列', () {
    expect(whipFieldTrials, <String>[
      'WebRTC-CongestionWindow/QueueSize:350,MinBitrate:30000000,'
          'DropFrame:false/',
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

  group('isWhipDebugEnabled', () {
    test('1 / true / yes / verbose を大文字小文字・前後空白無視で true と判定する', () {
      for (final value in [
        '1',
        'true',
        'TRUE',
        ' True ',
        'yes',
        'YES',
        'verbose',
        ' VERBOSE ',
      ]) {
        expect(
          isWhipDebugEnabled(environment: {'SARDRY_WHIP_DEBUG': value}),
          isTrue,
          reason: 'value=$value',
        );
      }
    });

    test('0 / false / 空文字 / 未設定 / その他は false と判定する', () {
      expect(isWhipDebugEnabled(environment: const {}), isFalse);
      for (final value in ['0', 'false', 'FALSE', '', '  ', 'no', 'info']) {
        expect(
          isWhipDebugEnabled(environment: {'SARDRY_WHIP_DEBUG': value}),
          isFalse,
          reason: 'value=$value',
        );
      }
    });
  });

  group('enableWhipNativeLogs', () {
    test('SARDRY_WHIP_DEBUG=1 で info レベルを設定し設定済みフラグを立てる', () {
      final recorded = <String>[];
      final logs = <String>[];
      final sub = log('voice').onRecord.listen((r) => logs.add(r.message));
      addTearDown(sub.cancel);

      enableWhipNativeLogs(
        environment: const {'SARDRY_WHIP_DEBUG': '1'},
        setLogger: (_, severity) => recorded.add(severity),
      );

      expect(recorded, ['info']);
      expect(whipNativeLogsConfigured, isTrue);
      expect(logs.any((m) => m.contains('severity=info')), isTrue);
    });

    test('SARDRY_WHIP_DEBUG=verbose で verbose レベルを設定する', () {
      final recorded = <String>[];

      enableWhipNativeLogs(
        environment: const {'SARDRY_WHIP_DEBUG': 'verbose'},
        setLogger: (_, severity) => recorded.add(severity),
      );

      expect(recorded, ['verbose']);
      expect(whipNativeLogsConfigured, isTrue);
    });

    test('SARDRY_WEBRTC_LOG が SARDRY_WHIP_DEBUG より優先される', () {
      final recorded = <String>[];

      enableWhipNativeLogs(
        environment: const {
          'SARDRY_WEBRTC_LOG': 'warning',
          'SARDRY_WHIP_DEBUG': 'verbose',
        },
        setLogger: (_, severity) => recorded.add(severity),
      );

      expect(recorded, ['warning']);
      expect(whipNativeLogsConfigured, isTrue);
    });

    test('どちらも未設定・無効なら setLogger を呼ばずフラグも立たない', () {
      final recorded = <String>[];

      enableWhipNativeLogs(
        environment: const {'SARDRY_WHIP_DEBUG': '0'},
        setLogger: (_, severity) => recorded.add(severity),
      );

      expect(recorded, isEmpty);
      expect(whipNativeLogsConfigured, isFalse);
    });

    test(
      'SARDRY_WEBRTC_LOG=none はネイティブログを無効化し、診断タイマーは SARDRY_WHIP_DEBUG に従う',
      () {
        final recorded = <String>[];

        enableWhipNativeLogs(
          environment: const {'SARDRY_WEBRTC_LOG': 'none'},
          setLogger: (_, severity) => recorded.add(severity),
        );
        expect(recorded, isEmpty);
        expect(whipNativeLogsConfigured, isFalse);
        expect(
          isWhipDiagnosticLoggingEnabled(
            environment: const {'SARDRY_WEBRTC_LOG': 'none'},
          ),
          isFalse,
        );
        expect(
          isWhipDiagnosticLoggingEnabled(
            environment: const {
              'SARDRY_WEBRTC_LOG': 'NONE',
              'SARDRY_WHIP_DEBUG': '1',
            },
          ),
          isTrue,
        );
      },
    );

    test('FLUTTER_TEST が含まれる環境では setLogger を呼ばない', () {
      final recorded = <String>[];

      enableWhipNativeLogs(
        environment: const {'FLUTTER_TEST': 'true', 'SARDRY_WHIP_DEBUG': '1'},
        setLogger: (_, severity) => recorded.add(severity),
      );

      expect(recorded, isEmpty);
      expect(whipNativeLogsConfigured, isFalse);
    });
  });
}
