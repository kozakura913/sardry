// 画面共有のキャプチャ・配信オプション構築。
//
// `broadcast_settings.dart` の設定値（解像度・フレームレート・ビットレート・
// コーデック・音声・カーソル）から LiveKit 向けのオプションを組み立てる。
// `broadcast_settings.dart` からは export しない（循環を避けるため利用側で import する）。

import 'package:livekit_client/livekit_client.dart' as lk;

import 'broadcast_settings.dart';
import 'whip/whip_models.dart';

/// [lk.ScreenShareCaptureOptions] に画面共有独自の制約（解像度上限・カーソル）を足したもの。
///
/// 親クラスは `sourceId` を `deviceId` として保持し、`toMediaConstraintsMap()` で
/// desktop 向けの制約を組み立てる。ここでは flutter-webrtc のネイティブ実装が
/// 実際に解釈する `mandatory.maxWidth` / `mandatory.maxHeight` と `cursor` を追加する。
class MvScreenShareCaptureOptions extends lk.ScreenShareCaptureOptions {
  const MvScreenShareCaptureOptions({
    super.sourceId,
    super.maxFrameRate,
    super.params = lk.VideoParametersPresets.screenShareH1080FPS30,
    super.captureScreenAudio,
    super.useiOSBroadcastExtension,
    super.preferCurrentTab,
    super.selfBrowserSurface,
    this.maxWidth,
    this.maxHeight,
    this.showCursor = true,
  });

  /// 送信解像度の上限（幅）。null なら制限なし。
  final int? maxWidth;

  /// 送信解像度の上限（高さ）。null なら制限なし。
  final int? maxHeight;

  /// キャプチャにマウスカーソルを含めるか。
  final bool showCursor;

  /// キャプチャ元の ID。親クラスの [deviceId] と同じ。
  String? get sourceId => deviceId;

  @override
  Map<String, dynamic> toMediaConstraintsMap() {
    final map = super.toMediaConstraintsMap();

    // 親実装は desktop のときだけ deviceId を設定する。画面共有は desktop 専用なので
    // ここでも同じ形（exact 指定）で明示する。
    if (deviceId != null) {
      map['deviceId'] = {'exact': deviceId};
    }

    // カーソル表示は Helper.setScreenCaptureCursor だとプロセス全体に効いてしまうため、
    // キャプチャ単位の制約として渡す（ネイティブが "always" / "never" を解釈する）。
    map['cursor'] = showCursor ? 'always' : 'never';

    // 親の mandatory を残しつつ、フレームレートと解像度上限だけを整える。
    final mandatory = <String, dynamic>{};
    final parentMandatory = map['mandatory'];
    if (parentMandatory is Map) {
      mandatory.addAll(parentMandatory.cast<String, dynamic>());
    }
    // 親は maxFrameRate が null でも frameRate: null を入れるので一度落とし、
    // 非 null かつ 0 でないときだけ設定し直す。
    mandatory.remove('frameRate');
    final frameRate = maxFrameRate;
    if (frameRate != null && frameRate != 0) {
      mandatory['frameRate'] = frameRate;
    }
    if (maxWidth != null) mandatory['maxWidth'] = maxWidth;
    if (maxHeight != null) mandatory['maxHeight'] = maxHeight;
    if (mandatory.isEmpty) {
      map.remove('mandatory');
    } else {
      map['mandatory'] = mandatory;
    }
    return map;
  }

  /// `LocalVideoTrack.createScreenShareTracksWithAudio` は内部で
  /// `copyWith(captureScreenAudio: true)` する。親の copyWith は親クラスを返して
  /// 解像度上限とカーソル設定を落としてしまうため、ここで上書きして保持する。
  @override
  MvScreenShareCaptureOptions copyWith({
    bool? useiOSBroadcastExtension,
    bool? captureScreenAudio,
    lk.VideoParameters? params,
    String? sourceId,
    double? maxFrameRate,
    bool? preferCurrentTab,
    String? selfBrowserSurface,
    int? maxWidth,
    int? maxHeight,
    bool? showCursor,
  }) => MvScreenShareCaptureOptions(
    sourceId: sourceId ?? deviceId,
    maxFrameRate: maxFrameRate ?? this.maxFrameRate,
    params: params ?? this.params,
    captureScreenAudio: captureScreenAudio ?? this.captureScreenAudio,
    useiOSBroadcastExtension:
        useiOSBroadcastExtension ?? this.useiOSBroadcastExtension,
    preferCurrentTab: preferCurrentTab ?? this.preferCurrentTab,
    selfBrowserSurface: selfBrowserSurface ?? this.selfBrowserSurface,
    maxWidth: maxWidth ?? this.maxWidth,
    maxHeight: maxHeight ?? this.maxHeight,
    showCursor: showCursor ?? this.showCursor,
  );
}

