// vad_gate.dart のテスト。

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/vad_gate.dart';

void main() {
  group('VadGate', () {
    test('しきい値以上ですぐ開く', () {
      final g = VadGate(thresholdDb: -40);
      expect(g.isOpen, isFalse);
      expect(g.feed(-60, 0), isFalse);
      expect(g.isOpen, isFalse);
      expect(g.feed(-40, 10), isTrue);
      expect(g.isOpen, isTrue);
    });

    test('しきい値を下回って 300ms 続いたら閉じる', () {
      final g = VadGate(thresholdDb: -40)..feed(-20, 0);
      expect(g.feed(-60, 100), isFalse);
      expect(g.feed(-60, 200), isFalse);
      expect(g.feed(-60, 399), isFalse);
      expect(g.isOpen, isTrue);
      expect(g.feed(-60, 400), isTrue);
      expect(g.isOpen, isFalse);
    });

    test('途中で声が戻ればヒステリシスはやり直し', () {
      final g = VadGate(thresholdDb: -40)..feed(-20, 0);
      g
        ..feed(-60, 100)
        ..feed(-60, 350)
        ..feed(-30, 380) // 再び発話
        ..feed(-60, 400);
      expect(g.feed(-60, 699), isFalse);
      expect(g.isOpen, isTrue);
      expect(g.feed(-60, 700), isTrue);
      expect(g.isOpen, isFalse);
    });

    test('しきい値の変更が反映される', () {
      final g = VadGate(thresholdDb: -40);
      g.thresholdDb = -70;
      expect(g.feed(-60, 0), isTrue);
    });

    test('hangoverMs を変えられる', () {
      final g = VadGate(thresholdDb: -40, hangoverMs: 100)..feed(0, 0);
      g.feed(-90, 10);
      expect(g.feed(-90, 110), isTrue);
    });

    test('reset で閉じる', () {
      final g = VadGate(thresholdDb: -40)..feed(0, 0);
      g.reset();
      expect(g.isOpen, isFalse);
    });
  });

  group('meterStalled', () {
    test('まだ 1 フレームも届いていなければ途絶えとはみなさない', () {
      expect(meterStalled(lastFrameMs: null, nowMs: 100000), isFalse);
    });

    test('最後のフレームからタイムアウト以上空いたら途絶え', () {
      expect(
        meterStalled(lastFrameMs: 1000, nowMs: 1000 + kMeterStallTimeoutMs - 1),
        isFalse,
      );
      expect(
        meterStalled(lastFrameMs: 1000, nowMs: 1000 + kMeterStallTimeoutMs),
        isTrue,
      );
    });

    test('タイムアウトを指定できる', () {
      expect(meterStalled(lastFrameMs: 0, nowMs: 499, timeoutMs: 500), isFalse);
      expect(meterStalled(lastFrameMs: 0, nowMs: 500, timeoutMs: 500), isTrue);
    });
  });

  group('レベル計算', () {
    Uint8List pcm16(List<int> samples) {
      final b = ByteData(samples.length * 2);
      for (var i = 0; i < samples.length; i++) {
        b.setInt16(i * 2, samples[i], Endian.little);
      }
      return b.buffer.asUint8List();
    }

    test('無音は -100 dBFS', () {
      expect(pcm16RmsDb(pcm16(List.filled(160, 0))), kSilenceDb);
      expect(pcm16RmsDb(Uint8List(0)), kSilenceDb);
    });

    test('フルスケールの矩形波はほぼ 0 dBFS', () {
      final s = [for (var i = 0; i < 160; i++) i.isEven ? 32767 : -32768];
      expect(pcm16RmsDb(pcm16(s)), closeTo(0, 0.01));
    });

    test('振幅 0.5 の正弦波は約 -9 dBFS', () {
      final s = [
        for (var i = 0; i < 480; i++)
          (0.5 * 32767 * math.sin(2 * math.pi * i / 48)).round(),
      ];
      // 0.5 / sqrt(2) → -9.03 dB
      expect(pcm16RmsDb(pcm16(s)), closeTo(-9.03, 0.05));
    });

    test('float32 も計算できる', () {
      final b = ByteData(4 * 4);
      for (var i = 0; i < 4; i++) {
        b.setFloat32(i * 4, i.isEven ? 0.1 : -0.1, Endian.little);
      }
      expect(float32RmsDb(b.buffer.asUint8List()), closeTo(-20, 0.01));
    });
  });
}
