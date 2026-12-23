import 'dart:io' show Platform;

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:logger/logger.dart' as pkg_logger;

import '../../../core/logging.dart';

/// WHIP パススルー配信で適用する field trial。
///
/// VideoStreamEncoder は輻輳ウィンドウのプッシュバックで GOP を無視して
/// 周期的にフレームを間引く。配信途中で 1 枚でも失われると、後続の
/// デルタフレームは参照写真を失い、OBS は PLI / FIR を無視するので
/// 視聴側は次のキーフレームまでブロックノイズを出す。
/// m150 の `RateControlSettings` は trial が空のときだけ既定値
/// (`QueueSize:350,MinBitrate:30000,DropFrame:true`) を使うため、
/// `DropFrame:false` だけを渡すと `QueueSize` / `MinBitrate` が未指定の
/// ままになり、輻輳ウィンドウのプッシュバック自体が無効になる。
/// 既定と同じ `QueueSize` / `MinBitrate` を明示して `DropFrame` だけを
/// 反転すると、間引きは止まり、圧力はビットレート側 (ペーサキューの
/// 増加による遅延または実損失) へ移る。トレードオフの実測は
/// `docs/design/obs_whip/block_noise_plan.md` のステージ 1 を参照。
/// 比較のためこの行を消して再ビルドできる。
const List<String> whipFieldTrials = <String>[
  'WebRTC-CongestionWindow/QueueSize:350,MinBitrate:30000,DropFrame:false/',
];

/// LiveKit が flutter_webrtc を触る前にプラグインを初期化する。
///
/// field trial はプロセスグローバルで、最初の `initialize()` だけが
/// 効く。flutter_webrtc の `invokeMethod` は最初のメソッド呼び出しで
/// 既定オプションによる初期化を済ませてしまう (`WebRTC.initialized` は
/// Dart の静的状態) ので、LiveKit より先にここを呼ぶ必要がある。
/// ピンを張っているフォーク (`d4483df`) は `fieldTrials` キーを読むので
/// trial は効く。古いピンに戻るとキーを黙って無視する (壊れないが
/// 効かなくなるだけ)。ピンは `pubspec.yaml` で確認すること。
Future<void> initializeWebRtcForWhip() async {
  await rtc.WebRTC.initialize(
    options: <String, dynamic>{'fieldTrials': whipFieldTrials},
  );
  enableWhipNativeLogs();
}

/// libwebrtc のネイティブログをアプリのログへ送る。
///
/// flutter_webrtc は、`Helper.setLogger` でシンクが付けられている場合のみ
/// ネイティブログを Dart へ転送する。既定の重大度は 'none' (無効)。
/// アプリ起動時に `SARDRY_WEBRTC_LOG` を
/// verbose|info|warning|error のいずれかに設定すると有効になる。
/// ビルドモードは問わない。リリースビルドでも、ログシンクを登録すると
/// libwebrtc の最小重大度が引き下げられるため (`rtc_base/logging.cc` の
/// `AddLogToStream` が `g_min_severity` を下げる)、RTC_LOG の行は届く。
/// WHIP の調査用: `VideoStreamEncoder` の破棄行
/// ("Dropping frame. Too large for target bitrate."、
/// "Number of frames: captured ...") と、パススルーエンコーダーの
/// キーフレーム要求・待機行が主対象になる。
/// リレー自身の std::cerr 出力はここでは拾えない。確認するなら
/// アプリをターミナルから起動する。
void enableWhipNativeLogs() {
  final severity = Platform.environment['SARDRY_WEBRTC_LOG'];
  if (severity == null || severity.isEmpty) {
    return;
  }
  rtc.Helper.setLogger(pkg_logger.Logger(output: _WebrtcLogOutput()), severity);
}

/// flutter_webrtc が要求する package:logger の出力先を、アプリのロガーへ橋渡しする。
class _WebrtcLogOutput extends pkg_logger.LogOutput {
  _WebrtcLogOutput();

  @override
  void output(pkg_logger.OutputEvent event) {
    for (final line in event.lines) {
      log('webrtc').info(line);
    }
  }
}
