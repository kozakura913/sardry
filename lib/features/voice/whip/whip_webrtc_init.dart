import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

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
/// 旧フォークのピンでは `fieldTrials` キーは無視される (壊れないが
/// 効果もない)。効かせるには `fieldTrials` を読むフォークのリビジョンへ
/// ピンを進める (`block_noise_plan.md` の T1 / T5)。
Future<void> initializeWebRtcForWhip() async {
  await rtc.WebRTC.initialize(
    options: <String, dynamic>{'fieldTrials': whipFieldTrials},
  );
}
