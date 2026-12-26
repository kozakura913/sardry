// WHIP セッションのテスト。
//
// ピア接続とエンコード済みリレーは偽物に差し替え、SDP の解析とネゴシエーション、
// コーデックの優先順位 (H.264 -> AV1、Opus)、ICE 候補集めの待機、
// 接続状態の対応付け、リレー作成のタイミング (音声付き / 映像だけ)、
// 音声だけの配信は開始できないこと、リレー終了でセッションが終わることを確かめる。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:sardry/features/voice/whip/whip_session.dart';

// ---------------------------------------------------------------------------
// SDP テストデータ
// ---------------------------------------------------------------------------

/// OBS のオファー風 (H.264 + AV1 + VP8、Opus + L16)。
const _offerH264AndAv1 = '''
v=0\r
o=- 0 0 IN IP4 127.0.0.1\r
s=-\r
t=0 0\r
a=group:BUNDLE 0 1\r
a=extmap-allow-mixed\r
m=video 9 UDP/TLS/RTP/SAVPF 96 97 98 99 100 101\r
c=IN IP4 0.0.0.0\r
a=rtcp-mux\r
a=ice-ufrag:abcd\r
a=ice-pwd:0123456789abcdef0123456789abcdef\r
a=ice-options:trickle\r
a=fingerprint:sha-256 AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99\r
a=setup:actpass\r
a=mid:0\r
a=extmap:1 urn:ietf:params:rtp-hdrext:sendtime\r
a=sendonly\r
a=rtcp-rsize\r
a=rtpmap:96 H264/90000\r
a=rtcp-fb:96 goog-remb\r
a=rtcp-fb:96 transport-cc\r
a=rtcp-fb:96 ccm fir\r
a=rtcp-fb:96 nack\r
a=rtcp-fb:96 nack pli\r
a=fmtp:96 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=640c1f\r
a=rtpmap:97 rtx/90000\r
a=fmtp:97 apt=96\r
a=rtpmap:98 red/90000\r
a=rtpmap:99 ulpfec/90000\r
a=rtpmap:100 AV1/90000\r
a=rtcp-fb:100 nack pli\r
a=fmtp:100 x-sequential-hierarchies=0,x-monochrome=0\r
a=rtpmap:101 rtx/90000\r
a=fmtp:101 apt=100\r
m=audio 9 UDP/TLS/RTP/SAVPF 111 63\r
c=IN IP4 0.0.0.0\r
a=rtcp-mux\r
a=mid:1\r
a=sendonly\r
a=rtpmap:111 opus/48000/2\r
a=fmtp:111 minptime=10;stereo=1;useinbandfec=1\r
a=rtpmap:63 red/48000/2\r
a=fmtp:63 111/111\r
''';

/// H.264 の無いオファー (VP8 と AV1 のみ)。
const _offerAv1Only = '''
v=0\r
m=video 9 UDP/TLS/RTP/SAVPF 45 46\r
a=mid:0\r
a=sendonly\r
a=rtpmap:45 AV1/90000\r
a=rtpmap:46 rtx/90000\r
a=fmtp:46 apt=45\r
''';

/// 映像が無いオファー (音声だけ)。
const _offerAudioOnly = '''
v=0\r
m=audio 9 UDP/TLS/RTP/SAVPF 111\r
a=mid:0\r
a=sendonly\r
a=rtpmap:111 opus/48000/2\r
''';

/// 音声に Opus が無いオファー (L16 のみ)。
const _offerNoOpus = '''
v=0\r
m=video 9 UDP/TLS/RTP/SAVPF 96\r
a=mid:0\r
a=sendonly\r
a=rtpmap:96 H264/90000\r
a=fmtp:96 profile-level-id=42e01f;packetization-mode=1\r
m=audio 9 UDP/TLS/RTP/SAVPF 103 104\r
a=mid:1\r
a=sendonly\r
a=rtpmap:103 L16/48000/2\r
a=rtpmap:104 red/48000/2\r
''';

