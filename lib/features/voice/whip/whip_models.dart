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

/// OBS 入力のプレビューを有効にするかの既定値。
const bool kDefaultWhipPreviewEnabled = true;

/// 他 PC からの接続を受け入れるかの既定値 (オフなら 127.0.0.1 だけ)。
const bool kDefaultWhipAllowRemote = false;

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

  /// 音声リレーを作れなかった (映像は継続する場合がある)。
  audioRelayFailed,

  /// セッションの作成に失敗した。
  setupFailed,
}

/// WHIP の接続設定。有効化フラグは持たず、対応環境では常に使える。
@immutable
class WhipConfig {
  const WhipConfig({
    required this.port,
    required this.token,
    this.allowRemote = kDefaultWhipAllowRemote,
  });

  /// サーバーが待ち受けるポート。
  final int port;

  /// OBS が Authorization ヘッダーに載せるベアラートークン。
  final String token;

  /// 0.0.0.0 で待ち受けて、他の PC からも受け付けるか。
  final bool allowRemote;

  WhipConfig copyWith({int? port, String? token, bool? allowRemote}) =>
      WhipConfig(
        port: port ?? this.port,
        token: token ?? this.token,
        allowRemote: allowRemote ?? this.allowRemote,
      );

  @override
  bool operator ==(Object other) =>
      other is WhipConfig &&
      other.port == port &&
      other.token == token &&
      other.allowRemote == allowRemote;

  @override
  int get hashCode => Object.hash(port, token, allowRemote);

  /// トークンはログへ出さないため、表示には載せない。
  @override
  String toString() => 'WhipConfig(port: $port, allowRemote: $allowRemote)';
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
    this.audioRelayEnabled = true,
  });

  /// リレーが転送した最新フレームについて報告する幅。
  final int width;

  /// リレーが転送した最新フレームについて報告する高さ。
  final int height;

  /// パススルーしているビデオコーデック。
  final WhipVideoCodec codec;

  /// 音声が届いているか。届いていない場合は音声なしで共有する。
  final bool hasAudio;

  /// 音声リレーが動いているか。作れなかった場合は false で映像だけ転送する。
  final bool audioRelayEnabled;

  WhipStateStreaming copyWith({int? width, int? height}) => WhipStateStreaming(
    width: width ?? this.width,
    height: height ?? this.height,
    codec: codec,
    hasAudio: hasAudio,
    audioRelayEnabled: audioRelayEnabled,
  );
}

/// セッションの終了。理由と原因を添える。
final class WhipStateEnded extends WhipState {
  const WhipStateEnded(this.reason, {this.error});

  final WhipEndReason reason;

  /// 終了に至ったエラー (対応外コーデックやリレー作成失敗など)。
  final Object? error;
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
  const WhipServerListening(
    this.port, {
    this.allowRemote = kDefaultWhipAllowRemote,
  });

  final int port;

  /// 0.0.0.0 で待ち受けているか (false は 127.0.0.1 だけ)。
  final bool allowRemote;

  /// 待受けアドレスの表示 (`127.0.0.1` か `0.0.0.0`)。
  String get bindHost => allowRemote ? '0.0.0.0' : '127.0.0.1';
}

/// 待受けに失敗した。原因はエラーメッセージとして出す。
final class WhipServerStartFailed extends WhipServerState {
  const WhipServerStartFailed(this.error);

  final Object error;
}

/// ピア接続の接続状態 (WHIP 層で使う形に丸める)。
enum WhipConnectionState {
  connecting,
  connected,
  completed,
  disconnected,
  failed,
  closed,
}

/// リレーのライフサイクルイベント。
///
/// flutter-webrtc のイベント型を UI に漏らさないため、WHIP 側で変換する。
sealed class WhipRelayEvent {
  const WhipRelayEvent();
}

/// 最初のキーフレームが届いた。このフレームから転送が始まる。
final class WhipRelayFirstKeyFrame extends WhipRelayEvent {
  const WhipRelayFirstKeyFrame({this.codec});

  /// リレーが転送している映像コーデック (まだ不明なら null)。
  final WhipVideoCodec? codec;
}

/// 転送している映像の解像度が変化した。
final class WhipRelayResolutionChanged extends WhipRelayEvent {
  const WhipRelayResolutionChanged(this.width, this.height);

  final int width;
  final int height;
}

/// リレーが終わった (dispose かピア接続のクローズ)。
final class WhipRelayEnded extends WhipRelayEvent {
  const WhipRelayEnded();
}

/// エンコード済みリレーの統計。
final class WhipRelayStats {
  const WhipRelayStats({
    this.frames = 0,
    this.keyFrames = 0,
    this.dropped = 0,
    this.width = 0,
    this.height = 0,
    this.codec,
    this.audioPackets = 0,
    this.audioDropped = 0,
  });

  /// ローカルソースへ転送したフレーム数。
  final int frames;

  /// 転送したフレームのうちキーフレームの数。
  final int keyFrames;

  /// 対応外コーデックや最初のキーフレーム前などで捨てられたフレーム数。
  final int dropped;

  /// 直近の転送フレームが報告する幅 (まだなら 0)。
  final int width;

  /// 直近の転送フレームが報告する高さ (まだなら 0)。
  final int height;

  /// 転送している映像コーデック (まだなら null)。
  final WhipVideoCodec? codec;

  /// 音声リレーが受け付けた Opus パケット数。
  final int audioPackets;

  /// Opus でないなどの理由で捨てられた音声パケット数。
  final int audioDropped;
}

