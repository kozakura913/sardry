// WHIP セッション: OBS のオファーを受けて、エンコード済みリレーへ繋ぐ。
//
// ピア接続とエンコード済みリレー (flutter-webrtc) はこのファイルの
// ラッパでのみ扱い、セッション本体は差し替え可能なインターフェースだけで
// 組む。デコードも再エンコードもしない。
//
// トリクル ICE には対応しないので、ICE の候補が集まり終わるまで待ってから
// SDP アンサーを返す (タイムアウト 2 秒)。

import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../../core/logging.dart';
import 'whip_models.dart';
import 'whip_server.dart';

/// ICE 候補集めのタイムアウト (トリクル ICE 非対応のため待ち切る)。
const Duration kWhipIceGatheringTimeout = Duration(seconds: 2);

/// 音声トラックが映像より遅れて届くことがあるため、リレーを作る前に
/// 待つ時間 (音声リレーは作成時に受信側を固定する)。
const Duration kWhipAudioGrace = Duration(milliseconds: 300);

/// flutter_webrtc のピア接続とエンコード済みリレーを使う構成。
/// テストでは同じインターフェースの偽物に差し替える。

/// 受信側のコーデック優先順位を作る。
///
/// 提示済みでないペイロードタイプは setCodecPreferences が拒否するため、
/// オファーのペイロードタイプと受信側の能力の積だけを使う。
/// 優先は `[preferred]` の順、次に rtx (H.264 / AV1 の再送拡張)。
/// red や ulpfec など映像本体でない符号は除く (libwebrtc が自分で扱う)。
List<RTCRtpCodecCapability> whipCodecPreferences({
  required List<RTCRtpCodecCapability> capabilities,
  required List<WhipSdpMedia> media,
  required List<String> preferred,
}) {
  final offered = <String>{};
  for (final m in media) {
    offered.addAll(m.codecs.values);
  }
  bool matches(String mimeType, String name) =>
      mimeType.toLowerCase().endsWith('/$name');
  bool allowed(String mimeType) {
    for (final name in preferred) {
      if (matches(mimeType, name)) return true;
    }
    return matches(mimeType, 'rtx') && offered.contains('rtx');
  }

  final filtered = capabilities
      .where((codec) => allowed(codec.mimeType))
      .toList();
  int rank(String mimeType) {
    final index = preferred.indexWhere((name) => matches(mimeType, name));
    return index < 0 ? preferred.length : index;
  }

  filtered.sort((a, b) => rank(a.mimeType).compareTo(rank(b.mimeType)));
  return filtered;
}

/// ICE サーバーなし、max-bundle のピア接続。
abstract interface class WhipPeer {
  /// OBS のオファーをリモートの description に設定する。
  Future<void> setRemoteOffer(String sdp);

  /// トラックの到着 (映像と音声の受信側を here で受け取る)。
  set onTrack(void Function(RTCTrackEvent event)? handler);

  /// 受信側のコーデック優先順位を適用する (H.264 / AV1、Opus)。
  ///
  /// オファー側に対応符号が無い場合は設定せず、false を返す。
  Future<void> applyReceiveCodecPreferences({
    required List<WhipSdpMedia> offerMedia,
    required WhipVideoCodec videoCodec,
    required bool audioOpus,
  });

  /// SDP アンサーを作る (ICE 候補が集まり終わるまで待つ)。
  Future<String> createAnswer();

  /// 接続状態の変化。
  Stream<WhipConnectionState> get connectionStates;

  /// リレーを作る相手が使うピア接続 (ネイティブ実装でなければならない)。
  RTCPeerConnection get relayPeerConnection;

  /// ピア接続固有の ID (ログの識別子。SDP の ICE 名ではない)。
  String get id;

  /// 後片付け。二重に呼んでも例外は投げない。
  Future<void> dispose();
}

/// 接続の設定。PoC では ICE サーバーを使わない (localhost のみ)。
const Map<String, dynamic> kWhipPeerConfiguration = <String, dynamic>{
  'iceServers': <dynamic>[],
  'sdpSemantics': 'unified-plan',
  'bundlePolicy': 'max-bundle',
};

