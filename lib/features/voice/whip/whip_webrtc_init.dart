import 'dart:io' show Platform;

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:logger/logger.dart' as pkg_logger;

import '../../../core/logging.dart';

/// WHIP パススルー配信で適用する field trial。
///
/// m150 の輻輳ウィンドウ・プッシュバック
/// (`modules/congestion_controller/goog_cc/congestion_window_pushback_controller.cc`)
/// は、未 ACK データが輻輳ウィンドウのデータウィンドウを超えると
/// 帯域推定へ係数を掛け (0.9 / 0.95 のラチェット)、MinBitrate より下へは
/// 下げない — ただし元の推定が MinBitrate 未満なら推定へ従う。
/// 実測で AV1 だけ目標ビットレートが 2.3 Mbps に Collapse し、同じ回線の
/// H264 では 14 Mbps まで上がる (回線自体は問題ない)。AV1 はキーフレーム
/// が巨大 (hugeFramesSent ≈ キーフレーム数で秒に 1 発の 100KB 級) なため
/// 未 ACK データがウィンドウを超え、係数が下がり続ける形と読める。
/// MinBitrate の下限を publish 上限と同じ 30 Mbps にすると下限が常に
/// 推定より上になり、係数が実質無効化される (プッシュバックオフ)。
/// 圧力はペーサキューの遅延へ移るが、H264 実測 14 Mbps は回線に余裕が
/// あることを示している。実際の回線速度が OBS のビットレート未満の環境
/// ではリスクになるので A/B 実験扱い。比較実測は
/// `docs/design/obs_whip/block_noise_plan.md` のステージ 1 を参照。
/// 比較のためこの行を消して再ビルドできる。
const List<String> whipFieldTrials = <String>[
  'WebRTC-CongestionWindow/QueueSize:350,MinBitrate:30000000,DropFrame:false/',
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
