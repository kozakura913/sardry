// ローカル画面共有配信（キャプチャ元の列挙・事前取得・開始・停止・設定反映）の制御。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:meta/meta.dart';

import '../../../core/logging.dart';
import '../broadcast_settings.dart';
import '../screen_share_options.dart';
import '../voice_error_format.dart';
import '../voice_models.dart';
import '../whip/whip_models.dart';
import '../whip/whip_webrtc_init.dart' show isWhipDiagnosticLoggingEnabled;
import 'voice_track_utils.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// 画面共有トラックの生成関数（テスト差し替え用）。
///
/// システム音声も共有する場合は映像と画面共有音声（`screenShareAudio`）の
/// 2 本が返る。映像だけでよい場合は映像 1 本だけが返る。
typedef ScreenShareTracksFactory = Future<List<lk.LocalTrack>> Function(
  MvScreenShareCaptureOptions options,
);

/// 画面共有のキャプチャ元（モニター・ウィンドウ）一覧の取得関数（テスト差し替え用）。
typedef DesktopSourcesFetcher = Future<List<VoiceScreenShareSource>> Function();

/// OS のネイティブポータル（Wayland）で事前に取得し、まだ LiveKit へ publish していない
/// 画面共有トラックの束。
///
/// ダイアログ上でプレビュー確認・ビットレート調整をしたあと
/// `VoiceController.startPreparedScreenShare` で公開する。キャンセル時は
/// `VoiceController.discardPreparedScreenShare` で確実に解放する。
class PreparedScreenShare {
  PreparedScreenShare({required this.videoTrack, this.audioTrack});

  final lk.LocalVideoTrack videoTrack;
  final lk.LocalAudioTrack? audioTrack;
}

/// WHIP（OBS 入力）で共有するソース。テストでは偽物に差し替える。
///
/// セッションそのものは渡さず、共有に必要な値（リレーのソース ID、
/// ネゴシエートされた映像コーデック、音声のリレーの有無）だけを公開する。
abstract interface class WhipScreenShareSource {
  /// エンコード済みリレーのソース ID（`whip-relay:<id>`）。
  String get sourceId;

  /// OBS とネゴシエートした映像コーデック。
  WhipVideoCodec get codec;

  /// 音声のリレーが動いているか。false なら映像だけで共有する。
  bool get hasAudio;

  /// リレーの現在統計を取得する（取得できない場合は null）。
  Future<WhipRelayStats?> stats();
}

/// WHIP パススルー配信の、配信側 (LiveKit への送信) で実際に起きていること。
///
/// 配信コーデックとエンコーダー実装はサーバーが書き換えた結果を、
/// フレーム数はパススルーが実際に流せているかを表す。
@immutable
class WhipSendStats {
  const WhipSendStats({
    required this.codecMime,
    required this.encoderImplementation,
    required this.framesSent,
    required this.framesPerSecond,
    required this.pliCount,
    required this.firCount,
    required this.nackCount,
    required this.retransmittedPacketsSent,
    required this.hugeFramesSent,
    required this.packetsSent,
    required this.bytesSent,
    this.ssrc,
    this.active,
    this.targetBitrate,
  });

  /// outbound-rtp が参照する codec-stats の mimeType（例 `video/AV1`）。
  final String? codecMime;

  /// libwebrtc が報告するエンコーダー実装（フォークは `PassthroughH264` /
  /// `PassthroughAV1` を報告する）。
  final String? encoderImplementation;

  /// 配信側に送信済みの映像フレーム数。
  final int framesSent;

  /// 直近の送信フレームレート。
  final double framesPerSecond;

  /// 配信側が視聴側 (SFU 経由) から受けた PLI 数。パススルーでは
  /// `VideoStreamEncoder` の破棄が m150 の outbound 統計に出ないため、
  /// 損失起因の PLI カスケードを測る唯一の間接的な手がかりになる。
  final int pliCount;

  /// 配信側が視聴側 (SFU 経由) から受けた FIR 数。
  final int firCount;

  /// 配信側が受信した NACK 数。outbound-rtp の `nackCount` は
  /// リモートから受信した NACK を数える (m150 `rtc_stats_collector.cc`)。
  final int nackCount;

  /// RTX で再送したパケット数。
  final int retransmittedPacketsSent;

  /// トランスポートへ渡した RTP パケットの累計。フレームが凍ったまま
  /// パケットが動き続けるなら破棄はペーサより上流、両方凍るなら
  /// 送信ストリーム自体が停止中。
  final int packetsSent;

  /// トランスポートへ渡したペイロードバイトの累計。
  final int bytesSent;

  /// 統計が報告する送信ストリームの SSRC。LiveKit が再接続・再ネゴシエート
  /// すると新しい SSRC へ切り替わる (ログで判別する)。
  final String? ssrc;

  /// 送信ストリームが生きているか。LiveKit 側がトラックを mute / disable
  /// すると false になり、全フレームが黙って止まる。未報告なら null。
  final bool? active;

  /// 単一フレームとして異常に大きく送信されたフレーム数。AV1 の
  /// キーフレームバースト (輻輳ウィンドウ圧力) の指標になる。
  final int hugeFramesSent;

  /// 配信側のエンコーダーへ提示されている目標ビットレート (bps)。
  /// 報告されるまで null。輻輳プッシュバックで割り当てが Collapse して
  /// `DropDueToSize` が発火していないかを見る。
  final int? targetBitrate;

  /// codec-stats の mimeType から短いコーデック名（小文字）を求める。
  String? get codecName {
    final mime = codecMime;
    if (mime == null || mime.isEmpty) return null;
    return mime.split('/').last.toLowerCase();
  }
}

/// WHIP デバッグ統計ログの定期ポーリング間隔。
const Duration kWhipDebugStatsInterval = Duration(seconds: 2);

String _formatWhipTargetMbps(int? targetBitrate) =>
    targetBitrate == null ? '-' : (targetBitrate / 1000000).toStringAsFixed(1);

/// WHIP 配信統計の初回スナップショット行を整形する。
String formatWhipStatsLog({
  WhipRelayStats? relay,
  required WhipSendStats send,
}) {
  final targetMbps = _formatWhipTargetMbps(send.targetBitrate);
  final relayPart = relay == null
      ? ''
      : 'relay(frames=${relay.frames}, key=${relay.keyFrames}, '
            'dropped=${relay.dropped}) ';
  final gapPart = relay == null
      ? ''
      : ', gap=${relay.frames - send.framesSent}';
  return 'WHIP stats: $relayPart'
      'send(codec=${send.codecName ?? '-'}, '
      'encoder=${send.encoderImplementation ?? '-'}, '
      'ssrc=${send.ssrc}, active=${send.active}, '
      'framesSent=${send.framesSent}, '
      'fps=${send.framesPerSecond.toStringAsFixed(1)}, '
      'packetsSent=${send.packetsSent}, bytesSent=${send.bytesSent}, '
      'pli=${send.pliCount}, fir=${send.firCount}, '
      'nack=${send.nackCount}, retx=${send.retransmittedPacketsSent}, '
      'huge=${send.hugeFramesSent}, targetMbps=$targetMbps$gapPart)';
}