/// flutter_webrtc のピア接続のラッパ。
class WhipWebRtcPeer implements WhipPeer {
  WhipWebRtcPeer(this._pc) : id = 'whip-peer-${_peerCounter++}';

  static Future<WhipWebRtcPeer> create() async {
    final pc = await createPeerConnection(
      Map<String, dynamic>.from(kWhipPeerConfiguration),
    );
    return WhipWebRtcPeer(pc);
  }

  static int _peerCounter = 0;

  final RTCPeerConnection _pc;

  @override
  final String id;

  @override
  RTCPeerConnection get relayPeerConnection => _pc;

  @override
  set onTrack(void Function(RTCTrackEvent event)? handler) {
    _pc.onTrack = handler;
  }

  @override
  Future<void> setRemoteOffer(String sdp) =>
      _pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));

  @override
  Future<void> applyReceiveCodecPreferences({
    required List<WhipSdpMedia> offerMedia,
    required WhipVideoCodec videoCodec,
    required bool audioOpus,
  }) async {
    final videoMedia = offerMedia.where((m) => m.kind == 'video').toList();
    final audioMedia = offerMedia.where((m) => m.kind == 'audio').toList();
    final transceivers = await _pc.getTransceivers();
    var videoApplied = false;
    RTCRtpCapabilities? videoCaps;
    RTCRtpCapabilities? audioCaps;
    for (final transceiver in transceivers) {
      final kind = _transceiverKind(transceiver);
      if (kind == 'video') {
        videoCaps ??= await getRtpReceiverCapabilities('video');
        final codecs = whipCodecPreferences(
          capabilities: videoCaps.codecs ?? const <RTCRtpCodecCapability>[],
          media: videoMedia,
          preferred: [videoCodec.name],
        );
        if (codecs.isEmpty) {
          // オファーと能力の積に映像コーデックが無い (対応外のオファー)。
          throw WhipUnsupportedVideoCodecException(
            videoMedia.expand((m) => m.codecs.values).toSet().toList(),
          );
        }
        await transceiver.setCodecPreferences(codecs);
        videoApplied = true;
      } else if (kind == 'audio') {
        audioCaps ??= await getRtpReceiverCapabilities('audio');
        final codecs = whipCodecPreferences(
          capabilities: audioCaps.codecs ?? const <RTCRtpCodecCapability>[],
          media: audioMedia,
          preferred: const ['opus'],
        );
        if (codecs.isEmpty) {
          // Opus が無いオファー。音声なしで続行するため設定しない。
          log('voice').warning('WHIP: 音声の優先コーデックを設定できません');
          continue;
        }
        await transceiver.setCodecPreferences(codecs);
      }
    }
    if (!videoApplied) {
      throw WhipSdpException('映像のトランシーバーがありません');
    }
    if (audioOpus && !transceivers.any((t) => _transceiverKind(t) == 'audio')) {
      log('voice').fine('WHIP: 音声のトランシーバーがないため音声なしで続けます');
    }
  }

  /// トランシーバーのメディア種別。
  ///
  /// 受信側のトラックはトラック到着前は付かないため、ピア接続固有の
  /// mid (`-v-...` / `-a-...`) も手がかりにする。
  String? _transceiverKind(RTCRtpTransceiver transceiver) {
    final kind = transceiver.receiver.track?.kind;
    if (kind != null) return kind;
    final mid = transceiver.mid;
    if (mid.contains('-v-')) return 'video';
    if (mid.contains('-a-')) return 'audio';
    return null;
  }

  @override
  Future<String> createAnswer() async {
    final answer = await _pc.createAnswer();
    await _pc.setLocalDescription(answer);
    await _waitForIceGathering();
    final local = await _pc.getLocalDescription();
    return local?.sdp ?? answer.sdp ?? '';
  }

  @override
  Stream<WhipConnectionState> get connectionStates {
    final controller = StreamController<WhipConnectionState>();
    _pc.onIceConnectionState = (state) {
      if (controller.isClosed) return;
      final mapped = _mapState(state);
      if (mapped != null) controller.add(mapped);
    };
    controller.onCancel = () {
      _pc.onIceConnectionState = null;
    };
    return controller.stream;
  }

  WhipConnectionState? _mapState(RTCIceConnectionState state) =>
      switch (state) {
        RTCIceConnectionState.RTCIceConnectionStateNew ||
        RTCIceConnectionState.RTCIceConnectionStateCount => null,
        RTCIceConnectionState.RTCIceConnectionStateChecking =>
          WhipConnectionState.connecting,
        RTCIceConnectionState.RTCIceConnectionStateConnected =>
          WhipConnectionState.connected,
        RTCIceConnectionState.RTCIceConnectionStateCompleted =>
          WhipConnectionState.completed,
        RTCIceConnectionState.RTCIceConnectionStateDisconnected =>
          WhipConnectionState.disconnected,
        RTCIceConnectionState.RTCIceConnectionStateFailed =>
          WhipConnectionState.failed,
        RTCIceConnectionState.RTCIceConnectionStateClosed =>
          WhipConnectionState.closed,
      };

  /// ICE の候補集め完了を待つ。タイムアウトしたらそのまま進む。
  Future<void> _waitForIceGathering() async {
    if (_pc.iceGatheringState ==
        RTCIceGatheringState.RTCIceGatheringStateComplete) {
      return;
    }
    final completer = Completer<void>();
    void listener(RTCIceGatheringState state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !completer.isCompleted) {
        completer.complete();
      }
    }

    _pc.onIceGatheringState = listener;
    final timer = Timer(kWhipIceGatheringTimeout, () {
      if (!completer.isCompleted) {
        log('voice').warning('WHIP の ICE 候補集めがタイムアウトしました');
        completer.complete();
      }
    });
    try {
      await completer.future;
    } finally {
      timer.cancel();
      _pc.onIceGatheringState = null;
    }
  }

  @override
  Future<void> dispose() async {
    log('voice').fine('WHIP: ピア接続を close します');
    try {
      await _pc.close();
    } on Object catch (e) {
      log('voice').fine('WHIP ピア接続の close に失敗しました', e);
    }
    log('voice').fine('WHIP: ピア接続を dispose します');
    try {
      await _pc.dispose();
    } on Object catch (e) {
      log('voice').fine('WHIP ピア接続の dispose に失敗しました', e);
    }
  }
}

