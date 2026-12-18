// 配信設定のモデルと永続化。
//
// カメラ配信の有効な向き・初期向きと、画面共有の解像度・フレームレート・
// ビットレートなどを保持する。画面共有のキャプチャ／配信オプションの構築も
// ここに置き、UI から切り離した純粋な Dart として保つ。

import 'dart:convert';

import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:meta/meta.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging.dart';
import 'voice_models.dart';
import 'whip/whip_models.dart';

/// 画面共有の解像度。
///
/// [source] はキャプチャ元の解像度をそのまま使い、制限をかけない。
/// UI 向けのラベルは l10n 側で用意するため、ここには文言を持たない。
enum ScreenShareResolution {
  /// 元の解像度（制限なし）。
  source,

  /// 1280x720。
  p720,

  /// 1920x1080。
  p1080,

  /// 2560x1440。
  p1440;

  /// 送信解像度の上限（幅）。[source] は制限なしで null。
  int? get maxWidth => switch (this) {
    ScreenShareResolution.source => null,
    ScreenShareResolution.p720 => 1280,
    ScreenShareResolution.p1080 => 1920,
    ScreenShareResolution.p1440 => 2560,
  };

  /// 送信解像度の上限（高さ）。[source] は制限なしで null。
  int? get maxHeight => switch (this) {
    ScreenShareResolution.source => null,
    ScreenShareResolution.p720 => 720,
    ScreenShareResolution.p1080 => 1080,
    ScreenShareResolution.p1440 => 1440,
  };
}

/// 画面共有のフレームレートの最小値。
const int kMinScreenShareFps = 5;

/// 画面共有のフレームレートの既定値。
const int kDefaultScreenShareFps = 30;

/// 画面共有のフレームレートの最大値。
const int kMaxScreenShareFps = 60;

/// 画面共有のビットレートの最小値（kbps）。
const int kMinScreenShareBitrateKbps = 500;

/// 画面共有のビットレートの既定値（kbps）。
const int kDefaultScreenShareBitrateKbps = 3000;

/// 画面共有のビットレートの最大値（kbps）。
const int kMaxScreenShareBitrateKbps = 15000;

/// 画面共有のフレームレートを許容範囲（5〜60 fps）に丸める。
int clampScreenShareFps(int fps) =>
    fps.clamp(kMinScreenShareFps, kMaxScreenShareFps).toInt();

/// 画面共有のビットレートを許容範囲（500〜15000 kbps）に丸める。
int clampScreenShareBitrateKbps(int kbps) =>
    kbps.clamp(kMinScreenShareBitrateKbps, kMaxScreenShareBitrateKbps).toInt();

@immutable
class BroadcastSettings {
  const BroadcastSettings({
    this.backCameraEnabled = true,
    this.frontCameraEnabled = true,
    this.defaultCameraFacing = VoiceCameraFacing.back,
    this.screenShareResolution = ScreenShareResolution.p1080,
    this.screenShareFps = kDefaultScreenShareFps,
    this.screenShareBitrateKbps = kDefaultScreenShareBitrateKbps,
    this.screenShareAudioEnabled = false,
    this.screenShareShowCursor = true,
  });

  /// リアカメラ（背面カメラ）での配信を許可するか。
  final bool backCameraEnabled;

  /// フロントカメラ（前面カメラ）での配信を許可するか。
  final bool frontCameraEnabled;

  /// カメラ配信開始時の初期カメラ向き。
  final VoiceCameraFacing defaultCameraFacing;

  /// 画面共有の送信解像度。
  final ScreenShareResolution screenShareResolution;

  /// 画面共有のフレームレート（5〜60 fps）。
  final int screenShareFps;

  /// 画面共有のビットレート（500〜15000 kbps）。
  final int screenShareBitrateKbps;

  /// 画面共有でシステム音声（ループバック）も送信するか。
  final bool screenShareAudioEnabled;

  /// 画面共有にマウスカーソルを含めるか。
  final bool screenShareShowCursor;

  /// [facing] のカメラが設定で有効になっているか。
  bool isCameraFacingEnabled(VoiceCameraFacing facing) => switch (facing) {
    VoiceCameraFacing.back => backCameraEnabled,
    VoiceCameraFacing.front => frontCameraEnabled,
  };