/// 選択した解像度に対応する LiveKit の [lk.VideoParameters] を返す。
///
/// 実際のビットレートとフレームレートは [buildScreenSharePublishOptions] の
/// `screenShareEncoding` で上書きするため、ここではキャプチャの寸法を決める
/// プリセットとしてだけ使う。
lk.VideoParameters _screenShareVideoParameters(
  ScreenShareResolution resolution,
) => switch (resolution) {
  // 元の解像度でもキャプチャ側の初期値は 1080p プリセットにしておく。
  // ネイティブのキャプチャはモニターの実解像度で動き、上限制約も付けない。
  ScreenShareResolution.source || ScreenShareResolution.p1080 =>
    lk.VideoParametersPresets.screenShareH1080FPS30,
  ScreenShareResolution.p480 => const lk.VideoParameters(
    dimensions: lk.VideoDimensions(854, 480),
    encoding: lk.VideoEncoding(maxBitrate: 1500 * 1000, maxFramerate: 30),
  ),
  ScreenShareResolution.p720 => lk.VideoParametersPresets.screenShareH720FPS15,
  ScreenShareResolution.p1440 =>
    lk.VideoParametersPresets.screenShareH1440FPS30,
  ScreenShareResolution.p2160 =>
    lk.VideoParametersPresets.screenShareH2160FPS30,
};

/// エンコード済みリレーのソース ID の接頭辞 (flutter-webrtc 側と共通)。
const String kWhipRelaySourcePrefix = 'whip-relay:';

/// [sourceId] が WHIP のエンコード済みリレーのソース ID かどうか。
bool isWhipRelaySourceId(String sourceId) =>
    sourceId.startsWith(kWhipRelaySourcePrefix);

/// WHIP パススルー配信のビットレート上限 (bps)。
///
/// ビットレートは OBS 側の設定に従うため、アプリからは制御しない。ここには
/// 現実的な OBS の出力を大きく上回る値を置くだけでよい。
///
/// `RtpEncodingParameters.maxBitrate` を未指定にすると、libwebrtc は
/// 960x540 を超える映像で既定の 2500 kbps を適用する
/// (`EncoderStreamFactory::CreateDefaultVideoStreams`)。そのため「指定しない」
/// ことは無制限を意味しない。
///
/// 一方、livekit_client 2.15.0 は画面共有だけ 1 Mbps のスタートビットレート
/// 上限を免除し、初回オファーの SDP に `x-google-start-bitrate` として
/// maxBitrate の 90% を書き込む。100 Mbps では 90,000 kbps になり初期の
/// 帯域推定を過大にするため、一般的な OBS の出力をカバーしつつ
/// `kMaxScreenShareBitrateKbps` (20 Mbps) を上回る 30 Mbps に抑える。
const int kWhipPassthroughMaxBitrate = 30 * 1000 * 1000;

/// WHIP パススルー配信に使うフレームレートの上限。
///
/// `VideoEncoding.maxFramerate` は必須で、パススルーではフレームレートを
/// 制御しない。OBS 側が出す値を常に上回る大きな値を置き、フレームを
/// 落とさないようにするだけでよい。
const int kWhipPassthroughMaxFramerate = 240;