/// エンコード済みリレー。テストでは偽物に差し替える。
abstract interface class WhipRelayHandle {
  /// リレーをローカルトラックへ作るためのソース ID。
  String get sourceId;

  /// リレーのイベント。
  Stream<WhipRelayEvent> get events;

  /// 統計。
  Future<WhipRelayStats> stats();

  /// レシーバーのデコードによるプレビューを有効/無効にする。
  Future<void> setPreviewEnabled(bool enabled);

  /// 送信側にキーフレームを求める (OBS は PLI を無視するため参考程度)。
  Future<void> requestKeyFrame();

  /// リレーを破棄する。二重に呼んでも例外は投げない。
  Future<void> dispose();
}

/// リレーを作る口。[video] は必須、[audio] はオファーに Opus があり
/// 音声トラックが届いたときだけ入る。
typedef WhipRelayFactory = Future<WhipRelayHandle> Function(
  RTCPeerConnection pc,
  RTCRtpReceiver video, {
  RTCRtpReceiver? audio,
});

/// プレビュー描画に使う受信映像トラックの情報。
///
/// OBS のオファーは `msid` を省略することがあり、その場合は `onTrack` に
/// ストリームが付かない。ネイティブの `RTCVideoRenderer` は trackId だけで
/// トラックを引けるため、[stream] は null のままでも描画できる。
class WhipPreviewSource {
  const WhipPreviewSource({required this.trackId, this.stream});

  /// レシーバーが持つリモート映像トラックの ID。
  final String trackId;

  /// トラックが含まれる MediaStream (OBS が `msid` を送った場合だけ)。
  final MediaStream? stream;