/// SDP のメディア記述 (m= とそれに続く a=)。
final class WhipSdpMedia {
  WhipSdpMedia({
    required this.kind,
    required this.payloadTypes,
    required this.codecs,
    this.fmtp = const {},
    this.direction = 'sendrecv',
  });

  /// 'video' または 'audio'。
  final String kind;

  /// m= 行のフォーマットリスト (ペイロードタイプ)。
  final List<String> payloadTypes;

  /// a=rtpmap から作るペイロードタイプごとの符号。
  /// 値は小文字にしたエンコーディング名 (例 `h264`, `opus`, `av1`)。
  final Map<String, String> codecs;

  /// a=fmtp から作るペイロードタイプごとのパラメータ。
  final Map<String, String> fmtp;

  /// a=sendonly / a=recvonly / a=inactive が付いていた方向。
  String direction;

  /// このメディアが送受信しているか (inactive でないか)。
  bool get active => direction != 'inactive';

  /// ペイロードタイプの符号名。未知なら空文字。
  String codecName(String payloadType) => codecs[payloadType] ?? '';

  @override
  String toString() => 'WhipSdpMedia($kind, pt: ${payloadTypes.length})';
}

/// SDP をメディア記述へ解析する (WHIP に必要な範囲だけ)。
///
/// `v=` 行より前 (セッション記述) は無視する。`a=rtpmap:<pt> <encoding>/...`
/// と `a=fmtp:<pt> ...` をペイロードタイプに紐付け、`a=sendonly` などを
/// 方向として拾う。ペイロードタイプを含まない m= 行 (DTLS/SCTP など) は
/// 結果に入れない。
List<WhipSdpMedia> parseWhipSdpMedia(String sdp) {
  final media = <WhipSdpMedia>[];
  if (!sdp.contains('v=')) return media;
  final lines = sdp.split('\n');
  WhipSdpMedia? current;
  for (final raw in lines) {
    final line = raw.trim();
    if (line.startsWith('m=')) {
      final fields = line.substring(2).split(' ');
      if (fields.length < 3) continue;
      final kind = fields[0];
      // WHIP が扱うのは音声と映像だけ (datachannel などは数えない)。
      if (kind != 'audio' && kind != 'video') continue;
      final payloadTypes = fields.sublist(3);
      if (payloadTypes.isEmpty) continue;
      current = WhipSdpMedia(
        kind: kind,
        payloadTypes: payloadTypes,
        codecs: <String, String>{},
        fmtp: <String, String>{},
      );
      media.add(current);
      continue;
    }
    if (current == null) continue;
    if (line == 'a=sendonly' || line == 'a=recvonly' || line == 'a=inactive') {
      current.direction = line.substring(2);
      continue;
    }
    if (line.startsWith('a=rtpmap:')) {
      final rest = line.substring('a=rtpmap:'.length);
      final space = rest.indexOf(' ');
      if (space <= 0) continue;
      final pt = rest.substring(0, space);
      final encoding = rest
          .substring(space + 1)
          .split('/')
          .first
          .trim()
          .toLowerCase();
      if (encoding.isEmpty) continue;
      current.codecs[pt] = encoding;
      continue;
    }
    if (line.startsWith('a=fmtp:')) {
      final rest = line.substring('a=fmtp:'.length);
      final space = rest.indexOf(' ');
      if (space <= 0) continue;
      final pt = rest.substring(0, space);
      final params = rest.substring(space + 1).trim();
      if (params.isNotEmpty) {
        current.fmtp[pt] = params;
      }
    }
  }
  return media;
}

/// SDP の解析失敗。HTTP では 400 にマップする。
class WhipSdpException extends FormatException {
  WhipSdpException(super.message);
}

/// 対応していない映像コーデックしかネゴシエートされない。
class WhipUnsupportedVideoCodecException extends WhipSdpException {
  WhipUnsupportedVideoCodecException(this.offeredCodecs)
    : super('H.264 / AV1 がネゴシエートされませんでした');

  /// オファー側が提示した映像コーデック (ログと UI 向け)。
  final List<String> offeredCodecs;
}

/// 対応していない音声コーデックがネゴシエートされた (警告扱い)。
class WhipUnsupportedAudioCodecException extends WhipSdpException {
  WhipUnsupportedAudioCodecException(this.offeredCodecs)
    : super('Opus がネゴシエートされませんでした');

  /// オファー側が提示した音声コーデック。
  final List<String> offeredCodecs;
}

/// リレーが報告するコーデック名を WHIP のコーデックへ変換する。
WhipVideoCodec? whipCodecFromRelayName(String name) =>
    WhipVideoCodec.fromName(name.trim());

/// オファーから優先順位で選ぶ映像コーデック。
///
/// OBS が H.264 と AV1 の両方を提示した場合は H.264 を先にする。
/// 対応コーデックが無い場合は null。
WhipVideoCodec? pickWhipVideoCodec(Iterable<WhipSdpMedia> videoMedia) {
  for (final codec in WhipVideoCodec.values) {
    for (final media in videoMedia) {
      if (!media.active) continue;
      final negotiated = media.payloadTypes.any(
        (pt) => media.codecName(pt).startsWith(codec.name),
      );
      if (negotiated) return codec;
    }
  }
  return null;
}

/// オファーの音声メディアに Opus があるか。
bool whipOfferHasOpus(Iterable<WhipSdpMedia> audioMedia) {
  for (final media in audioMedia) {
    if (!media.active) continue;
    if (media.payloadTypes.any(
      (pt) => media.codecName(pt).startsWith('opus'),
    )) {
      return true;
    }
  }
  return false;
}