/// WHIP 配信統計の 2 秒ごとの差分ログ行を整形する。
String formatWhipStatsDeltaLog({
  WhipRelayStats? prevRelay,
  WhipRelayStats? relay,
  required WhipSendStats prevSend,
  required WhipSendStats send,
}) {
  final targetMbps = _formatWhipTargetMbps(send.targetBitrate);
  final relayPart = prevRelay != null && relay != null
      ? 'relay(+${relay.frames - prevRelay.frames}, '
            'key+${relay.keyFrames - prevRelay.keyFrames}, '
            'dropped+${relay.dropped - prevRelay.dropped}) '
      : '';
  final gapPart = relay == null
      ? ''
      : ', gap=${relay.frames - send.framesSent}';
  return 'WHIP stats delta: $relayPart'
      'send(+${send.framesSent - prevSend.framesSent}, '
      'codec=${send.codecName ?? '-'}, '
      'encoder=${send.encoderImplementation ?? '-'}, '
      'ssrc=${send.ssrc}, '
      'fps=${send.framesPerSecond.toStringAsFixed(1)}, '
      'packets+${send.packetsSent - prevSend.packetsSent}, '
      'bytes+${send.bytesSent - prevSend.bytesSent}, '
      'pli+${send.pliCount - prevSend.pliCount}, '
      'fir+${send.firCount - prevSend.firCount}, '
      'nack+${send.nackCount - prevSend.nackCount}, '
      'retx+${send.retransmittedPacketsSent - prevSend.retransmittedPacketsSent}, '
      'huge+${send.hugeFramesSent - prevSend.hugeFramesSent}, '
      'targetMbps=$targetMbps, '
      'active=${send.active}$gapPart)';
}

/// WHIP 統計の前回スナップショットを保持し、初回・差分・SSRC 変化をログへ出す。
class WhipStatsLogTracker {
  WhipRelayStats? _lastRelay;
  WhipSendStats? _lastSend;

  /// 保持している前回スナップショットを破棄する。
  void reset() {
    _lastRelay = null;
    _lastSend = null;
  }

  /// 統計スナップショットを `log('voice').info` へ出力する。
  ///
  /// [send] が null のときは何も出力しない。[relay] は取得できたときだけ載せる。
  void record({WhipRelayStats? relay, WhipSendStats? send}) {
    if (send == null) return;
    final prevRelay = _lastRelay;
    final prevSend = _lastSend;
    _lastRelay = relay;
    _lastSend = send;
    if (prevSend?.ssrc != null &&
        send.ssrc != null &&
        prevSend!.ssrc != send.ssrc) {
      log('voice')
          .info('WHIP send SSRC changed: ${prevSend.ssrc} -> ${send.ssrc}');
    }
    if (prevSend == null) {
      log('voice').info(formatWhipStatsLog(relay: relay, send: send));
      return;
    }
    log('voice').info(
      formatWhipStatsDeltaLog(
        prevRelay: prevRelay,
        relay: relay,
        prevSend: prevSend,
        send: send,
      ),
    );
  }
}

/// 配信側ピア接続の統計から映像 outbound-rtp（送信側）を抜き出す。
///
/// flutter_webrtc の `RTCRtpSender.parameters` は addTransceiver 時点の
/// スナップショットでコーデック一覧が空のまま更新されないため、実際に
/// ネゴシエートされたコーデックは配信側の統計から読むしかない。
/// 映像の outbound-rtp が見つからなければ null。
@visibleForTesting
WhipSendStats? parseWhipSendStats(List<rtc.StatsReport> reports) {
  final mimeByCodecId = <String, String>{
    for (final r in reports)
      if (r.type == 'codec') r.id: (r.values['mimeType'] as String? ?? ''),
  };
  for (final r in reports) {
    if (r.type != 'outbound-rtp') continue;
    final v = r.values;
    if (v['kind'] != 'video' && v['mediaType'] != 'video') continue;
    final codecId = v['codecId'];
    return WhipSendStats(
      codecMime: codecId == null ? null : mimeByCodecId[codecId],
      encoderImplementation: v['encoderImplementation'] as String?,
      framesSent: (v['framesSent'] as num?)?.toInt() ?? 0,
      framesPerSecond: (v['framesPerSecond'] as num?)?.toDouble() ?? 0,
      pliCount: (v['pliCount'] as num?)?.toInt() ?? 0,
      firCount: (v['firCount'] as num?)?.toInt() ?? 0,
      nackCount: (v['nackCount'] as num?)?.toInt() ?? 0,
      retransmittedPacketsSent:
          (v['retransmittedPacketsSent'] as num?)?.toInt() ?? 0,
      hugeFramesSent: (v['hugeFramesSent'] as num?)?.toInt() ?? 0,
      packetsSent: (v['packetsSent'] as num?)?.toInt() ?? 0,
      bytesSent: (v['bytesSent'] as num?)?.toInt() ?? 0,
      // フォークの statsToMap は ssrc を kUint32 (= Dart の int) で渡す。
      // 文字列で持つ実装があっても読めるよう toString で吸収する。
      ssrc: v['ssrc']?.toString(),
      active: v['active'] as bool?,
      targetBitrate: (v['targetBitrate'] as num?)?.toInt(),
    );
  }
  return null;
}

/// WHIP で要求したコーデックと、配信側で実際に使われているコーデックを比べる。
///
/// 実際にネゴシエートされたコーデックは配信側ピア接続の統計 (outbound-rtp が
/// 参照する codec-stats の mimeType) を優先する。publication の codec は
/// livekit_client が要求した値をそのまま持つだけで、サーバーが別コーデックを
/// 選んだ場合にも更新されないため、統計が読めるときだけは使わない。
/// どちらも読めない場合は null（検証しない）。一致時も null、書き換えられて
/// いれば実際の値を返す。
@visibleForTesting
String? whipCodecMismatch({
  required String? trackCodec,
  required String? statsCodecName,
  required WhipVideoCodec requested,
}) {
  final stats = statsCodecName?.toLowerCase();
  final track = trackCodec?.toLowerCase();
  final actual = stats != null && stats.isNotEmpty
      ? stats
      : (track != null && track.isNotEmpty ? track : null);
  if (actual == null) return null;
  return actual == requested.name ? null : actual;
}