  @override
  bool operator ==(Object other) =>
      other is WhipPreviewSource &&
      other.trackId == trackId &&
      identical(other.stream, stream);

  @override
  int get hashCode => Object.hash(trackId, identityHashCode(stream));

  @override
  String toString() =>
      'WhipPreviewSource(track: $trackId, stream: ${stream?.id ?? 'none'})';
}

/// ランタイム (UI 側) が観察できるセッションの形。
///
/// HTTP の口 (`WhipServerSession`) に加え、状態・統計・リレーのソース ID を
/// 公開する。Riverpod のランタイムはこの形だけでセッションを扱い、
/// テストでは偽物に差し替えられる。
abstract interface class WhipObservableSession implements WhipServerSession {
  /// 状態の変化。
  Stream<WhipState> get states;

  /// 現在の状態。
  WhipState get currentState;

  /// 終了理由 (終了するまで null)。
  WhipEndReason? get endReason;

  /// 音声リレーが動いているか。
  bool get audioRelayEnabled;

  /// ネゴシエートした (リレーが報告した) 映像コーデック。
  WhipVideoCodec get videoCodec;

  /// リレーのローカルトラック用ソース ID (リレーができるまで null)。
  String? get relaySourceId;

  /// プレビュー描画用の受信映像トラック (トラックが到着するまで null)。
  WhipPreviewSource? get previewSource;

  /// プレビュー描画用のトラックの変化。セッション破棄時は null を流す。
  Stream<WhipPreviewSource?> get previewSourceChanges;

  /// プレビュー用のデコードを有効/無効にする。
  ///
  /// リレー作成前でも希望値を保存し、リレーができたときに適用する。
  Future<void> setPreviewEnabled(bool enabled);

  /// リレーの統計 (リレーが出来るまで null)。
  Future<WhipRelayStats?> stats();

  /// 送信側 (OBS) にキーフレームを求める。
  Future<void> requestKeyFrame();
}

/// flutter-webrtc の EncodedRelay のラッパ。
class WhipWebRtcRelay implements WhipRelayHandle {
  WhipWebRtcRelay(this._relay) {
    _subscription = _relay.events.listen((event) {
      if (_controller.isClosed) return;
      final mapped = _mapEvent(event);
      if (mapped != null) _controller.add(mapped);
    });
  }

  static Future<WhipWebRtcRelay> create(
    RTCPeerConnection pc,
    RTCRtpReceiver video, {
    RTCRtpReceiver? audio,
  }) async {
    final relay = await EncodedRelay.create(pc, video, audioReceiver: audio);
    return WhipWebRtcRelay(relay);
  }

  /// リレーがこのビルドで使えるか (対応環境の判定に使う)。
  static Future<bool> isSupported() => EncodedRelay.isSupported();

  final EncodedRelay _relay;
  final StreamController<WhipRelayEvent> _controller =
      StreamController<WhipRelayEvent>.broadcast();
  StreamSubscription<EncodedRelayEvent>? _subscription;
  bool _disposed = false;

  WhipRelayEvent? _mapEvent(EncodedRelayEvent event) => switch (event) {
    EncodedRelayFirstKeyFrame() => WhipRelayFirstKeyFrame(
      codec: whipCodecFromRelayName(event.codec),
    ),
    EncodedRelayResolutionChanged() => WhipRelayResolutionChanged(
      event.width,
      event.height,
    ),
    EncodedRelayEnded() => const WhipRelayEnded(),
  };

  @override
  String get sourceId => _relay.displaySourceId;

  @override
  Stream<WhipRelayEvent> get events => _controller.stream;

  @override
  Future<WhipRelayStats> stats() async {
    final stats = await _relay.getStats();
    return WhipRelayStats(
      frames: stats.frames,
      keyFrames: stats.keyFrames,
      dropped: stats.dropped,
      width: stats.width,
      height: stats.height,
      codec: whipCodecFromRelayName(stats.codec),
      audioPackets: stats.audioPackets,
      audioDropped: stats.audioDropped,
    );
  }

  @override
  Future<void> setPreviewEnabled(bool enabled) =>
      _relay.setPreviewEnabled(enabled);