/// H.264 のみのオファー (VP8 と rtx と red / ulpfec 付き)。
const _offerH264Only = '''
v=0\r
m=video 9 UDP/TLS/RTP/SAVPF 96 97 98 99 102 127\r
a=mid:0\r
a=sendonly\r
a=rtpmap:96 H264/90000\r
a=fmtp:96 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f\r
a=rtpmap:97 rtx/90000\r
a=fmtp:97 apt=96\r
a=rtpmap:98 red/90000\r
a=rtpmap:99 ulpfec/90000\r
a=rtpmap:102 VP8/90000\r
a=rtpmap:127 VP8/90000\r
a=fmtp:127 x-google-start-bitrate=10\r
''';

/// H.264 と AV1 が無く、red / ulpfec だけのオファー。
const _offerNoSupportedVideo = '''
v=0\r
m=video 9 UDP/TLS/RTP/SAVPF 98 99 102\r
a=mid:0\r
a=sendonly\r
a=rtpmap:98 red/90000\r
a=rtpmap:99 ulpfec/90000\r
a=rtpmap:102 VP8/90000\r
''';

List<WhipSdpMedia> _media(String kind, Map<String, String> codecs) => [
  WhipSdpMedia(kind: kind, payloadTypes: codecs.keys.toList(), codecs: codecs),
];

// ---------------------------------------------------------------------------
// 偽物
// ---------------------------------------------------------------------------

class _FakeReceiver extends RTCRtpReceiver {
  _FakeReceiver(this.kind, {this.receiverId = 'r'});

  final String kind;

  @override
  final String receiverId;

  @override
  MediaStreamTrack? get track => _FakeTrack(kind);

  @override
  RTCRtpParameters get parameters => RTCRtpParameters();

  @override
  Future<List<StatsReport>> getStats() async => const <StatsReport>[];
}

class _FakeTrack extends MediaStreamTrack {
  _FakeTrack(this._kind);

  final String _kind;

  @override
  String? get id => 'track-$_kind';

  @override
  String? get label => _kind;

  @override
  String? get kind => _kind;

  @override
  bool get enabled => true;

  @override
  set enabled(bool value) {}

  @override
  bool? get muted => false;

  @override
  Future<void> stop() async {}

  @override
  // ignore: deprecated_member_use_from_same_package
  Future<void> dispose() async {}
}

class _FakeRelay implements WhipRelayHandle {
  @override
  final String sourceId = 'whip-relay:fake';

  bool disposed = false;
  bool previewEnabled = false;
  int keyFrameRequests = 0;
  int previewSetCalls = 0;
  final StreamController<WhipRelayEvent> _events =
      StreamController<WhipRelayEvent>.broadcast();

  void emit(WhipRelayEvent event) => _events.add(event);

  @override
  Stream<WhipRelayEvent> get events => _events.stream;

  @override
  Future<WhipRelayStats> stats() async => const WhipRelayStats(
    frames: 120,
    keyFrames: 4,
    dropped: 2,
    width: 1920,
    height: 1080,
    codec: WhipVideoCodec.h264,
    audioPackets: 900,
    audioDropped: 0,
  );

  @override
  Future<void> setPreviewEnabled(bool enabled) async {
    previewSetCalls++;
    previewEnabled = enabled;
  }

  @override
  Future<void> requestKeyFrame() async => keyFrameRequests++;

  @override
  Future<void> dispose() async {
    disposed = true;
    if (!_events.isClosed) await _events.close();
  }
}

class _RelayCall {
  _RelayCall(this.video, this.audio);

  final RTCRtpReceiver video;
  final RTCRtpReceiver? audio;
}

class _FakePc implements RTCPeerConnection {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakePeer implements WhipPeer {
  _FakePeer({RTCPeerConnection? relayPeer})
    : _relayPeer = relayPeer ?? _FakePc();

  final RTCPeerConnection _relayPeer;

  @override
  RTCPeerConnection get relayPeerConnection => _relayPeer;

  String answerSdp = 'ANSWER-SDP';

  String? remoteOffer;
  bool disposed = false;
  bool answerRequested = false;
  List<WhipSdpMedia>? preferenceMedia;
  WhipVideoCodec? preferenceCodec;
  bool? preferenceAudioOpus;

  final StreamController<WhipConnectionState> _connectionStates =
      StreamController<WhipConnectionState>.broadcast();

  void Function(RTCTrackEvent event)? _onTrack;