/// SDP の映像メディア行から、提示されている順に映像コーデック名（小文字）を返す。
///
/// RTX / RED / FEC は実際の映像コーデックではないので除く。オファーと
/// アンサーの両方に使う。映像の m= 行が無ければ空リスト。
@visibleForTesting
List<String> videoCodecsInSdp(String? sdp) {
  if (sdp == null || sdp.isEmpty) return const [];
  final rtpmap = <String, String>{};
  var inVideo = false;
  var payloadTypes = const <String>[];
  for (final rawLine in sdp.split('\n')) {
    final line = rawLine.trim();
    if (line.startsWith('m=')) {
      if (inVideo) break;
      if (line.startsWith('m=video')) {
        inVideo = true;
        final parts = line.split(' ');
        payloadTypes = parts.length > 3 ? parts.sublist(3) : const [];
      }
      continue;
    }
    if (!inVideo || !line.startsWith('a=rtpmap:')) continue;
    final rest = line.substring('a=rtpmap:'.length);
    final space = rest.indexOf(' ');
    if (space <= 0) continue;
    final codec = rest.substring(space + 1).split('/').first.toLowerCase();
    rtpmap[rest.substring(0, space)] = codec;
  }
  final result = <String>[];
  for (final pt in payloadTypes) {
    final codec = rtpmap[pt];
    if (codec == null ||
        codec == 'rtx' ||
        codec == 'red' ||
        codec == 'ulpfec' ||
        codec.startsWith('flexfec')) {
      continue;
    }
    if (!result.contains(codec)) result.add(codec);
  }
  return result;
}

/// 既定の画面共有トラック生成。
///
/// `createScreenShareTracksWithAudio` は内部で `captureScreenAudio: true` を強制する
/// （`LocalTrack.createStream` にそのまま渡る）ため、システム音声を共有しないときは
/// 映像だけを生成する。
Future<List<lk.LocalTrack>> _defaultScreenShareTracksFactory(
  MvScreenShareCaptureOptions options,
) async {
  if (options.captureScreenAudio == true) {
    return lk.LocalVideoTrack.createScreenShareTracksWithAudio(options);
  }
  return [await lk.LocalVideoTrack.createScreenShareTrack(options)];
}

/// Linux の Wayland セッション上か（`libwebrtc` の `IsRunningUnderWayland()` と同条件）。
///
/// 同梱の `libwebrtc` は `RTCDesktopMediaListImpl` で `kScreen` のみ `allow_pipewire` を
/// 有効にしており、Wayland 上で `SourceType.Window` を要求すると `CreateWindowCapturer`
/// が null を返した直後に NULL デリファレンスで SIGSEGV する。
bool isLinuxWaylandSession({bool? isLinux, Map<String, String>? environment}) {
  if (!(isLinux ?? (!kIsWeb && Platform.isLinux))) return false;
  final env = environment ?? Platform.environment;
  final sessionType = env['XDG_SESSION_TYPE'];
  final waylandDisplay = env['WAYLAND_DISPLAY'];
  return sessionType != null &&
      sessionType.startsWith('wayland') &&
      waylandDisplay != null &&
      waylandDisplay.isNotEmpty;
}

/// `desktopCapturer.getSources` に渡すソース種別一覧。
///
/// Linux Wayland では `SourceType.Window` を渡すと `libwebrtc` 内で SIGSEGV するため、
/// `SourceType.Screen` のみを要求する（Wayland では画面・ウィンドウの選択は OS の
/// ポータル側で行われる）。
@visibleForTesting
List<rtc.SourceType> desktopCaptureSourceTypes({
  bool? isLinux,
  Map<String, String>? environment,
}) => isLinuxWaylandSession(isLinux: isLinux, environment: environment)
    ? const [rtc.SourceType.Screen]
    : const [rtc.SourceType.Screen, rtc.SourceType.Window];

/// 既定の画面共有キャプチャ元の列挙。
///
/// 画面共有はデスクトップ（Linux / Windows）専用なので、それ以外では空を返す。
/// X11 等での同時サムネイル取得による競合・負荷を避けるためサムネイルは 1 件ずつ
/// 順次要求し、失敗したソースは thumbnail を null にして一覧から落とさない
/// （一部のウィンドウだけ取得できない環境がある）。
Future<List<VoiceScreenShareSource>> _defaultDesktopSourcesFetcher() async {
  if (kIsWeb || !(Platform.isLinux || Platform.isWindows)) return const [];
  final sources = await rtc.desktopCapturer.getSources(
    types: desktopCaptureSourceTypes(),
  );
  final results = <VoiceScreenShareSource>[];
  for (final source in sources) {
    Uint8List? thumbnail;
    try {
      thumbnail = await rtc.desktopCapturer.getThumbnail(source);
    } on Object catch (e) {
      log('voice').fine('画面共有ソースのサムネイル取得に失敗しました: ${source.id}', e);
    }
    results.add(
      VoiceScreenShareSource(
        id: source.id,
        name: source.name,
        isWindow: source.type == rtc.SourceType.Window,
        thumbnail: thumbnail,
      ),
    );
  }
  return results;
}

/// 画面共有操作中の状態変化を通知するコールバック。
///
/// [enabled] が null のときは現在値を維持する（`VoiceCallState.copyWith` と
/// 同じ扱い）。[sourceName] が null かつ [clearSourceName] が false のときも
/// 現在値を維持する。
typedef ScreenShareStateChangedCallback = void Function({
  required bool busy,
  bool? enabled,
  String? sourceName,
  required bool clearSourceName,
});

/// ローカル画面共有配信の開始・停止・事前取得・キャプチャ元列挙を直列に処理する。
///
/// `VoiceController` の状態・設定・接続はコールバック経由で毎回参照し、
/// キャッシュしない（テストで LiveKit ルームや接続状態を差し替えるため）。
/// 状態の反映は `onStateChanged` と `onRebuildParticipants` に委ねる。
class VoiceScreenShareController {
  VoiceScreenShareController({
    ScreenShareTracksFactory? tracksFactory,
    DesktopSourcesFetcher? desktopSourcesFetcher,
    bool Function()? whipDebugLoggingEnabled,
    Duration whipDebugStatsInterval = kWhipDebugStatsInterval,
    @visibleForTesting Future<WhipSendStats?> Function()? whipSendStatsFetcher,
    required lk.Room? Function() room,
    required bool Function() isConnected,
    required int Function() generation,
    required BroadcastSettings Function() broadcastSettings,
    required bool Function() isE2ee,
    required String? Function() localStreamId,
    required Future<void> Function() applyOwnKeyIndex,
    required ScreenShareStateChangedCallback onStateChanged,
    required void Function(String streamId) onLocalStreamStarted,
    required void Function(String streamId) onLocalStreamStopped,
    required void Function() onRebuildParticipants,
  }) : _tracksFactory = tracksFactory ?? _defaultScreenShareTracksFactory,
       _desktopSourcesFetcher =
           desktopSourcesFetcher ?? _defaultDesktopSourcesFetcher,
       _whipDebugLoggingEnabled =
           whipDebugLoggingEnabled ?? isWhipDiagnosticLoggingEnabled,
       _whipDebugStatsInterval = whipDebugStatsInterval,
       _whipSendStatsFetcher = whipSendStatsFetcher,
       _room = room,
       _isConnected = isConnected,
       _generation = generation,
       _broadcastSettings = broadcastSettings,
       _isE2ee = isE2ee,
       _localStreamId = localStreamId,
       _applyOwnKeyIndex = applyOwnKeyIndex,
       _onStateChanged = onStateChanged,
       _onLocalStreamStarted = onLocalStreamStarted,
       _onLocalStreamStopped = onLocalStreamStopped,
       _onRebuildParticipants = onRebuildParticipants;

