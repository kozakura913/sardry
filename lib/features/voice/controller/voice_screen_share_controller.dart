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
}

/// WHIP パススルー配信で、実際にネゴシエートされたコーデックを求める。
///
/// サーバーが配信コーデックを書き換えた場合（`enabledPublishCodecs` の
/// フォールバック）、パススルーが黙って壊れるため検知してエラーにする。
/// ネゴシエーション前などでコーデックが読めない場合は null（検証しない）。
@visibleForTesting
String? whipNegotiatedCodecMismatch(
  rtc.RTCRtpParameters? params,
  WhipVideoCodec codec,
) {
  final codecs = params?.codecs;
  if (codecs == null || codecs.isEmpty) return null;
  final names = <String>{};
  for (final c in codecs) {
    final name = (c.name ?? '').toLowerCase();
    // rtx は再送拡張で本体コーデックではない。
    if (name.isEmpty || name == 'rtx') continue;
    names.add(name);
  }
  if (names.isEmpty) return null;
  if (names.contains(codec.name)) return null;
  return names.join(', ');
}

/// AV1 の publish 直後に `scalabilityMode` を L1T1 へ補正する。
///
/// livekit_client は AV1 の画面共有で常に L1T3 を指定するが、パススルー
/// エンコーダーは L1T1 以外を拒否する。`setParameters` が失敗・拒否された
/// 場合はログに残すだけ（実機での確認材料）。
@visibleForTesting
Future<void> fixWhipAv1ScalabilityMode(rtc.RTCRtpSender? sender) async {
  if (sender == null) return;
  try {
    final params = sender.parameters;
    final encodings = params.encodings;
    if (encodings == null || encodings.isEmpty) return;
    var changed = false;
    for (final encoding in encodings) {
      if (encoding.scalabilityMode != kWhipPassthroughScalabilityMode) {
        encoding.scalabilityMode = kWhipPassthroughScalabilityMode;
        changed = true;
      }
    }
    if (!changed) return;
    final ok = await sender.setParameters(params);
    if (!ok) {
      // 失敗後に sender を読み直し、「変更が届いていない」のか
      // 「ネイティブの校验に拒否された」のかを切り分ける材料にする。
      // 拒否理由そのものは libwebrtc のログ (SARDRY_WEBRTC_LOG=info)。
      var observed = '不明';
      try {
        observed =
            sender.parameters.encodings
                ?.map((e) => e.scalabilityMode ?? 'none')
                .join(', ') ??
            observed;
      } on Object catch (_) {}
      log('voice').warning(
        'WHIP AV1 の scalabilityMode を '
        '$kWhipPassthroughScalabilityMode に変更できませんでした。'
        'sender は現在 $observed を報告しています。ネイティブ側の拒否理由を'
        '見るには SARDRY_WEBRTC_LOG=info を設定して起動してください',
      );
    } else {
      log('voice').info(
        'WHIP AV1 の画面共有 sender の scalabilityMode を '
        '$kWhipPassthroughScalabilityMode に設定しました',
      );
    }
  } on Object catch (e) {
    log('voice').warning('WHIP AV1 の scalabilityMode の補正に失敗しました', e);
  }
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
/// サムネイルは全ソース分を並列で要求し、失敗したソースは thumbnail を null にして
/// 一覧から落とさない（一部のウィンドウだけ取得できない環境がある）。
Future<List<VoiceScreenShareSource>> _defaultDesktopSourcesFetcher() async {
  if (kIsWeb || !(Platform.isLinux || Platform.isWindows)) return const [];
  final sources = await rtc.desktopCapturer.getSources(
    types: desktopCaptureSourceTypes(),
  );
  return Future.wait([
    for (final source in sources)
      () async {
        Uint8List? thumbnail;
        try {
          thumbnail = await rtc.desktopCapturer.getThumbnail(source);
        } on Object catch (e) {
          log('voice').fine('画面共有ソースのサムネイル取得に失敗しました: ${source.id}', e);
        }
        return VoiceScreenShareSource(
          id: source.id,
          name: source.name,
          isWindow: source.type == rtc.SourceType.Window,
          thumbnail: thumbnail,
        );
      }(),
  ]);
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
  /// [start] と同じ。配信コーデックがサーバー側で書き換えられた場合は
  /// [VoiceScreenShareErrorCode.codecUnsupported] を投げる。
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
      whipCodec: source.codec,
      whipAudio: source.hasAudio,
    );
  }

  Future<void> _startScreenShare({
    required String sourceId,
    String? sourceName,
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
    // WHIP パススルー: 実際にネゴシエートされたコーデックが要求と一致するかを
    // 確認し、AV1 なら scalabilityMode を L1T1 へ補正する。サーバーが配信コーデックを
    // 書き換えていた場合はパススルーが壊れるため、公開を取り消してエラーにする。
    if (whipCodec != null) {
      final mismatch = whipNegotiatedCodecMismatch(
        video.sender?.parameters,
        whipCodec,
      );
      if (mismatch != null) {
        log('voice').warning(
          'WHIP の配信コーデックがサーバー側で書き換えられました '
          '(要求: ${whipCodec.name}, 実際の候補: $mismatch)',
        );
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
        throw VoiceScreenShareException(
          VoiceScreenShareErrorCode.codecUnsupported,
          mismatch,
        );
      }
      if (whipCodec == WhipVideoCodec.av1) {
        await fixWhipAv1ScalabilityMode(video.sender);
      }
    }
    _track = video;
    _publication = publication;
    _audioTrack = activeAudioTrack;
    _audioPublication = audioPublication;
    _sourceName = sourceName;
    _whipCodec = whipCodec;
    final localId = _localStreamId();
    if (localId != null) _onLocalStreamStarted(localId);
    // E2EE ルームでは自分の鍵インデックスを画面共有の送信側にも適用する。
    if (_isE2ee()) await _applyOwnKeyIndex();
    _onRebuildParticipants();
  }

  Future<void> _stopScreenShare() async {
    final gen = _generation();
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
    final video = _track;
    final audio = _audioTrack;
    _track = null;
    _publication = null;
    _audioTrack = null;
    _audioPublication = null;
    _sourceName = null;
    _whipCodec = null;
    return (video: video, audio: audio);
  }
}