  @override
  Future<void> requestKeyFrame() => _relay.requestKeyFrame();

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _subscription?.cancel();
    _subscription = null;
    log('voice').fine('WHIP: エンコード済みリレーを dispose します');
    await _relay.dispose();
    if (!_controller.isClosed) await _controller.close();
  }
}

/// OBS 1 本分の WHIP セッション。
///
/// SDP のネゴシエーション (映像 H.264 / AV1、音声 Opus) を済ませた状態で
/// 返す。トラックが届いたらエンコード済みリレーを作り、最初のキーフレーム
/// で配信中になる。音声のリレーに失敗しても映像の共有は続ける。
class WhipSession implements WhipObservableSession {
  WhipSession._({
    required this.peer,
    required this.relayFactory,
    required this.offerMedia,
    required this.videoCodec,
    required this.audioOpus,
    this.audioGrace = kWhipAudioGrace,
  });

  /// オファーからセッションを作る。
  ///
  /// SDP が壊れている場合や、H.264 / AV1 がネゴシエートできない場合は
  /// [FormatException] を投げる (HTTP では 400 / 406 になる)。
  static Future<WhipSession> create({
    required WhipPeer peer,
    required WhipRelayFactory relayFactory,
    required String offerSdp,
    Duration audioGrace = kWhipAudioGrace,
  }) async {
    final session = WhipSession._(
      peer: peer,
      relayFactory: relayFactory,
      offerMedia: parseWhipSdpMedia(offerSdp),
      videoCodec: WhipVideoCodec.h264,
      audioOpus: false,
      audioGrace: audioGrace,
    );
    try {
      await session._negotiate(offerSdp);
      return session;
    } on Object {
      await session._tearDown();
      await session._stateController.close();
      rethrow;
    }
  }

  final WhipPeer peer;
  final WhipRelayFactory relayFactory;

  /// オファーから解析したメディア記述。
  final List<WhipSdpMedia> offerMedia;

  /// ネゴシエートした (リレーが報告した) 映像コーデック。
  @override
  WhipVideoCodec videoCodec;

  /// オファーに Opus があったか。
  bool audioOpus;

  final Duration audioGrace;

  String _answerSdp = '';
  WhipState _state = const WhipStateIdle();
  WhipEndReason? _endedReason;
  bool _closed = false;
  bool _videoTrackSeen = false;
  bool _audioRelay = false;
  WhipRelayHandle? _relay;
  RTCRtpReceiver? _videoReceiver;
  RTCRtpReceiver? _audioReceiver;
  WhipPreviewSource? _previewSource;
  bool _previewEnabled = false;
  int _width = 0;
  int _height = 0;
  bool _firstKeyFrame = false;
  final List<String> _warnings = <String>[];
  final StreamController<WhipState> _stateController =
      StreamController<WhipState>.broadcast();
  final StreamController<WhipPreviewSource?> _previewSourceController =
      StreamController<WhipPreviewSource?>.broadcast();
  final Completer<void> _done = Completer<void>();
  StreamSubscription<WhipConnectionState>? _connectionSubscription;
  StreamSubscription<WhipRelayEvent>? _relaySubscription;
  Future<void>? _closeTask;

  @override
  String get answerSdp => _answerSdp;

  /// 状態の変化。
  @override
  Stream<WhipState> get states => _stateController.stream;

  @override
  WhipState get currentState => _state;

  /// 終了理由 (終了するまで null)。
  @override
  WhipEndReason? get endReason => _endedReason;

  /// 音声リレーが動いているか。
  @override
  bool get audioRelayEnabled => _audioRelay;

  /// 警告 (音声リレーの失敗や対応外コーデックなど)。ログと同じ文言。
  List<String> get warnings => List.unmodifiable(_warnings);

  /// リレーのローカルトラック用ソース ID (リレーができるまで null)。
  @override
  String? get relaySourceId => _relay?.sourceId;

  @override
  WhipPreviewSource? get previewSource => _previewSource;

  @override
  Stream<WhipPreviewSource?> get previewSourceChanges =>
      _previewSourceController.stream;