  final ScreenShareTracksFactory _tracksFactory;
  final DesktopSourcesFetcher _desktopSourcesFetcher;
  final bool Function() _whipDebugLoggingEnabled;
  final Duration _whipDebugStatsInterval;
  final Future<WhipSendStats?> Function()? _whipSendStatsFetcher;
  final lk.Room? Function() _room;
  final bool Function() _isConnected;
  final int Function() _generation;
  final BroadcastSettings Function() _broadcastSettings;
  final bool Function() _isE2ee;
  final String? Function() _localStreamId;
  final Future<void> Function() _applyOwnKeyIndex;
  final ScreenShareStateChangedCallback _onStateChanged;
  final void Function(String streamId) _onLocalStreamStarted;
  final void Function(String streamId) _onLocalStreamStopped;
  final void Function() _onRebuildParticipants;

  lk.LocalVideoTrack? _track;
  lk.LocalTrackPublication<lk.LocalVideoTrack>? _publication;
  lk.LocalAudioTrack? _audioTrack;
  lk.LocalTrackPublication<lk.LocalAudioTrack>? _audioPublication;

  /// 共有中の WHIP パススルーの映像コーデック（通常の共有・未共有なら null）。
  WhipVideoCodec? _whipCodec;

  /// 共有中の WHIP ソース（通常の共有・未共有なら null）。
  WhipScreenShareSource? _whipSource;

  /// 画面共有の開始・停止を直列化するための実行中 Future。
  Future<void>? _op;
  bool _busy = false;

  /// 生成待ちのトラックを破棄すべきか（停止要求・退出）。
  bool _stopRequested = false;

  /// 共有中のキャプチャ元の表示名（共有していないときは null）。
  String? _sourceName;

  /// ローカル画面共有を配信しているか。
  bool get isSharing => _track != null;

  /// 画面共有操作の処理中か。
  bool get busy => _busy;

  /// 共有中のキャプチャ元の表示名（共有していないときは null）。
  String? get sourceName => _sourceName;

  /// 配信中のローカル画面共有トラック。
  lk.LocalVideoTrack? get track => _track;

  /// [track] に対応する現在のローカル publication の sid を返す。
  String? publicationSidFor(lk.LocalVideoTrack track) =>
      _resolveScreenSharePublication(track)?.sid;

  /// 画面共有のキャプチャ元（モニター・ウィンドウ）を列挙する。
  ///
  /// 非対応プラットフォームでは空リストが返る。列挙に失敗した場合は
  /// [VoiceScreenShareException]（unavailable）を投げ、通話は継続する。
  Future<List<VoiceScreenShareSource>> listSources() async {
    try {
      return await _desktopSourcesFetcher();
    } on Object catch (e) {
      log('voice').warning('画面共有のキャプチャ元の取得に失敗しました', e);
      throw VoiceScreenShareException(VoiceScreenShareErrorCode.unavailable, e);
    }
  }

  /// OS のネイティブポータル（Wayland）で画面共有トラックを事前取得する。
  ///
  /// まだ LiveKit へ publish せず、呼び出し側（ダイアログ）がプレビュー確認や
  /// ビットレート調整を終えてから [startPrepared] で公開する。
  /// キャンセル時は必ず [discardPrepared] を呼ぶこと。
  Future<PreparedScreenShare> prepare({String sourceId = '0'}) async {
    final options = buildScreenShareCaptureOptions(
      _broadcastSettings(),
      sourceId: sourceId,
    );
    List<lk.LocalTrack> tracks;
    try {
      tracks = await _tracksFactory(options);
    } on Object catch (e) {
      throw VoiceScreenShareException(classifyScreenShareCaptureError(e), e);
    }
    final extracted = await _extractScreenShareTracks(tracks);
    final video = extracted.video;
    if (video == null) {
      await disposeLocalTrack(extracted.audio);
      throw const VoiceScreenShareException(
        VoiceScreenShareErrorCode.unavailable,
      );
    }
    return PreparedScreenShare(videoTrack: video, audioTrack: extracted.audio);
  }

  /// [prepare] で取得した未公開の画面共有トラックを破棄する。
  Future<void> discardPrepared(PreparedScreenShare prepared) async {
    await disposeLocalTrack(prepared.videoTrack);
    await disposeLocalTrack(prepared.audioTrack);
  }

  /// [prepare] で取得済みの画面共有を公開する。
  ///
  /// 未接続・再接続中・共有中・処理中などで公開できない場合は、[prepared] の
  /// トラックをここで解放してリークを防ぐ。
  Future<void> startPrepared(
    PreparedScreenShare prepared, {
    String? sourceName,
  }) async {
    if (_room() == null || !_isConnected() || _track != null || _busy) {
      await discardPrepared(prepared);
      return;
    }
    _stopRequested = false;
    _busy = true;
    _onStateChanged(busy: true, clearSourceName: false);
    await _runScreenShareOp(
      () => _publishPreparedScreenShare(prepared, sourceName: sourceName),
    );
  }

  /// 画面共有トラック一覧から先頭の映像・音声を取り出し、余りトラックを止める。
  Future<({lk.LocalVideoTrack? video, lk.LocalAudioTrack? audio})>
  _extractScreenShareTracks(List<lk.LocalTrack> tracks) async {
    lk.LocalVideoTrack? videoTrack;
    lk.LocalAudioTrack? audioTrack;
    final extras = <lk.LocalTrack>[];
    for (final track in tracks) {
      if (track is lk.LocalVideoTrack && videoTrack == null) {
        videoTrack = track;
      } else if (track is lk.LocalAudioTrack && audioTrack == null) {
        audioTrack = track;
      } else {
        extras.add(track);
      }
    }
    for (final extra in extras) {
      if (videoTrack != null) {
        await stopTrackKeepingSharedStream(extra, keepVideo: videoTrack);
      } else {
        await disposeLocalTrack(extra);
      }
    }
    return (video: videoTrack, audio: audioTrack);
  }

  /// 画面共有を開始する。
  ///
  /// 開始は接続済みのときだけ行い、未接続・再接続中なら何もしない（例外にしない）。
  /// 既に共有中・開始処理中でも何もしない。開始に失敗しても通話は切断せず、
  /// [VoiceScreenShareException] を投げて呼び出し側が通知できるようにする。
  Future<void> start({required String sourceId, String? sourceName}) async {
    if (_room() == null || !_isConnected()) {
      return;
    }
    // 共有中・開始処理中は連打とみなして無視する（停止は stop）。
    if (_track != null || _busy) return;
    _stopRequested = false;
    _busy = true;
    _onStateChanged(busy: true, clearSourceName: false);
    await _runScreenShareOp(
      () => _startScreenShare(sourceId: sourceId, sourceName: sourceName),
    );
  }