  /// 有効なカメラが 1 つでもあるか。
  bool get anyCameraEnabled => backCameraEnabled || frontCameraEnabled;

  /// 通話中にカメラを切り替えられるか（両方のカメラが有効か）。
  bool get canSwitchCamera => backCameraEnabled && frontCameraEnabled;

  /// 有効なカメラを考慮した実効の初期カメラ向き。両方無効なら null。
  VoiceCameraFacing? get effectiveDefaultCameraFacing {
    if (isCameraFacingEnabled(defaultCameraFacing)) return defaultCameraFacing;
    if (backCameraEnabled) return VoiceCameraFacing.back;
    if (frontCameraEnabled) return VoiceCameraFacing.front;
    return null;
  }

  BroadcastSettings copyWith({
    bool? backCameraEnabled,
    bool? frontCameraEnabled,
    VoiceCameraFacing? defaultCameraFacing,
    ScreenShareResolution? screenShareResolution,
    int? screenShareFps,
    int? screenShareBitrateKbps,
    bool? screenShareAudioEnabled,
    bool? screenShareShowCursor,
  }) {
    final back = backCameraEnabled ?? this.backCameraEnabled;
    final front = frontCameraEnabled ?? this.frontCameraEnabled;
    final facing = _normalizeCameraFacing(
      defaultCameraFacing ?? this.defaultCameraFacing,
      backEnabled: back,
      frontEnabled: front,
    );
    return BroadcastSettings(
      backCameraEnabled: back,
      frontCameraEnabled: front,
      defaultCameraFacing: facing,
      screenShareResolution:
          screenShareResolution ?? this.screenShareResolution,
      screenShareFps: clampScreenShareFps(
        screenShareFps ?? this.screenShareFps,
      ),
      screenShareBitrateKbps: clampScreenShareBitrateKbps(
        screenShareBitrateKbps ?? this.screenShareBitrateKbps,
      ),
      screenShareAudioEnabled:
          screenShareAudioEnabled ?? this.screenShareAudioEnabled,
      screenShareShowCursor:
          screenShareShowCursor ?? this.screenShareShowCursor,
    );
  }

  /// 無効な向きが初期カメラ向きに残らないよう、有効な側へ寄せる。
  ///
  /// 両方無効のときは選択状態を保持する（UI 側で「選択なし」として表示する）。
  static VoiceCameraFacing _normalizeCameraFacing(
    VoiceCameraFacing facing, {
    required bool backEnabled,
    required bool frontEnabled,
  }) {
    if (facing == VoiceCameraFacing.back && !backEnabled) {
      return frontEnabled ? VoiceCameraFacing.front : facing;
    }
    if (facing == VoiceCameraFacing.front && !frontEnabled) {
      return backEnabled ? VoiceCameraFacing.back : facing;
    }
    return facing;
  }

  Map<String, Object?> toJson() => {
    'backCameraEnabled': backCameraEnabled,
    'frontCameraEnabled': frontCameraEnabled,
    'defaultCameraFacing': defaultCameraFacing.name,
    'screenShareResolution': screenShareResolution.name,
    'screenShareFps': screenShareFps,
    'screenShareBitrateKbps': screenShareBitrateKbps,
    'screenShareAudioEnabled': screenShareAudioEnabled,
    'screenShareShowCursor': screenShareShowCursor,
  };