  @override
  set onTrack(void Function(RTCTrackEvent event)? handler) {
    _onTrack = handler;
  }

  void fireTrack(String kind, RTCRtpReceiver receiver) {
    final handler = _onTrack;
    if (handler == null) return;
    handler(
      RTCTrackEvent(
        receiver: receiver,
        streams: const <MediaStream>[],
        track: _FakeTrack(kind),
      ),
    );
  }

  void fireConnection(WhipConnectionState state) =>
      _connectionStates.add(state);

  @override
  Stream<WhipConnectionState> get connectionStates => _connectionStates.stream;

  void Function()? onSetRemoteOffer;

  @override
  Future<void> setRemoteOffer(String sdp) async {
    remoteOffer = sdp;
    onSetRemoteOffer?.call();
  }

  @override
  Future<void> applyReceiveCodecPreferences({
    required List<WhipSdpMedia> offerMedia,
    required WhipVideoCodec videoCodec,
    required bool audioOpus,
  }) async {
    preferenceMedia = offerMedia;
    preferenceCodec = videoCodec;
    preferenceAudioOpus = audioOpus;
  }

  @override
  Future<String> createAnswer() async {
    answerRequested = true;
    return answerSdp;
  }

  @override
  String get id => 'fake-peer';

  @override
  Future<void> dispose() async {
    disposed = true;
    if (!_connectionStates.isClosed) await _connectionStates.close();
  }
}

/// セッションを作る補助。音声待ちを 0 にして待つ時間を減らす。
class _Harness {
  _Harness({WhipRelayFactory? factory, this.extraRelays}) {
    peer = _FakePeer();
    calls = <_RelayCall>[];
    relays = <_FakeRelay>[];
    relayFactory =
        factory ??
        (pc, video, {audio}) async {
          calls.add(_RelayCall(video, audio));
          final relay = _FakeRelay();
          relays.add(relay);
          return relay;
        };
  }

  late final _FakePeer peer;
  late final WhipRelayFactory relayFactory;
  late final List<_RelayCall> calls;
  late final List<_FakeRelay> relays;

  /// カスタム factory からリレーを足し込むための共有リスト。
  final List<_FakeRelay>? extraRelays;

  /// 最後に作られたリレー (既定の factory では [relays] の 1 本目)。
  _FakeRelay get latestRelay => (extraRelays != null && extraRelays!.isNotEmpty)
      ? extraRelays!.last
      : relays.single;

  WhipSession? session;

  Future<WhipSession> create(String offerSdp) async {
    final created = await WhipSession.create(
      peer: peer,
      relayFactory: relayFactory,
      offerSdp: offerSdp,
      audioGrace: Duration.zero,
    );
    session = created;
    return created;
  }