  /// WHIP（OBS 入力）で画面共有を開始する。
  ///
  /// 映像と音声（`screenShareAudio`）はエンコード済みリレー由来のトラックを
  /// そのままパススルー配信する。開始条件（接続済み・未共有・非処理中）は
  /// [start] と同じ。配信コーデックがサーバー側で書き換えられていた場合は、
  /// 開始後の配信側検査で検知して共有を停止する。
  Future<void> startWhip({
    required WhipScreenShareSource source,
    String? sourceName,
  }) async {
    if (_room() == null || !_isConnected()) {
      return;
    }
    if (_track != null || _busy) return;
    _stopRequested = false;
    _busy = true;
    _onStateChanged(busy: true, clearSourceName: false);
    await _runScreenShareOp(
      () => _startWhipScreenShare(source: source, sourceName: sourceName),
    );
  }

  /// 画面共有を停止する。
  ///
  /// 共有中でも開始処理中でもないときは何もしない。停止は再接続中でも実行し、
  /// キャプチャを確実に解放する。
  Future<void> stop() async {
    if (_track == null && !_busy) return;
    _stopRequested = true;
    _busy = true;
    _onStateChanged(busy: true, clearSourceName: false);
    await _runScreenShareOp(_stopScreenShare);
  }

  /// 画面共有の操作を前回の完了後に直列で実行し、終了時に busy を下ろす。
  ///
  /// 前回の失敗は握りつぶして後続を止めない。呼び出し元には今回の例外を返す。
  Future<void> _runScreenShareOp(Future<void> Function() action) async {
    final run = (_op ?? Future<void>.value())
        .catchError((Object _) {})
        .then((_) => action());
    _op = run;
    try {
      await run;
    } finally {
      if (identical(_op, run)) {
        _op = null;
        _busy = false;
        final sourceName = _sourceName;
        _onStateChanged(
          busy: false,
          enabled: _track != null,
          sourceName: sourceName,
          clearSourceName: sourceName == null,
        );
        _onRebuildParticipants();
      }
    }
  }

  /// テスト用: 進行中・予約済みの画面共有操作が終わるまで待つ。
  Future<void> waitForOperations() async {
    while (_op != null) {
      await _op;
    }
  }

  Future<void> _startWhipScreenShare({
    required WhipScreenShareSource source,
    String? sourceName,
  }) async {
    await _startScreenShare(
      sourceId: source.sourceId,
      sourceName: sourceName,
      whipSource: source,
      whipCodec: source.codec,
      whipAudio: source.hasAudio,
    );
  }

  Future<void> _startScreenShare({
    required String sourceId,
    String? sourceName,
    WhipScreenShareSource? whipSource,
    WhipVideoCodec? whipCodec,
    bool whipAudio = false,
  }) async {
    if (_track != null) return;
    final room = _room();
    if (room == null || !_isConnected()) {
      return;
    }
    final gen = _generation();
    // 開始直後に停止された場合は、ポータルのプロンプトやキャプチャ自体を起動しない。
    if (_stopRequested) return;

    // 生成待ちの間に停止要求・退出があったら公開せず破棄する。
    bool shouldAbort() => gen != _generation() || _stopRequested;

    final options = buildScreenShareCaptureOptions(
      _broadcastSettings(),
      sourceId: sourceId,
      whipAudio: whipAudio,
    );
    List<lk.LocalTrack> tracks;
    try {
      tracks = await _tracksFactory(options);
    } on Object catch (e) {
      // 停止要求・退出による中断なら、ユーザー操作直後にエラーを出さず黙って終わる。
      if (shouldAbort()) return;
      throw VoiceScreenShareException(classifyScreenShareCaptureError(e), e);
    }
    // 映像と（システム音声を共有していれば）音声を取り出す。余ったトラックは破棄する。
    final extracted = await _extractScreenShareTracks(tracks);
    final video = extracted.video;
    final audioTrack = extracted.audio;
    if (video == null) {
      await disposeLocalTrack(audioTrack);
      if (shouldAbort()) return;
      throw const VoiceScreenShareException(
        VoiceScreenShareErrorCode.unavailable,
      );
    }
    await _publishScreenShareTracks(
      video: video,
      audioTrack: audioTrack,
      gen: gen,
      sourceName: sourceName,
      whipSource: whipSource,
      whipCodec: whipCodec,
    );
  }

  Future<void> _publishPreparedScreenShare(
    PreparedScreenShare prepared, {
    String? sourceName,
  }) async {
    if (_track != null ||
        _room() == null ||
        !_isConnected() ||
        _stopRequested) {
      await discardPrepared(prepared);
      return;
    }
    var audioTrack = prepared.audioTrack;
    // 事前取得のあとに設定でシステム音声が OFF にされた場合は、共有 MediaStream を
    // 壊さずに音声トラックだけを止めて映像のみで配信する。
    if (audioTrack != null && !_broadcastSettings().screenShareAudioEnabled) {
      await stopTrackKeepingSharedStream(
        audioTrack,
        keepVideo: prepared.videoTrack,
      );
      audioTrack = null;
    }
    await _publishScreenShareTracks(
      video: prepared.videoTrack,
      audioTrack: audioTrack,
      gen: _generation(),
      sourceName: sourceName,
    );
  }