  /// 保存済み JSON から復元する。型が合わないフィールドは例外にせず既定値を使う。
  factory BroadcastSettings.fromJson(Map<String, Object?> json) {
    const d = BroadcastSettings();
    T? field<T>(String key) {
      final v = json[key];
      if (v == null || v is T) return v as T?;
      log('voice').fine('配信設定の $key の型が不正なため既定値を使います: ${v.runtimeType}');
      return null;
    }

    final backCameraEnabled =
        field<bool>('backCameraEnabled') ?? d.backCameraEnabled;
    final frontCameraEnabled =
        field<bool>('frontCameraEnabled') ?? d.frontCameraEnabled;
    final defaultCameraFacing = _normalizeCameraFacing(
      VoiceCameraFacing.values.firstWhere(
        (f) => f.name == json['defaultCameraFacing'],
        orElse: () => d.defaultCameraFacing,
      ),
      backEnabled: backCameraEnabled,
      frontEnabled: frontCameraEnabled,
    );
    return BroadcastSettings(
      backCameraEnabled: backCameraEnabled,
      frontCameraEnabled: frontCameraEnabled,
      defaultCameraFacing: defaultCameraFacing,
      screenShareResolution: ScreenShareResolution.values.firstWhere(
        (r) => r.name == json['screenShareResolution'],
        orElse: () => d.screenShareResolution,
      ),
      // 旧 JSON（画面共有キーなし）や型不正は既定値を使い、範囲外はクランプする。
      screenShareFps: clampScreenShareFps(
        field<int>('screenShareFps') ?? d.screenShareFps,
      ),
      screenShareBitrateKbps: clampScreenShareBitrateKbps(
        field<int>('screenShareBitrateKbps') ?? d.screenShareBitrateKbps,
      ),
      screenShareAudioEnabled:
          field<bool>('screenShareAudioEnabled') ?? d.screenShareAudioEnabled,
      screenShareShowCursor:
          field<bool>('screenShareShowCursor') ?? d.screenShareShowCursor,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BroadcastSettings &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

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
  ScreenShareResolution.p720 => lk.VideoParametersPresets.screenShareH720FPS15,
  ScreenShareResolution.p1440 =>
    lk.VideoParametersPresets.screenShareH1440FPS30,
};

/// エンコード済みリレーのソース ID の接頭辞 (flutter-webrtc 側と共通)。
const String kWhipRelaySourcePrefix = 'whip-relay:';

/// [sourceId] が WHIP のエンコード済みリレーのソース ID かどうか。
bool isWhipRelaySourceId(String sourceId) =>
    sourceId.startsWith(kWhipRelaySourcePrefix);

/// WHIP パススルー配信のビットレート上限 (bps)。
///
/// OBS の出力レートに追従できないため、設定のスライダー上限 (15000 kbps) と
/// 同じ値をそのまま使う。これより低い値を指定すると送信側でフレームが捨てられる。
const int kWhipPassthroughMaxBitrate = kMaxScreenShareBitrateKbps * 1000;

/// WHIP パススルー配信に使うフレームレートの上限。
///
/// `VideoEncoding.maxFramerate` は必須で、パススルーではフレームレートを
/// 制御しない。OBS 側が出す値を常に上回る大きな値を置き、フレームを
/// 落とさないようにするだけでよい。
const int kWhipPassthroughMaxFramerate = 120;

/// WHIP パススルー配信で AV1 に求める scalabilityMode。
///
/// livekit_client は AV1 の画面共有で常に `L1T3` を指定するが、パススルー
/// エンコーダーは単一の空間・時間レイヤーしか転送できないため `L1T1` 以外を
/// 拒否する。publish 直後に [fixWhipAv1ScalabilityMode] で補正する。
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
/// [codec] を渡すと WHIP のパススルー配信として組み立てる。ネゴシエートされた
/// コーデックをそのまま指定し、バックアップコーデックをoff、ビットレートは
/// OBS の出力に追従できるよう上限を大きくし、フレームレートは落とさない値を
/// 置く。サイマルキャストと `maintainResolution` は通常の共有と同じ。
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
    screenShareEncoding: lk.VideoEncoding(
      maxBitrate:
          clampScreenShareBitrateKbps(settings.screenShareBitrateKbps) * 1000,
      maxFramerate: clampScreenShareFps(settings.screenShareFps),
    ),
    degradationPreference: lk.DegradationPreference.maintainResolution,
  );
}

/// [BroadcastSettings] を shared_preferences に保存する。
class BroadcastSettingsStore {
  static const _key = 'broadcast_settings.v1';

  Future<BroadcastSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return const BroadcastSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        log('voice').warning('保存された配信設定が JSON オブジェクトではないため既定値を使います');
        return const BroadcastSettings();
      }
      return BroadcastSettings.fromJson(decoded.cast<String, Object?>());
    } on FormatException catch (e) {
      log('voice').warning('保存された配信設定の JSON が壊れているため既定値を使います', e);
      return const BroadcastSettings();
    }
  }

  Future<void> save(BroadcastSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(settings.toJson()));
  }
}