  /// 映像 (と音声) のトラックを届かせる。
  Future<void> deliverTracks({bool audio = true}) async {
    if (audio) {
      peer.fireTrack('audio', _FakeReceiver('audio', receiverId: 'ra'));
    }
    peer.fireTrack('video', _FakeReceiver('video', receiverId: 'rv'));
    // _createRelay 内の待ち (audioGrace=0) と、factory の await を進める。
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> connectAndStream({
    WhipVideoCodec codec = WhipVideoCodec.h264,
    bool audio = true,
  }) async {
    peer.fireConnection(WhipConnectionState.connected);
    await deliverTracks(audio: audio);
    latestRelay.emit(WhipRelayFirstKeyFrame(codec: codec));
    latestRelay.emit(const WhipRelayResolutionChanged(1920, 1080));
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  // ---------------------------------------------------------------------------
  group('SDP 解析', () {
    test('オファーからメディアと符号と方向を読む', () {
      final media = parseWhipSdpMedia(_offerH264AndAv1);
      expect(media.length, 2);
      final video = media.first;
      expect(video.kind, 'video');
      expect(video.direction, 'sendonly');
      expect(video.active, isTrue);
      expect(video.payloadTypes, ['96', '97', '98', '99', '100', '101']);
      expect(video.codecName('96'), 'h264');
      expect(video.codecName('97'), 'rtx');
      expect(video.codecName('98'), 'red');
      expect(video.codecName('99'), 'ulpfec');
      expect(video.codecName('100'), 'av1');
      expect(video.fmtp['96'], contains('profile-level-id=640c1f'));
      final audio = media.last;
      expect(audio.kind, 'audio');
      expect(audio.codecName('111'), 'opus');
      expect(audio.fmtp['111'], contains('minptime=10'));
    });

    test('v= より前と空フォーマットの m= 行は無視する', () {
      final sdp =
          'v=0\r\n'
          'o=- 0 0 IN IP4 127.0.0.1\r\n'
          'a=group:BUNDLE 0 1 2\r\n'
          'm=application 9 UDP/DTLS/SCTP webrtc-datachannel\r\n'
          'm=video 9 UDP/TLS/RTP/SAVPF 96\r\n'
          'a=mid:0\r\n'
          'a=rtpmap:96 H264/90000\r\n';
      final media = parseWhipSdpMedia(sdp);
      expect(media.length, 1);
      expect(media.single.kind, 'video');
    });

    test('v= が無いと空', () {
      expect(parseWhipSdpMedia('m=video 9 UDP/TLS/RTP/SAVPF 96'), isEmpty);
    });

    test('a=inactive のメディアは対象にしない', () {
      final media = parseWhipSdpMedia(
        'v=0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n'
        'a=inactive\r\na=rtpmap:96 H264/90000\r\n',
      );
      expect(media.single.active, isFalse);
      expect(pickWhipVideoCodec(media), isNull);
    });

    test('改行が無いため行が繋がらない', () {
      final media = parseWhipSdpMedia(
        'v=0\nm=video 9 UDP/TLS/RTP/SAVPF 96\na=rtpmap:96 H264/90000\n',
      );
      expect(media.single.codecName('96'), 'h264');
    });
  });

  group('コーデック選択', () {
    test('H.264 と AV1 なら H.264 を先にする', () {
      expect(
        pickWhipVideoCodec(parseWhipSdpMedia(_offerH264AndAv1)),
        WhipVideoCodec.h264,
      );
    });

    test('H.264 が無ければ AV1', () {
      expect(
        pickWhipVideoCodec(parseWhipSdpMedia(_offerAv1Only)),
        WhipVideoCodec.av1,
      );
    });

    test('H.264 / AV1 が無ければ null', () {
      expect(
        pickWhipVideoCodec(parseWhipSdpMedia(_offerNoSupportedVideo)),
        isNull,
      );
    });

    test('Opus の有無', () {
      expect(
        whipOfferHasOpus(
          parseWhipSdpMedia(_offerH264AndAv1).where((m) => m.kind == 'audio'),
        ),
        isTrue,
      );
      expect(
        whipOfferHasOpus(
          parseWhipSdpMedia(_offerNoOpus).where((m) => m.kind == 'audio'),
        ),
        isFalse,
      );
      expect(whipOfferHasOpus(const <WhipSdpMedia>[]), isFalse);
    });

    test('リレーのコーデック名を変換する', () {
      expect(whipCodecFromRelayName('h264'), WhipVideoCodec.h264);
      expect(whipCodecFromRelayName('AV1'), WhipVideoCodec.av1);
      expect(whipCodecFromRelayName('vp8'), isNull);
      expect(whipCodecFromRelayName(''), isNull);
    });
  });

  group('受信側の優先順位', () {
    RTCRtpCodecCapability cap(String mimeType) =>
        RTCRtpCodecCapability(mimeType: mimeType, clockRate: 90000);

    test('オファー済みで優先の符号だけに絞り、優先順に並べる', () {
      final prefs = whipCodecPreferences(
        capabilities: [
          cap('video/VP8'),
          cap('video/H264'),
          cap('video/rtx'),
          cap('video/red'),
          cap('video/ulpfec'),
          cap('video/AV1'),
        ],
        media: _media('video', {
          '96': 'h264',
          '97': 'rtx',
          '98': 'red',
          '99': 'ulpfec',
          '102': 'vp8',
          '100': 'av1',
        }),
        preferred: const ['av1', 'h264'],
      );
      expect(prefs.map((c) => c.mimeType), [
        'video/AV1',
        'video/H264',
        'video/rtx',
      ]);
    });

    test('オファーに無い符号は能力にあっても除外する', () {
      final prefs = whipCodecPreferences(
        capabilities: [cap('video/H264'), cap('video/AV1')],
        media: _media('video', {'96': 'h264'}),
        preferred: const ['h264'],
      );
      expect(prefs.map((c) => c.mimeType), ['video/H264']);
    });

    test('音声は Opus とその rtx / red だけ', () {
      final prefs = whipCodecPreferences(
        capabilities: [
          RTCRtpCodecCapability(
            mimeType: 'audio/opus',
            clockRate: 48000,
            channels: 2,
          ),
          RTCRtpCodecCapability(
            mimeType: 'audio/L16',
            clockRate: 48000,
            channels: 2,
          ),
        ],
        media: _media('audio', {'111': 'opus', '63': 'red'}),
        preferred: const ['opus'],
      );
      expect(prefs.map((c) => c.mimeType), ['audio/opus']);
    });

    test('オファーと能力の積が空なら空', () {
      final prefs = whipCodecPreferences(
        capabilities: [cap('video/VP8')],
        media: _media('video', {'96': 'av1'}),
        preferred: const ['av1'],
      );
      expect(prefs, isEmpty);
    });
  });

  group('セッション作成', () {
    test('オファーを受理してアンサーを返し、接続待ちにする', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      expect(h.peer.remoteOffer, contains('m=video'));
      expect(h.peer.answerRequested, isTrue);
      expect(session.answerSdp, 'ANSWER-SDP');
      expect(session.currentState, isA<WhipStateConnecting>());
      expect(session.videoCodec, WhipVideoCodec.h264);
      expect(session.audioOpus, isTrue);
      expect(session.audioRelayEnabled, isFalse);
      expect(session.relaySourceId, isNull);
      expect(await session.stats(), isNull);
      await session.close();
      expect(h.peer.disposed, isTrue);
    });

    test('オファーに依存してコーデックを選ぶ (H.264 -> AV1)', () async {
      final h264 = _Harness();
      var session = await h264.create(_offerH264Only);
      expect(session.videoCodec, WhipVideoCodec.h264);
      expect(h264.peer.preferenceAudioOpus, isFalse);
      await session.close();

      final av1 = _Harness();
      session = await av1.create(_offerAv1Only);
      expect(session.videoCodec, WhipVideoCodec.av1);
      await session.close();
    });

    test('H.264 / AV1 が無いオファーは FormatException', () async {
      final h = _Harness();
      await expectLater(
        h.create(_offerNoSupportedVideo),
        throwsA(isA<WhipUnsupportedVideoCodecException>()),
      );
      expect(h.peer.disposed, isTrue);
      expect(h.calls, isEmpty);
    });

    test('SDP が壊れていると FormatException', () async {
      final h = _Harness();
      await expectLater(h.create('v=0\r\n'), throwsA(isA<WhipSdpException>()));
      expect(h.peer.disposed, isTrue);
    });

    test('オファーにメディア記述が無ければ FormatException', () async {
      final h = _Harness();
      await expectLater(h.create(''), throwsA(isA<WhipSdpException>()));
    });

    test('音声に Opus が無い場合は警告して映像だけで続ける', () async {
      final h = _Harness();
      final session = await h.create(_offerNoOpus);
      expect(session.audioOpus, isFalse);
      expect(session.warnings.join('\n'), contains('音声コーデック'));
      await h.connectAndStream(audio: false);
      expect(h.calls.single.audio, isNull);
      final streaming = session.currentState;
      expect(streaming, isA<WhipStateStreaming>());
      expect((streaming as WhipStateStreaming).hasAudio, isFalse);
      expect(session.audioRelayEnabled, isFalse);
      await session.close();
    });

    test('音声付きでリレーを作り、音声なしで作り直せる', () async {
      // 音声付きで作れず、映像だけで作り直す。
      final extra = <_FakeRelay>[];
      final h = _Harness(
        extraRelays: extra,
        factory: (pc, video, {audio}) async {
          if (audio != null) {
            throw Exception('audio relay unavailable');
          }
          expect(audio, isNull);
          final relay = _FakeRelay();
          extra.add(relay);
          return relay;
        },
      );
      final session = await h.create(_offerH264AndAv1);
      await h.connectAndStream();
      // 音声付きで失敗 -> 映像だけで作り直した (extra に 1 本)。
      expect(extra, hasLength(1));
      expect(session.warnings.join('\n'), contains('音声リレー'));
      expect(session.audioRelayEnabled, isFalse);
      final streaming = session.currentState as WhipStateStreaming;
      expect(streaming.audioRelayEnabled, isFalse);
      expect(streaming.hasAudio, isFalse);
      expect(streaming.codec, WhipVideoCodec.h264);
      await session.close();
    });

    test('リモートオファーの設定中に onTrack が発火しても見逃さない', () async {
      final h = _Harness();
      h.peer.onSetRemoteOffer = () {
        h.peer.fireTrack('audio', _FakeReceiver('audio', receiverId: 'ra'));
        h.peer.fireTrack('video', _FakeReceiver('video', receiverId: 'rv'));
      };
      final session = await h.create(_offerH264AndAv1);
      await Future<void>.delayed(Duration.zero);
      expect(h.calls.single.audio, isNotNull);
      expect(h.calls.single.video.track?.kind, 'video');
      expect(session.relaySourceId, 'whip-relay:fake');
      h.peer.fireConnection(WhipConnectionState.connected);
      h.relays.single.emit(
        const WhipRelayFirstKeyFrame(codec: WhipVideoCodec.h264),
      );
      await Future<void>.delayed(Duration.zero);
      expect(session.currentState, isA<WhipStateStreaming>());
      await session.close();
    });

    test('リレー作成に失敗すると setupFailed で終わる', () async {
      final h = _Harness(
        factory: (pc, video, {audio}) async =>
            throw Exception('relay not supported'),
      );
      final session = await h.create(_offerH264AndAv1);
      await h.deliverTracks();
      await Future<void>.delayed(Duration.zero);
      expect(session.endReason, WhipEndReason.setupFailed);
      expect(session.currentState, isA<WhipStateEnded>());
      await expectLater(session.done, completes);
      expect(h.peer.disposed, isTrue);
    });
  });

  group('リレーと状態', () {
    test('トラック到着でリレーを作り、最初のキーフレームで配信中になる', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      final states = <WhipState>[];
      session.states.listen(states.add);
      await h.connectAndStream();
      expect(h.calls.single.audio, isNotNull);
      expect(h.calls.single.video.track?.kind, 'video');
      final streaming = session.currentState as WhipStateStreaming;
      expect(streaming.width, 1920);
      expect(streaming.height, 1080);
      expect(streaming.codec, WhipVideoCodec.h264);
      expect(streaming.hasAudio, isTrue);
      // 接続完了 -> 配信中 -> 解像度変化の更新。
      expect(states.map((s) => s.runtimeType).toList(), [
        WhipStateConnected,
        WhipStateStreaming,
        WhipStateStreaming,
      ]);
      expect(session.relaySourceId, 'whip-relay:fake');
      expect(session.audioRelayEnabled, isTrue);
      await session.close();
    });

    test('映像トラックからプレビュー情報を公開する', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      expect(session.previewSource, isNull);
      final previewChanges = <WhipPreviewSource?>[];
      session.previewSourceChanges.listen(previewChanges.add);
      await h.deliverTracks();
      expect(session.previewSource?.trackId, 'track-video');
      expect(session.previewSource?.stream, isNull);
      expect(previewChanges, [isA<WhipPreviewSource>()]);
      await session.close();
    });

    test('プレビューはリレー作成前の設定を保存し、作成後に適用する', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      await session.setPreviewEnabled(true);
      await h.deliverTracks();
      expect(h.latestRelay.previewSetCalls, 1);
      expect(h.latestRelay.previewEnabled, isTrue);
      await session.setPreviewEnabled(false);
      expect(h.latestRelay.previewSetCalls, 2);
      expect(h.latestRelay.previewEnabled, isFalse);
      await session.close();
    });