  Future<void> _publishScreenShareTracks({
    required lk.LocalVideoTrack video,
    required lk.LocalAudioTrack? audioTrack,
    required int gen,
    String? sourceName,
    WhipScreenShareSource? whipSource,
    WhipVideoCodec? whipCodec,
  }) async {
    var activeAudioTrack = audioTrack;
    // publish 前に OS 側でキャプチャが終了したか。
    var videoEnded = false;
    // publish 待ちの間に停止要求・退出・OS 側終了があったら公開せず破棄する。
    bool shouldAbort() => gen != _generation() || _stopRequested || videoEnded;

    Future<void> discardTracks() async {
      await disposeLocalTrack(video);
      await disposeLocalTrack(activeAudioTrack);
    }

    final room = _room();
    // OS 側の終了を publish 前から拾えるように、トラック生成直後にハンドラを設定する。
    // publish 前は `_track` がまだ null なので、自動停止ではなくこの開始処理の
    // 中断（videoEnded）として扱う。
    _installScreenShareEndedHandler(
      video,
      gen,
      onEndedWhileStarting: () => videoEnded = true,
    );
    if (room == null || shouldAbort()) {
      await discardTracks();
      return;
    }
    final local = room.localParticipant;
    if (local == null) {
      await discardTracks();
      if (shouldAbort()) return;
      throw const VoiceScreenShareException(
        VoiceScreenShareErrorCode.unavailable,
      );
    }
    lk.LocalTrackPublication<lk.LocalVideoTrack> publication;
    try {
      publication = await local.publishVideoTrack(
        video,
        publishOptions: buildScreenSharePublishOptions(
          _broadcastSettings(),
          codec: whipCodec,
        ),
      );
    } on Object catch (e) {
      await discardTracks();
      // 停止要求・退出・OS 側終了による中断ならエラー通知しない。
      if (shouldAbort()) return;
      throw VoiceScreenShareException(
        VoiceScreenShareErrorCode.publishFailed,
        e,
      );
    }
    // publish 待ちの間にも停止要求・退出・OS 側終了が来る可能性がある。
    if (shouldAbort()) {
      try {
        await local.removePublishedTrack(publication.sid);
      } on Object {
        // 既に外れている。
      }
      await discardTracks();
      return;
    }
    // 映像が公開できたときだけシステム音声を続けて公開する。音声だけ失敗しても
    // 映像の共有は続け、共有 MediaStream を壊さないよう音声トラック本体だけを止める。
    //
    // `publishAudioTrack` は `track.isActive == false` のまま失敗すると内部で
    // `track.stop()`（= `mediaStream.dispose()`）を呼んで映像のストリームまで壊すため、
    // 先に `audio.start()` でアクティブ化してから publish する。
    lk.LocalTrackPublication<lk.LocalAudioTrack>? audioPublication;
    final audio = activeAudioTrack;
    if (audio != null) {
      try {
        await audio.start();
        audioPublication = await local.publishAudioTrack(
          audio,
          publishOptions: const lk.AudioPublishOptions(red: false),
        );
      } on Object catch (e) {
        log('voice').warning('画面共有の音声トラックの publish に失敗しました', e);
        await stopTrackKeepingSharedStream(audio, keepVideo: video);
        activeAudioTrack = null;
      }
    }
    if (shouldAbort()) {
      try {
        await local.removePublishedTrack(publication.sid);
      } on Object {
        // 既に外れている。
      }
      if (audioPublication != null) {
        try {
          await local.removePublishedTrack(audioPublication.sid);
        } on Object {
          // 既に外れている。
        }
      }
      await discardTracks();
      return;
    }
    // publish 待ちに OS 側で終了した場合（videoEnded）や停止要求・退出があった場合は、
    // 直前の shouldAbort() で unpublish・破棄してここへ到達しない。ここから先は
    // 共有状態を確定させるだけでよい。
    //
    // WHIP パススルー: サーバーが配信コーデックを書き換えると (livekit_client の
    // `enabledPublishCodecs` フォールバック) パススルーは黙って 0 フレームになる。
    // 実際に使われたコーデックは publish 完了後も確定待ちなので、少し遅れて
    // 配信側の統計と publication を検査する。
    _track = video;
    _publication = publication;
    _audioTrack = activeAudioTrack;
    _audioPublication = audioPublication;
    _sourceName = sourceName;
    _whipCodec = whipCodec;
    _whipSource = whipSource;
    final localId = _localStreamId();
    if (localId != null) _onLocalStreamStarted(localId);
    // E2EE ルームでは自分の鍵インデックスを画面共有の送信側にも適用する。
    if (_isE2ee()) await _applyOwnKeyIndex();
    _onRebuildParticipants();
    if (whipCodec != null) {
      _scheduleWhipPublishCheck(gen);
      _startWhipDebugStatsTimer(gen);
    }
  }

  // ---------------------------------------------------------------- WHIP 配信側検査

  /// 配信側検査を走らせる間隔（共有開始からの経過時間）。
  static const List<Duration> _whipCheckDelays = [
    Duration(seconds: 2),
    Duration(seconds: 6),
  ];

  Timer? _whipCheckTimer;
  Timer? _whipDebugStatsTimer;
  bool _whipDebugStatsBusy = false;
  final WhipStatsLogTracker _whipStatsLogTracker = WhipStatsLogTracker();

  /// 進行済みの検査回数。
  int _whipCheckRound = 0;

  /// 直近の配信側統計（WHIP 共有中・未取得なら null）。
  WhipSendStats? _whipSendStats;

  /// 配信側統計が読めない理由の直近メモ。同じ理由のログ重複を防ぐ。
  String? _lastSendStatsNote;

  /// 共有中の WHIP 配信の、配信側統計の最新スナップショット。
  WhipSendStats? get whipSendStats =>
      _whipCodec == null ? null : _whipSendStats;

  /// バックグラウンドの WHIP デバッグ統計ログタイマーが稼働中か。
  bool get isWhipDebugStatsLoggingActive => _whipDebugStatsTimer != null;

  /// 共有中の WHIP 配信の統計を現在値へ更新する。
  ///
  /// 設定画面の統計カードが定期的に呼ぶ。統計が取れないときは直近の
  /// スナップショットを返して、共有の制御やログには影響させない。
  Future<WhipSendStats?> refreshSendStats() async {
    if (_whipCodec == null || _track == null) return null;
    if (_whipSendStatsFetcher != null) {
      final stats = await _whipSendStatsFetcher();
      if (stats != null) {
        _whipSendStats = stats;
        _lastSendStatsNote = null;
      }
      return _whipSendStats;
    }
    String note;
    try {
      // `engine` / `publisher` は LiveKit が internal 指定しているが、配信側の
      // 統計はここ以外に読めないため意図的に参照する (読み取り専用)。
      // ignore: invalid_use_of_internal_member
      final pc = _room()?.engine.publisher?.pc;
      if (pc == null) {
        note = 'publisher PC が見つからない (ルーム再接続中?)';
      } else {
        final reports = await pc.getStats();
        final stats = parseWhipSendStats(reports);
        if (stats == null) {
          note =
              '統計に映像 outbound-rtp が無い (types='
              '${reports.map((r) => r.type).toSet().join(',')})';
        } else {
          _whipSendStats = stats;
          _lastSendStatsNote = null;
          return _whipSendStats;
        }
      }
    } on Object catch (e) {
      note = '例外: $e';
    }
    // 統計取れない状態が続くので、理由が変わったときだけログへ出す。
    if (note != _lastSendStatsNote) {
      _lastSendStatsNote = note;
      log('voice').info('WHIP 配信側統計: $note');
    }
    return _whipSendStats;
  }

  void _cancelWhipPublishCheck() {
    _whipCheckTimer?.cancel();
    _whipCheckTimer = null;
    _whipCheckRound = 0;
    _whipSendStats = null;
  }

  /// WHIP デバッグ統計の定期ログ出力を開始する（デバッグ有効時のみ）。
  void _startWhipDebugStatsTimer(int gen) {
    _stopWhipDebugStatsTimer();
    if (!_whipDebugLoggingEnabled()) return;
    late final Timer timer;
    timer = Timer.periodic(_whipDebugStatsInterval, (_) {
      unawaited(_pollWhipDebugStats(gen, timer));
    });
    _whipDebugStatsTimer = timer;
  }

  void _stopWhipDebugStatsTimer() {
    _whipDebugStatsTimer?.cancel();
    _whipDebugStatsTimer = null;
    _whipDebugStatsBusy = false;
    _whipStatsLogTracker.reset();
  }

  Future<void> _pollWhipDebugStats(int gen, Timer timer) async {
    if (_whipDebugStatsBusy) return;
    if (!identical(_whipDebugStatsTimer, timer) ||
        gen != _generation() ||
        _track == null ||
        _whipCodec == null) {
      return;
    }
    _whipDebugStatsBusy = true;
    try {
      WhipRelayStats? relayStats;
      final source = _whipSource;
      if (source != null) {
        try {
          relayStats = await source.stats();
        } on Object catch (e) {
          log('voice').fine('WHIP リレー統計の取得に失敗しました', e);
        }
      }
      final sendStats = await refreshSendStats();
      if (!identical(_whipDebugStatsTimer, timer) ||
          gen != _generation() ||
          _track == null ||
          _whipCodec == null) {
        return;
      }
      _whipStatsLogTracker.record(relay: relayStats, send: sendStats);
    } on Object catch (e) {
      log('voice').fine('WHIP デバッグ統計の定期取得に失敗しました', e);
    } finally {
      _whipDebugStatsBusy = false;
    }
  }