/// WHIP パススルー配信で AV1 に求める scalabilityMode。
///
/// livekit_client は AV1 の画面共有で常に `L1T3` を指定するが、パススルー
/// エンコーダーは空間レイヤーと時間レイヤーをそれぞれ 1 つずつしか転送できない。
/// Linux x64 では libwebrtc がフォークの `QueryCodecSupport` のスケーラビリティ
/// 情報 (L1T1 のみ広告) を読み取り、`L1T3` を `L1T1` へ自動補正するため、
/// アプリ側での補正は不要。Windows x64 ではデリゲートの libaom が `L1T3` を
/// 広告するため補正が実行されず、設定がそのままエンコーダーへ届く。フォークの
/// アーティファクト m150.7871.09-p19 以降はエンコーダーがこれを受け付けて
/// L1T1 としてリレーする。それより古いピンでは Windows の AV1 共有は
/// エンコーダー初期化に失敗し、全フレームが未送信になる
/// (`obs_whip_win_av1_svc_patches/` を参照)。
const String kWhipPassthroughScalabilityMode = 'L1T1';

/// [BroadcastSettings] から画面共有のキャプチャオプションを組み立てる。
///
/// [whipAudio] は WHIP のリレーソースを使うときに音声を付けるかどうか。
/// リレー由来のソースはキャプチャではなく転送なので、解像度上限・カーソル・
/// フレームレートは付けられない (ネイティブ側でも無視される)。
MvScreenShareCaptureOptions buildScreenShareCaptureOptions(
  BroadcastSettings settings, {
  required String sourceId,
  bool whipAudio = false,
}) {
  if (isWhipRelaySourceId(sourceId)) {
    return MvScreenShareCaptureOptions(
      sourceId: sourceId,
      params: lk.VideoParametersPresets.screenShareH1080FPS30,
      captureScreenAudio: whipAudio,
      // 解像度上限はつけない (リレーはスケールできない)。
      showCursor: false,
    );
  }
  final resolution = settings.screenShareResolution;
  return MvScreenShareCaptureOptions(
    sourceId: sourceId,
    maxFrameRate: clampScreenShareFps(settings.screenShareFps).toDouble(),
    params: _screenShareVideoParameters(resolution),
    captureScreenAudio: settings.screenShareAudioEnabled,
    maxWidth: resolution.maxWidth,
    maxHeight: resolution.maxHeight,
    showCursor: settings.screenShareShowCursor,
  );
}

/// [BroadcastSettings] から画面共有の配信オプションを組み立てる。
///
/// 画面共有は解像度を優先し、帯域が詰まっても解像度を落としすぎないよう
/// `maintainResolution` を指定する。シムキャストは使わない（1 本の高画質配信）。
///
/// LiveKit の backup codec は無効にする。VP8 以外では既定で有効になり、再生できない
/// 視聴者がいると VP8 も並行してエンコードする（エンコーダーが 2 つ動く）ため。
/// サーバーが受け付けないコーデックは livekit_client が自動で受け付けるものに切り替える。
///
/// [codec] を渡すと WHIP のパススルー配信として組み立てる。ネゴシエートされた
/// コーデックをそのまま指定し、バックアップコーデックを off、ビットレートと
/// フレームレートは OBS の出力に任せるため実質無制限の値を置く。
/// サイマルキャストと `maintainResolution` は通常の共有と同じ。
lk.VideoPublishOptions buildScreenSharePublishOptions(
  BroadcastSettings settings, {
  WhipVideoCodec? codec,
}) {
  if (codec != null) {
    return lk.VideoPublishOptions(
      simulcast: false,
      videoCodec: codec.name,
      backupVideoCodec: const lk.BackupVideoCodec(enabled: false),
      screenShareEncoding: const lk.VideoEncoding(
        maxBitrate: kWhipPassthroughMaxBitrate,
        maxFramerate: kWhipPassthroughMaxFramerate,
      ),
      degradationPreference: lk.DegradationPreference.maintainResolution,
    );
  }
  return lk.VideoPublishOptions(
    simulcast: false,
    videoCodec: settings.screenShareCodec.name,
    backupVideoCodec: const lk.BackupVideoCodec(enabled: false),
    screenShareEncoding: lk.VideoEncoding(
      maxBitrate:
          clampScreenShareBitrateKbps(settings.screenShareBitrateKbps) * 1000,
      maxFramerate: clampScreenShareFps(settings.screenShareFps),
    ),
    degradationPreference: lk.DegradationPreference.maintainResolution,
  );
}