  @override
  Future<void> get done => _done.future;

  /// ネゴシエーション: オファー設定 -> 受信側の優先順位 -> アンサー。
  Future<void> _negotiate(String offerSdp) async {
    if (offerMedia.isEmpty) {
      throw WhipSdpException('SDP にメディア記述がありません');
    }
    final video = offerMedia
        .where((m) => m.kind == 'video' && m.active)
        .toList();
    final audio = offerMedia
        .where((m) => m.kind == 'audio' && m.active)
        .toList();
    if (video.isEmpty) {
      throw WhipSdpException('SDP に映像のメディアがありません');
    }
    final codec = pickWhipVideoCodec(video);
    if (codec == null) {
      throw WhipUnsupportedVideoCodecException(_offeredCodecNames(video));
    }
    videoCodec = codec;
    audioOpus = whipOfferHasOpus(audio);
    if (audio.isNotEmpty && !audioOpus) {
      _addWarning(
        '音声コーデックが対応していません '
        '(${_offeredCodecNames(audio).join(', ')})。音声なしで続けます',
      );
    }

    // setRemoteOffer を設定する前にトラックハンドラを登録する。
    // setRemoteDescription の完了前に onTrack が届くことがあるため。
    peer.onTrack = _handleTrack;
    await peer.setRemoteOffer(offerSdp);
    _connectionSubscription = peer.connectionStates.listen(
      _handleConnectionState,
      onError: (Object e) {
        log('voice').fine('WHIP 接続状態の受信でエラー', e);
      },
    );

    await peer.applyReceiveCodecPreferences(
      offerMedia: offerMedia,
      videoCodec: codec,
      audioOpus: audioOpus,
    );
    _answerSdp = await peer.createAnswer();
    _setState(const WhipStateConnecting());
    log('voice').info(
      'WHIP セッション ${peer.id}: ${codec.name.toUpperCase()} を受理しました'
      '${audioOpus ? ' (音声 Opus 付き)' : ' (音声なし)'}',
    );
  }

  List<String> _offeredCodecNames(List<WhipSdpMedia> media) {
    final names = <String>{};
    for (final m in media) {
      for (final pt in m.payloadTypes) {
        final name = m.codecName(pt);
        if (name.isNotEmpty) names.add(name);
      }
    }
    return names.toList();
  }

  void _handleTrack(RTCTrackEvent event) {
    final kind = event.track.kind;
    final receiver = event.receiver;
    if (receiver == null) return;
    if (kind == 'video') {
      _videoReceiver = receiver;
      final trackId = event.track.id;
      if (trackId != null && !_previewSourceController.isClosed) {
        final stream = event.streams.isNotEmpty ? event.streams.first : null;
        _previewSource = WhipPreviewSource(trackId: trackId, stream: stream);
        _previewSourceController.add(_previewSource);
      }
      if (!_videoTrackSeen) {
        _videoTrackSeen = true;
        unawaited(_startRelay());
      }
    } else if (kind == 'audio') {
      _audioReceiver = receiver;
    }
  }

  void _handleConnectionState(WhipConnectionState state) {
    switch (state) {
      case WhipConnectionState.connected:
      case WhipConnectionState.completed:
        if (_firstKeyFrame) {
          // 接続完了。キーフレームが先に来ていればそのまま配信中へ進む。
          _applyStreaming(connectedNow: true);
        } else {
          _setState(const WhipStateConnected());
        }
      case WhipConnectionState.failed:
        _end(WhipEndReason.connectionFailed);
      case WhipConnectionState.closed:
        _end(WhipEndReason.clientClosed);
      case WhipConnectionState.connecting:
      case WhipConnectionState.disconnected:
        // 再接続はしない (PoC)。disconnected は復旧することがあるため待機。
        break;
    }
  }

  /// トラックが届いたのでリレーを作る。
  Future<void> _startRelay() async {
    try {
      await _createRelay();
    } on Object catch (e, s) {
      log('voice').warning('WHIP リレーの作成に失敗しました', e, s);
      _end(WhipEndReason.setupFailed, error: e);
    }
  }