  /// WHIP 共有開始後の配信側検査を予約する。
  void _scheduleWhipPublishCheck(int gen) {
    _cancelWhipPublishCheck();
    _whipCheckTimer = Timer(_whipCheckDelays.first, () {
      _whipCheckTimer = null;
      unawaited(_checkWhipPublish(gen));
    });
  }

  /// WHIP 共有の配信側（LiveKit 送信）を検査し、問題があればログへ残す。
  ///
  /// サーバーが配信コーデックを書き換えていた場合はパススルーが壊れている
  /// ので共有を停止する。コーデック一致でもエンコーダーがパススルーでは
  /// ない・フレームが 1 も送れていない場合は警告だけ出す。
  Future<void> _checkWhipPublish(int gen) async {
    if (gen != _generation() || _track == null || _whipCodec == null) return;
    final round = _whipCheckRound;
    WhipSendStats? stats;
    try {
      // `engine` / `publisher` は LiveKit が internal 指定しているが、配信側の
      // 統計はここ以外に読めないため意図的に参照する (読み取り専用)。
      // ignore: invalid_use_of_internal_member
      final engine = _room()?.engine;
      // ignore: invalid_use_of_internal_member
      final pc = engine?.publisher?.pc;
      if (pc != null) {
        stats = parseWhipSendStats(await pc.getStats());
        if (round == 0) {
          final offer = await pc.getLocalDescription();
          final answer = await pc.getRemoteDescription();
          final enabled = engine!.enabledPublishCodecs
              ?.map((c) => c.mime.toLowerCase())
              .where((m) => m.startsWith('video/'))
              .toList();
          log('voice').info(
            'WHIP 配信側の SDP: '
            'offer=${videoCodecsInSdp(offer?.sdp)}, '
            'answer=${videoCodecsInSdp(answer?.sdp)}, '
            'enabledPublishCodecs=$enabled',
          );
          try {
            final recvCaps = await rtc.getRtpReceiverCapabilities('video');
            final sendCaps = await rtc.getRtpSenderCapabilities('video');
            String describe(rtc.RTCRtpCapabilities caps) {
              final codecs = caps.codecs;
              if (codecs == null) return '';
              return codecs
                  .map((c) => c.mimeType.toLowerCase())
                  .where((m) => m.startsWith('video/'))
                  .join(',');
            }

            log('voice').info(
              'WHIP 配信側の映像コーデック能力: '
              'receiver=${describe(recvCaps)}, '
              'sender=${describe(sendCaps)}',
            );
          } on Object catch (e) {
            log('voice').fine('WHIP の映像コーデック能力取得に失敗しました', e);
          }
        }
      }
    } on Object catch (e) {
      log('voice').fine('WHIP の配信側統計の取得に失敗しました', e);
    }
    if (gen != _generation() || _track == null || _whipCodec == null) return;
    _whipCheckRound = round + 1;
    _whipSendStats = stats;
    final codec = _whipCodec!;
    final trackCodec = _publication?.track?.codec;
    final statsCodec = stats?.codecName;
    final actualCodec = (statsCodec != null && statsCodec.isNotEmpty)
        ? statsCodec
        : (trackCodec ?? 'unknown');
    log('voice').info(
      'WHIP 配信側 (${_whipCheckDelays[round].inSeconds}s): '
      'codec=$actualCodec, requested=${codec.name}, '
      'trackCodec=${trackCodec ?? '-'}, '
      'encoder=${stats?.encoderImplementation ?? 'unknown'}, '
      'framesSent=${stats?.framesSent ?? -1}, '
      'fps=${stats?.framesPerSecond ?? -1}',
    );
    final mismatch = whipCodecMismatch(
      trackCodec: trackCodec,
      statsCodecName: statsCodec,
      requested: codec,
    );
    if (mismatch != null) {
      log('voice').warning(
        'WHIP の配信コーデックがサーバー側で書き換えられました '
        '(要求: ${codec.name}, 実際: $mismatch)。'
        'パススルーは映像を送れないため共有を停止します',
      );
      await stop();
      return;
    }
    final encoder = stats?.encoderImplementation;
    if (encoder != null && !encoder.startsWith('Passthrough')) {
      log('voice').warning(
        'WHIP の配信エンコーダーがパススルーではありません '
        '(encoder: $encoder)',
      );
    }
    // 最終ラウンドで 1 フレームも送れていなければ、エンコーダーが
    // リレーされたフレームを全て拒否している（コーデック不一致と同様の症状）。
    if (_whipCheckRound == _whipCheckDelays.length &&
        stats != null &&
        stats.framesSent == 0) {
      log('voice').warning(
        'WHIP は LiveKit へ映像フレームを 1 も送れていません '
        '(エンコーダーがフレームを拒否している可能性)',
      );
    }
    if (_whipCheckRound < _whipCheckDelays.length) {
      _whipCheckTimer = Timer(
        _whipCheckDelays[_whipCheckRound] - _whipCheckDelays[round],
        () {
          _whipCheckTimer = null;
          unawaited(_checkWhipPublish(gen));
        },
      );
    }
  }

  Future<void> _stopScreenShare() async {
    final gen = _generation();
    _cancelWhipPublishCheck();
    _stopWhipDebugStatsTimer();
    // 先にフィールドを空にし、停止待ちの間に再開始・参照されないようにする。
    final track = _track;
    final audioTrack = _audioTrack;
    final publication = track == null
        ? _publication
        : _resolveScreenSharePublication(track);
    final audioPublication = audioTrack == null
        ? _audioPublication
        : _resolveScreenShareAudioPub(audioTrack);
    _track = null;
    _publication = null;
    _audioTrack = null;
    _audioPublication = null;
    _sourceName = null;
    _whipCodec = null;
    _whipSource = null;
    final local = _room()?.localParticipant;
    if (local != null) {
      log('voice').fine('画面共有の停止: unpublish から');
      if (publication != null) {
        try {
          await local.removePublishedTrack(publication.sid);
        } on Object {
          // 退出処理と競合した場合など。
        }
      }
      if (audioPublication != null) {
        try {
          await local.removePublishedTrack(audioPublication.sid);
        } on Object {
          // 退出処理と競合した場合など。
        }
      }
    }
    log('voice').fine('画面共有の停止: トラックの破棄へ');
    await disposeLocalTrack(track);
    await disposeLocalTrack(audioTrack);
    // 退出→再参加→新しい共有の開始と競合した場合、古い停止処理で新しい共有の
    // 視聴・選択状態を消さない（トラックの解放は上で済ませてある）。
    if (gen != _generation()) return;
    final localId = _localStreamId();
    if (localId != null) _onLocalStreamStopped(localId);
    _stopRequested = false;
    _onRebuildParticipants();
  }

