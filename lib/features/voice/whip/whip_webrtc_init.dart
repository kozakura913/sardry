import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:logger/logger.dart' as pkg_logger;

import '../../../core/logging.dart';

/// WHIP パススルー配信で適用する field trial。
///
/// VideoStreamEncoder は輻輳ウィンドウのプッシュバックで GOP を無視して
/// 周期的にフレームを間引く。配信途中で 1 枚でも失われると、後続の
/// デルタフレームは参照写真を失い、OBS は PLI / FIR を無視するので
/// 視聴側は次のキーフレームまでブロックノイズを出す。
/// `DropFrame:false` はプッシュバックをビットレート側へ移すため、
/// 間引きは止まり、圧力は遅延 (ペーサキューの増加) または実損失に
/// 化ける。トレードオフの実測は `docs/design/obs_whip/block_noise_plan.md`
/// のステージ 1 を参照。比較のためこの行を消して再ビルドできる。
const List<String> whipFieldTrials = <String>[
  'WebRTC-CongestionWindow/DropFrame:false/',
];

/// LiveKit が flutter_webrtc を触る前にプラグインを初期化する。
///
/// field trial はプロセスグローバルで、最初の `initialize()` だけが
/// 効く。flutter_webrtc の `invokeMethod` は最初のメソッド呼び出しで
/// 既定オプションによる初期化を済ませてしまう (`WebRTC.initialized` は
/// Dart の静的状態) ので、LiveKit より先にここを呼ぶ必要がある。
/// ピンを張っているフォーク (`76e47e8`) は `fieldTrials` キーを読むので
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
/// デバッグビルドを起動するときに `SARDRY_WEBRTC_LOG` を
/// verbose|info|warning|error のいずれかに設定すると有効になる。
/// WHIP の調査 (scalabilityMode の校验、エンコーダ設定など) 用。
void enableWhipNativeLogs() {
  final severity = Platform.environment['SARDRY_WEBRTC_LOG'];
  if (!kDebugMode || severity == null || severity.isEmpty) {
    return;
  }
  rtc.Helper.setLogger(
    pkg_logger.Logger(output: _WebrtcLogOutput()),
    severity,
  );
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