  Future<void> _createRelay() async {
    final video = _videoReceiver;
    if (video == null) return;
    if (_endedReason != null || _closed) return;
    // 音声リレーは作成時に受信側を固定するため、音声トラックを少し待つ。
    if (audioGrace > Duration.zero) {
      await Future<void>.delayed(audioGrace);
    }
    if (_endedReason != null || _closed || _relay != null) return;
    final audio = audioOpus ? _audioReceiver : null;
    WhipRelayHandle relay;
    try {
      relay = await relayFactory(peer.relayPeerConnection, video, audio: audio);
      _audioRelay = audio != null;
    } on Object catch (e) {
      if (audio == null) rethrow;
      // 音声付きで作れない場合は音声なしで作り直す (映像は止めない)。
      log('voice').warning('音声リレーの作成に失敗しました。映像だけで続けます', e);
      relay = await relayFactory(peer.relayPeerConnection, video);
      _audioRelay = false;
      _addWarning('音声リレーを作れませんでした。音声なしで共有します');
    }
    if (_endedReason != null || _closed) {
      // 作成中にセッションが終わった。
      await relay.dispose();
      return;
    }
    _relay = relay;
    _relaySubscription = relay.events.listen(_handleRelayEvent);
    if (_previewEnabled) {
      try {
        await relay.setPreviewEnabled(true);
      } on Object catch (e) {
        _previewEnabled = false;
        _addWarning('プレビューの有効化に失敗しました');
        log('voice').warning('WHIP プレビューの有効化に失敗しました', e);
      }
    }
    log('voice').info(
      'WHIP リレーを開始しました: ${relay.sourceId}'
      '${_audioRelay ? ' (音声付き)' : ''}',
    );
    if (_firstKeyFrame) _applyStreaming();
  }

  void _handleRelayEvent(WhipRelayEvent event) {
    switch (event) {
      case WhipRelayFirstKeyFrame():
        _firstKeyFrame = true;
        if (event.codec != null) {
          videoCodec = event.codec!;
        }
        _applyStreaming();
      case WhipRelayResolutionChanged():
        _width = event.width;
        _height = event.height;
        if (_state is WhipStateStreaming) {
          final current = _state as WhipStateStreaming;
          _setState(current.copyWith(width: event.width, height: event.height));
        }
      case WhipRelayEnded():
        _end(WhipEndReason.clientClosed);
    }
  }

  /// 配信中へ進む (接続前に届いたキーフレームは、接続完了まで状態に出さない)。
  void _applyStreaming({bool connectedNow = false}) {
    if (_endedReason != null) return;
    if (!_firstKeyFrame) return;
    if (connectedNow || _rank(_state) >= _rank(const WhipStateConnected())) {
      _setState(
        WhipStateStreaming(
          width: _width,
          height: _height,
          codec: videoCodec,
          hasAudio: _audioRelay,
          audioRelayEnabled: _audioRelay,
        ),
      );
      return;
    }
    if (_rank(_state) == _rank(const WhipStateConnecting())) {
      log('voice').fine('WHIP: 最初のキーフレーム到着 (接続待ち)');
    }
  }

  int _rank(WhipState state) => switch (state) {
    WhipStateIdle() => 0,
    WhipStateConnecting() => 1,
    WhipStateConnected() => 2,
    WhipStateStreaming() => 3,
    WhipStateEnded() => 4,
  };

  void _setState(WhipState next) {
    if (_endedReason != null) return;
    if (_rank(next) < _rank(_state)) return;
    if (next is WhipStateStreaming && _state is WhipStateStreaming) {
      // 配信中の更新 (解像度など) は常に流す。
      _state = next;
      _stateController.add(next);
      return;
    }
    if (next == _state) return;
    _state = next;
    _stateController.add(next);
  }

  void _addWarning(String message) {
    _warnings.add(message);
    log('voice').warning('WHIP: $message');
  }