  /// [track] に対応する現在のローカル映像 publication を解決する。
  ///
  /// full reconnect では LiveKit の `rePublishAllTracks()` が publication を
  /// 作り直して sid が変わるため、フィールドに保持した古い sid ではなく、
  /// LiveKit 側が現在持っている publication を優先して unpublish する。
  lk.LocalTrackPublication<lk.LocalVideoTrack>? _resolveScreenSharePublication(
    lk.LocalVideoTrack track,
  ) {
    final local = _room()?.localParticipant;
    if (local != null) {
      for (final pub in local.videoTrackPublications) {
        if (identical(pub.track, track)) return pub;
      }
    }
    return _publication;
  }

  /// [track] に対応する現在の画面共有音声の publication を解決する。
  lk.LocalTrackPublication<lk.LocalAudioTrack>? _resolveScreenShareAudioPub(
    lk.LocalAudioTrack track,
  ) {
    final local = _room()?.localParticipant;
    if (local != null) {
      for (final pub in local.audioTrackPublications) {
        if (identical(pub.track, track)) return pub;
      }
    }
    return _audioPublication;
  }

  /// OS 側でキャプチャが終了した（ウィンドウ閉鎖・Wayland ポータルの終了など）ことを検知する。
  ///
  /// [track] が共有中のトラックなら [stop] を呼ぶ。共有中でない
  /// （publish 前・停止済みの）ときは [onEndedWhileStarting] を呼ぶだけで、
  /// 開始処理側が中断判定（中止すべきか）に使えるようにする。停止済みなら
  /// どちらも実質何もしないので、自分自身の停止で発火してもループしない。
  void _installScreenShareEndedHandler(
    lk.LocalVideoTrack track,
    int gen, {
    void Function()? onEndedWhileStarting,
  }) {
    try {
      final mediaTrack = track.mediaStreamTrack;
      // LiveKit は同じ `onEnded` で `TrackEndedEvent` を流しているため、上書きせず包む。
      final previous = mediaTrack.onEnded;
      mediaTrack.onEnded = () {
        try {
          previous?.call();
        } on Object catch (e) {
          log('voice').fine('画面共有の終了通知の転送に失敗しました', e);
        }
        if (gen != _generation()) return;
        if (identical(_track, track)) {
          log('voice').info('画面共有が OS 側で終了しました');
          unawaited(
            stop().catchError((Object e, StackTrace s) {
              log('voice').warning('画面共有の自動停止に失敗しました', e, s);
            }),
          );
          return;
        }
        // publish 前（または停止済み）は、開始処理に中断だけを伝える。
        onEndedWhileStarting?.call();
      };
    } on Object catch (e) {
      log('voice').fine('画面共有の終了検知を設定できませんでした', e);
    }
  }

  /// 画面共有の取得失敗を [VoiceScreenShareErrorCode] へ分類する。
  ///
  /// flutter_webrtc は `getUserMedia` の失敗を `PlatformException` ではなく
  /// `"Unable to getUserMedia: DOMException, NotAllowedError"` のような **String** で
  /// throw することがあるため、文字列表現も併せて判定する（カメラと同じ扱い）。
  /// ユーザーがピッカーを取り消した場合の [VoiceScreenShareErrorCode.cancelled] は
  /// キャプチャ開始前に分かるので、UI 側（ピッカー）が付ける。
  static VoiceScreenShareErrorCode classifyScreenShareCaptureError(
    Object error,
  ) {
    final message = error is PlatformException
        ? '${error.message ?? ''} ${error.details ?? ''}'
        : '$error';
    if (message.contains('NotAllowedError')) {
      return VoiceScreenShareErrorCode.permissionDenied;
    }
    // ネイティブのキャプチャ失敗は、存在しないソース ID を渡したときに
    // `Incorrect video->deviceId` のような文言で返ってくる。
    if (message.contains('NotFound') ||
        message.contains('source not found') ||
        message.contains('Incorrect video->deviceId')) {
      return VoiceScreenShareErrorCode.sourceNotFound;
    }
    return VoiceScreenShareErrorCode.unavailable;
  }

  /// 配信中の画面共有へビットレート・フレームレートを即時反映する。
  ///
  /// simulcast を使わない設定なのでエンコーディングは 1 つ。ネゴシエーション前などで
  /// `encodings` が空の場合は何もしない（その場合は次回開始時の publishOptions が効く）。
  Future<void> applyEncoding(BroadcastSettings settings) async {
    final sender = _track?.sender;
    if (sender == null) return;
    // WHIP パススルーは OBS のエンコーダーが送出を決めるため、配信設定の
    // ビットレート・フレームレートは適用しない（applyEncoding は無視）。
    if (_whipCodec != null) return;
    try {
      final params = sender.parameters;
      final encodings = params.encodings;
      if (encodings == null || encodings.isEmpty) {
        // ネゴシエーション前など、まだエンコーディングが無い場合は何もできない。
        // 次回の共有開始時に publishOptions として反映される。
        log('voice').fine('画面共有のエンコーディングがまだ無いため、設定の即時反映をスキップします');
        return;
      }
      final maxBitrate =
          clampScreenShareBitrateKbps(settings.screenShareBitrateKbps) * 1000;
      final maxFramerate = clampScreenShareFps(settings.screenShareFps);
      final previous = [
        for (final e in encodings) (e.maxBitrate, e.maxFramerate),
      ];
      void rollback() {
        for (var i = 0; i < encodings.length; i++) {
          encodings[i].maxBitrate = previous[i].$1;
          encodings[i].maxFramerate = previous[i].$2;
        }
      }

      var changed = false;
      for (final encoding in encodings) {
        if (encoding.maxBitrate != maxBitrate) {
          encoding.maxBitrate = maxBitrate;
          changed = true;
        }
        if (encoding.maxFramerate != maxFramerate) {
          encoding.maxFramerate = maxFramerate;
          changed = true;
        }
      }
      if (!changed) return;
      try {
        final result = await sender.setParameters(params);
        if (!result) {
          rollback();
          log('voice').warning('画面共有のビットレート・フレームレートの反映が拒否されました');
        }
      } on Object catch (e) {
        rollback();
        log('voice').warning('画面共有のビットレート・フレームレートの反映に失敗しました', e);
      }
    } on Object catch (e) {
      log('voice').warning('画面共有のビットレート・フレームレートの反映に失敗しました', e);
    }
  }

  /// 退出・破棄時に、最初の await より前に画面共有状態を同期的に落とす。
  ///
  /// 進行中の生成・publish は `generation` と [_stopRequested] で中断させる。
  /// [_stopRequested] はここで false に戻さない（元の挙動）。
  ({lk.LocalVideoTrack? video, lk.LocalAudioTrack? audio}) beginTeardown() {
    _stopRequested = true;
    _busy = false;
    _cancelWhipPublishCheck();
    _stopWhipDebugStatsTimer();
    final video = _track;
    final audio = _audioTrack;
    _track = null;
    _publication = null;
    _audioTrack = null;
    _audioPublication = null;
    _sourceName = null;
    _whipCodec = null;
    _whipSource = null;
    return (video: video, audio: audio);
  }
}
