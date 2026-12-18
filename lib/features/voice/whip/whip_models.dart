// OBS WHIP 入力で使用される純粋な Dart モデル。
//
// WHIP サーバーとセッションは sardry に、エンコード済みリレーは
// flutter-webrtc にそれぞれ実装されているため、これらのモデルが
// リレーの型に依存することはない。

import 'package:meta/meta.dart';

/// デフォルトの WHIP ポート。1024 未満の特権ポートは避ける。
const int kDefaultWhipPort = 15944;

/// WHIP のポートとして許す最小値。
const int kMinWhipPort = 1024;

/// WHIP のポートとして許す最大値。
const int kMaxWhipPort = 65535;

/// WHIP の設定で保存するポートの範囲を丸める。
int clampWhipPort(int port) => port.clamp(kMinWhipPort, kMaxWhipPort);

/// WHIP 経由で受け付けるビデオコーデック。
///
/// H.264 と AV1 のみをパススルーし、それ以外がネゴシエートされた場合は
/// エラーにする。OBS が両方を提示したときの優先順位は H.264 を先にする。
enum WhipVideoCodec {
  h264,
  av1;

  /// エンコード済みリレーが報告するコーデック名から変換する。
  /// 未知の名前は null を返す。
  static WhipVideoCodec? fromName(String name) => switch (name.toLowerCase()) {
    'h264' => WhipVideoCodec.h264,
    'av1' => WhipVideoCodec.av1,
    _ => null,
  };
}

/// WHIP セッションが終了した理由。
enum WhipEndReason {
  /// OBS から DELETE を受けた、またはピア接続が閉じた。
  clientClosed,

  /// サーバー側で停止した (タブを閉じた、通話から抜けたなど)。
  stopped,

  /// ピア接続が failed になった。
  connectionFailed,

  /// 対応していないビデオコーデックがネゴシエートされた。
  unsupportedVideoCodec,

  /// 対応していない音声コーデックがネゴシエートされた。
  unsupportedAudioCodec,

  /// セッションの作成に失敗した。
  setupFailed,
}

/// WHIP の接続設定。有効化フラグは持たず、対応環境では常に使える。
@immutable
class WhipConfig {
  const WhipConfig({required this.port, required this.token});

  /// サーバーが待ち受けるポート。
  final int port;

  /// OBS が Authorization ヘッダーに載せるベアラートークン。
  final String token;

  WhipConfig copyWith({int? port, String? token}) =>
      WhipConfig(port: port ?? this.port, token: token ?? this.token);

  @override
  bool operator ==(Object other) =>
      other is WhipConfig && other.port == port && other.token == token;

  @override
  int get hashCode => Object.hash(port, token);

  /// トークンはログへ出さないため、表示には載せない。
  @override
  String toString() => 'WhipConfig(port: $port)';
}

/// WHIP セッションの進行状態。
sealed class WhipState {
  const WhipState();
}

/// アイドル状態。OBS の配信を待機中。
final class WhipStateIdle extends WhipState {
  const WhipStateIdle();
}

/// オファーが受理され、接続が確立されるのを待機中。
final class WhipStateConnecting extends WhipState {
  const WhipStateConnecting();
}

/// 接続済み。最初のキーフレームがまだ届いていないため開始できない。
final class WhipStateConnected extends WhipState {
  const WhipStateConnected();
}

/// 配信中。画面共有を開始できる。
final class WhipStateStreaming extends WhipState {
  const WhipStateStreaming({
    required this.width,
    required this.height,
    required this.codec,
    required this.hasAudio,
  });

  /// リレーが転送した最新フレームについて報告する幅。
  final int width;

  /// リレーが転送した最新フレームについて報告する高さ。
  final int height;

  /// パススルーしているビデオコーデック。
  final WhipVideoCodec codec;

  /// 音声が届いているか。届いていない場合は音声なしで共有する。
  final bool hasAudio;
}

/// セッションの終了。理由を添える。
final class WhipStateEnded extends WhipState {
  const WhipStateEnded(this.reason);

  final WhipEndReason reason;
}

/// WHIP サーバーの実行状態。
sealed class WhipServerState {
  const WhipServerState();
}

/// 待受けしていない。
final class WhipServerStopped extends WhipServerState {
  const WhipServerStopped();
}

/// 待ち受けている。[port] は実際にバインドしたポート。
final class WhipServerListening extends WhipServerState {
  const WhipServerListening(this.port);

  final int port;
}

/// 待受けに失敗した。原因はエラーメッセージとして出す。
final class WhipServerStartFailed extends WhipServerState {
  const WhipServerStartFailed(this.error);

  final Object error;
}