  void _end(WhipEndReason reason, {Object? error}) {
    if (_endedReason != null) return;
    _endedReason = reason;
    _state = WhipStateEnded(reason, error: error);
    _stateController.add(_state);
    log('voice').info('WHIP セッションを終了しました: ${reason.name}');
    unawaited(_tearDown());
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> close() {
    final task = _closeTask;
    if (task != null) return task;
    final closeTask = _close();
    _closeTask = closeTask;
    return closeTask;
  }

  Future<void> _close() async {
    if (_endedReason == null) {
      _endedReason = WhipEndReason.stopped;
      _state = const WhipStateEnded(WhipEndReason.stopped);
      _stateController.add(_state);
    }
    _closed = true;
    await _tearDown();
    if (!_done.isCompleted) _done.complete();
    if (!_stateController.isClosed) await _stateController.close();
  }

  Future<void> _tearDown() async {
    await _relaySubscription?.cancel();
    _relaySubscription = null;
    await _connectionSubscription?.cancel();
    _connectionSubscription = null;
    final relay = _relay;
    _relay = null;
    if (_previewSource != null && !_previewSourceController.isClosed) {
      _previewSource = null;
      _previewSourceController.add(null);
    }
    if (relay != null) {
      try {
        await relay.dispose();
      } on Object catch (e) {
        log('voice').fine('WHIP リレーの破棄に失敗しました', e);
      }
    }
    peer.onTrack = null;
    try {
      await peer.dispose();
    } on Object catch (e) {
      log('voice').fine('WHIP ピア接続の破棄に失敗しました', e);
    }
    if (!_previewSourceController.isClosed) {
      await _previewSourceController.close();
    }
  }

  @override
  Future<void> setPreviewEnabled(bool enabled) async {
    if (_endedReason != null || _closed) return;
    final relay = _relay;
    if (relay == null) {
      _previewEnabled = enabled;
      return;
    }
    if (_previewEnabled == enabled) return;
    try {
      await relay.setPreviewEnabled(enabled);
      _previewEnabled = enabled;
    } on Object catch (e) {
      log('voice').warning('WHIP プレビューの ${enabled ? '有効化' : '無効化'}に失敗しました', e);
      rethrow;
    }
  }

  /// リレーの統計 (リレーが出来るまで null)。
  @override
  Future<WhipRelayStats?> stats() async {
    final relay = _relay;
    if (relay == null) return null;
    return relay.stats();
  }

  /// 送信側 (OBS) にキーフレームを求める。
  @override
  Future<void> requestKeyFrame() async {
    final relay = _relay;
    if (relay == null) return;
    await relay.requestKeyFrame();
  }
}

/// セッションの作成口。
///
/// オファーの事前検査 (H.264 / AV1 が有るか) も行うため、対応外コーデックの
/// オファーはセッションを作らずに 406 で拒否できる。
class WhipSessionFactoryImpl implements WhipSessionFactory {
  WhipSessionFactoryImpl({WhipRelayFactory? relayFactory})
    : _relayFactory = relayFactory ?? _defaultRelayFactory;

  final WhipRelayFactory _relayFactory;

  static Future<WhipRelayHandle> _defaultRelayFactory(
    RTCPeerConnection pc,
    RTCRtpReceiver video, {
    RTCRtpReceiver? audio,
  }) => WhipWebRtcRelay.create(pc, video, audio: audio);

  @override
  Future<WhipSession> create(String offerSdp) async {
    // 事前検査: ここでの判断は HTTP のステータス (406) にできる。
    final media = parseWhipSdpMedia(offerSdp);
    if (media.isEmpty) {
      throw WhipSdpException('SDP にメディア記述がありません');
    }
    final video = media.where((m) => m.kind == 'video' && m.active).toList();
    if (video.isEmpty) {
      throw WhipSdpException('SDP に映像のメディアがありません');
    }
    if (pickWhipVideoCodec(video) == null) {
      throw WhipUnsupportedVideoCodecException(
        video.expand((m) => m.codecs.values).toSet().toList(),
      );
    }
    final peer = await WhipWebRtcPeer.create();
    return WhipSession.create(
      peer: peer,
      relayFactory: _relayFactory,
      offerSdp: offerSdp,
    );
  }
}