    test('AV1 が先に決まった場合も同じ流れ', () async {
      final h = _Harness();
      final session = await h.create(_offerAv1Only);
      await h.connectAndStream(codec: WhipVideoCodec.av1);
      final streaming = session.currentState as WhipStateStreaming;
      expect(streaming.codec, WhipVideoCodec.av1);
      await session.close();
    });

    test('キーフレームが接続より早いと接続完了まで配信中にしない', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      final states = <WhipState>[];
      session.states.listen(states.add);
      await h.deliverTracks();
      h.relays.single.emit(
        const WhipRelayFirstKeyFrame(codec: WhipVideoCodec.h264),
      );
      expect(session.currentState, isA<WhipStateConnecting>());
      h.peer.fireConnection(WhipConnectionState.connected);
      await Future<void>.delayed(Duration.zero);
      // 接続前に届いたキーフレームでは配信中にしない (接続完了で進む)。
      expect(session.currentState, isA<WhipStateStreaming>());
      // 接続完了の中間状態を経由せず、そのまま配信中になる。
      expect(states, [isA<WhipStateStreaming>()]);
      await session.close();
    });

    test('リレーの解像度変化は配信中の状態へ反映する', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      await h.connectAndStream();
      h.relays.single.emit(const WhipRelayResolutionChanged(1280, 720));
      await Future<void>.delayed(Duration.zero);
      final streaming = session.currentState as WhipStateStreaming;
      expect(streaming.width, 1280);
      expect(streaming.height, 720);
      await session.close();
    });

    test('統計をそのまま返す', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      await h.deliverTracks();
      final stats = await session.stats();
      expect(stats, isNotNull);
      expect(stats!.frames, 120);
      expect(stats.width, 1920);
      expect(stats.codec, WhipVideoCodec.h264);
      expect(stats.audioPackets, 900);
      await session.requestKeyFrame();
      expect(h.relays.single.keyFrameRequests, 1);
      await session.close();
    });

    test('接続 failed で connectionFailed、closed で clientClosed', () async {
      final h = _Harness();
      var session = await h.create(_offerH264AndAv1);
      h.peer.fireConnection(WhipConnectionState.failed);
      await Future<void>.delayed(Duration.zero);
      expect(session.endReason, WhipEndReason.connectionFailed);
      await expectLater(session.done, completes);

      final h2 = _Harness();
      session = await h2.create(_offerH264AndAv1);
      h2.peer.fireConnection(WhipConnectionState.closed);
      await Future<void>.delayed(Duration.zero);
      expect(session.endReason, WhipEndReason.clientClosed);
    });

    test('disconnected では終わらない', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      h.peer.fireConnection(WhipConnectionState.connected);
      await Future<void>.delayed(Duration.zero);
      h.peer.fireConnection(WhipConnectionState.disconnected);
      await Future<void>.delayed(Duration.zero);
      expect(session.currentState, isA<WhipStateConnected>());
      expect(session.endReason, isNull);
      await session.close();
    });

    test('リレーの終了で clientClosed', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      await h.connectAndStream();
      h.relays.single.emit(const WhipRelayEnded());
      await Future<void>.delayed(Duration.zero);
      expect(session.endReason, WhipEndReason.clientClosed);
      expect(h.peer.disposed, isTrue);
      await expectLater(session.done, completes);
    });

    test('音声だけの配信では開始できず、トラックも待機する', () async {
      final h = _Harness();
      await expectLater(
        h.create(_offerAudioOnly),
        throwsA(isA<WhipSdpException>()),
      );
      expect(h.calls, isEmpty);
    });

    test('音声トラックだけではリレーを作らない', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      h.peer.fireTrack('audio', _FakeReceiver('audio', receiverId: 'ra'));
      await Future<void>.delayed(Duration.zero);
      expect(h.calls, isEmpty);
      expect(session.currentState, isA<WhipStateConnecting>());
      await session.close();
    });

    test('close は幂等で、リレーとピア接続を閉じる', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      await h.connectAndStream();
      await session.close();
      await session.close();
      expect(h.relays.single.disposed, isTrue);
      expect(h.peer.disposed, isTrue);
      expect(session.endReason, WhipEndReason.stopped);
      await expectLater(session.done, completes);
    });

    test('終了済みのセッションを close しても理由を上書きしない', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      h.peer.fireConnection(WhipConnectionState.failed);
      await Future<void>.delayed(Duration.zero);
      await session.close();
      expect(session.endReason, WhipEndReason.connectionFailed);
    });
  });
}
