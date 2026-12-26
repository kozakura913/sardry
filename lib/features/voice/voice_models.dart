// 音声機能の UI と VoiceController の間でやり取りするモデル。
//
// UI はこのファイルの型だけを見て描画する。LiveKit や MatrixRTC の詳細は
// voice_controller.dart と rtc/ の中に閉じ込める。

import 'dart:typed_data';

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../l10n/generated/app_localizations.dart';

part 'voice_models.freezed.dart';

/// 参加者ごとの再生音量の最小値（0% = 無音）。
const double kMinParticipantVolume = 0.0;

/// 参加者ごとの再生音量の既定値（100% = 等倍）。
const double kDefaultParticipantVolume = 1.0;

/// 参加者ごとの再生音量の最大値（200% = 2倍ゲイン）。
const double kMaxParticipantVolume = 2.0;

/// 参加者ごとの再生音量を許容範囲（0.0〜2.0）に丸める。
double clampParticipantVolume(double volume) => volume.isNaN
    ? kDefaultParticipantVolume
    : volume.clamp(kMinParticipantVolume, kMaxParticipantVolume).toDouble();

/// 参加者・配信の知覚音量（0.0〜2.0、1.0 = 100%）を、WebRTC / RNNoise に渡す
/// リニア振幅倍率（0.0〜2.0）へ変換する。
///
/// 減衰域（0.0〜1.0）は人間の聴覚特性に合わせた 3 乗カーブ（PulseAudio / PipeWire
/// の cubic mapping と同様、50% ≒ -18 dB）を用い、ブースト域（1.0〜2.0）は
/// ネイティブ上限（2.0 倍 = +6 dB）へそのまま線形接続する。
double participantVolumeToLinearGain(double volume) {
  final v = clampParticipantVolume(volume);
  if (v <= kDefaultParticipantVolume) {
    return v * v * v;
  }
  return v;
}

/// LiveKit の ConnectionQuality を UI 用に写したもの。
enum VoiceQuality { unknown, poor, good, excellent }

/// 自分の通話接続の状態。
enum VoiceConnectionStatus {
  /// 通話に参加していない。
  disconnected,

  /// トランスポートの探索・JWT 取得・SFU 接続の途中。
  connecting,

  /// SFU に接続し、メンバーシップを送信済み。
  connected,

  /// 一時的に切断され、LiveKit が再接続を試みている。
  reconnecting,

  /// 接続に失敗した（[VoiceCallState.error] に理由が入る）。
  failed,
}

/// 入力モード（音声検出 or プッシュトゥトーク）。
enum VoiceInputMode { vad, pushToTalk }

/// 通話ルーム参加時の初期ミュート状態。
enum VoiceJoinMuteMode {
  /// ミュートせずに参加する。
  none,

  /// マイクのみミュートして参加する。
  micMuted,

  /// スピーカー（およびマイク）をミュートして参加する。
  speakerMuted,
}

/// ノイズ抑制の方式。
enum NoiseSuppressionMode {
  /// ノイズ抑制なし。
  off,

  /// マイク入力直後に RNNoise（48kHz / 10ms）を適用（Linux 対応）。
  rnnoise,
}

/// マイク入力ゲインの最小値（-24.0 dB）。
const double kMinMicInputGainDb = -24.0;

/// マイク入力ゲインの既定値（0.0 dB = 等倍）。
const double kDefaultMicInputGainDb = 0.0;

/// マイク入力ゲインの最大値（+24.0 dB）。
const double kMaxMicInputGainDb = 24.0;

/// マイク入力ゲイン（dB）を許容範囲（-24.0〜+24.0 dB）に丸める。
double clampMicInputGainDb(double db) => db.isNaN
    ? kDefaultMicInputGainDb
    : db.clamp(kMinMicInputGainDb, kMaxMicInputGainDb).toDouble();

/// 通話の参加者 1 人（1 デバイス）。
///
/// ルーム状態の通話メンバーシップ（未参加でも分かる情報）と、
/// LiveKit の参加者情報（自分も接続しているときだけ分かる情報）を合わせたもの。
@freezed
class VoiceParticipant with _$VoiceParticipant {
  const VoiceParticipant({
    required this.userId,
    required this.deviceId,
    required this.displayName,
    this.avatarUrl,
    this.isLocal = false,
    this.isSpeaking = false,
    this.isMuted = false,
    this.isDeafened = false,
    this.isStreaming = false,
    this.quality = VoiceQuality.unknown,
    this.volume = kDefaultParticipantVolume,
    this.noiseSuppression = false,
  });

  final String userId;
  final String deviceId;
  final String displayName;
  final Uri? avatarUrl;

  /// 自分自身（このデバイス）かどうか。
  final bool isLocal;

  // ↓ 自分も LiveKit に接続しているときだけ確定する値。
  final bool isSpeaking;
  final bool isMuted;
  final bool isDeafened;

  /// ライブ配信中（画面共有またはカメラ配信）かどうか。
  /// 未参加ルームでもメンバーシップのフラグから分かる。
  final bool isStreaming;
  final VoiceQuality quality;

  /// 参加者ごとの再生音量（0.0〜2.0、1.0 = 100%）。ローカルだけの設定。
  final double volume;

  /// この参加者のマイク音声にローカルでノイズ除去（RNNoise）を適用しているか。
  final bool noiseSuppression;

  /// 同じ人の同じデバイスを指すかどうかの判定に使うキー。
  String get key => '$userId|$deviceId';

  @override
  String toString() =>
      'VoiceParticipant($userId/$deviceId'
      '${isSpeaking ? ' speaking' : ''}${isMuted ? ' muted' : ''})';
}

/// 映像配信の種別。
enum VoiceVideoSource {
  /// 画面共有（`TrackSource.screenShareVideo`）。
  screenShare,

  /// カメラ映像（`TrackSource.camera`）。
  camera,
}

/// カメラの向き（スマートフォンの前面／背面カメラ）。
enum VoiceCameraFacing {
  /// 背面（外カメラ）。
  back,

  /// 前面（インカメラ）。ローカルプレビューはミラー表示にする。
  front,
}

/// 通話中に受信している映像配信 1 本（画面共有またはカメラ）。
@freezed
class VoiceVideoStream with _$VoiceVideoStream {
  const VoiceVideoStream({
    required this.streamId,
    required this.userId,
    required this.deviceId,
    required this.displayName,
    required this.source,
    this.trackId,
    this.avatarUrl,
    this.hasAudio = false,
    this.isAudioMuted = false,
    this.audioVolume = kDefaultParticipantVolume,
    this.isLocal = false,
    this.cameraFacing,
  });

  /// 配信を一意に識別する ID（`'$userId|$deviceId|${source.name}'`）。
  final String streamId;
  final String userId;
  final String deviceId;
  final String displayName;
  final Uri? avatarUrl;
  final VoiceVideoSource source;

  /// 映像トラックの識別子（再接続・トラック差し替え時の再描画検知用）。
  final String? trackId;

  /// この端末自身が配信しているローカル映像（カメラ・画面共有）かどうか。
  final bool isLocal;

  /// ローカルカメラ配信時のカメラ向き（リモート配信では null）。
  ///
  /// ローカルプレビューのミラー表示判定に使う。
  final VoiceCameraFacing? cameraFacing;

  /// 配信専用の独立音声トラック（`TrackSource.screenShareAudio`）が存在するか。
  final bool hasAudio;

  /// 配信専用の独立音声をローカルでミュートしているか。
  final bool isAudioMuted;

  /// 配信専用の独立音声の再生音量（0.0〜2.0、1.0 = 100%）。
  final double audioVolume;

  /// 配信者の参加者キー（`VoiceParticipant.key` と同じ書式）。
  String get participantKey => '$userId|$deviceId';

  String sourceLabel(AppLocalizations l10n) => switch (source) {
    VoiceVideoSource.screenShare => l10n.voiceSourceScreenShare,
    VoiceVideoSource.camera => l10n.voiceSourceCamera,
  };

  @override
  String toString() =>
      'VoiceVideoStream($streamId hasAudio=$hasAudio muted=$isAudioMuted'
      '${isLocal ? ' local' : ''}${cameraFacing == null ? '' : ' ${cameraFacing!.name}'})';
}

/// 画面共有のキャプチャ元（モニターまたはウィンドウ）1 件。
///
/// `flutter_webrtc` の `DesktopCapturerSource` を UI 側へ漏らさないための不変モデル。
/// UI はこの型だけを見てソース選択ピッカーを描画する。
@freezed
class VoiceScreenShareSource with _$VoiceScreenShareSource {
  const VoiceScreenShareSource({
    required this.id,
    required this.name,
    required this.isWindow,
    this.thumbnail,
  });

  /// キャプチャ開始時に渡すソース ID（`ScreenShareCaptureOptions.deviceId`）。
  final String id;

  /// 表示名（モニター名またはウィンドウタイトル）。
  final String name;

  /// ウィンドウかどうか（false ならモニター全体）。
  final bool isWindow;

  /// JPEG エンコード済みのサムネイル。取得できなかった場合は null。
  ///
  /// 同じソースでも取得のたびに新しいバイト列になるため、比較は同一性で行う。
  final Uint8List? thumbnail;

  @override
  bool operator ==(Object other) =>
      other is VoiceScreenShareSource &&
      other.id == id &&
      other.name == name &&
      other.isWindow == isWindow &&
      identical(other.thumbnail, thumbnail);

  // Uint8List の hashCode は同一性ベースなので [==] と整合する。
  @override
  int get hashCode => Object.hash(id, name, isWindow, thumbnail);

  @override
  String toString() =>
      'VoiceScreenShareSource($id ${isWindow ? 'window' : 'screen'} $name'
      '${thumbnail == null ? '' : ' +thumbnail'})';
}

/// 自分の通話の状態。VoiceController が流す。
@Freezed(makeCollectionsUnmodifiable: false)
class VoiceCallState with _$VoiceCallState {
  const VoiceCallState({
    this.roomId,
    this.status = VoiceConnectionStatus.disconnected,
    this.participants = const [],
    this.videoStreams = const [],
    this.watchedStreamIds = const {},
    this.minimizedStreamIds = const {},
    this.selfMuted = false,
    this.selfDeafened = false,
    this.inputMode = VoiceInputMode.vad,
    this.pttPressed = false,
    this.transmitting = false,
    this.e2ee = false,
    this.cameraEnabled = false,
    this.cameraBusy = false,
    this.cameraFacing = VoiceCameraFacing.back,
    this.screenShareEnabled = false,
    this.screenShareBusy = false,
    this.screenShareSourceName,
    this.latencyMs,
    this.error,
  });

  /// 参加中（または接続中）のルーム。未参加なら null。
  final String? roomId;
  final VoiceConnectionStatus status;

  /// 自分を含む参加者（LiveKit の情報で補完済み）。
  final List<VoiceParticipant> participants;

  /// 受信中の映像配信（画面共有・カメラ）。
  final List<VoiceVideoStream> videoStreams;

  /// 視聴（購読）中の配信 ID の集合。複数同時に視聴できる。
  final Set<String> watchedStreamIds;

  /// [watchedStreamIds] のうち、最小化して下部の「その他の配信」に
  /// 小画面表示している配信 ID の集合。
  ///
  /// 購読自体は継続するため [watchedStreamIds] の部分集合になる。
  final Set<String> minimizedStreamIds;

  /// マイクミュート（ユーザー操作によるもの）。
  final bool selfMuted;

  /// スピーカーミュート。オンのときは自分のマイクもミュートされる。
  final bool selfDeafened;

  final VoiceInputMode inputMode;

  /// PTT キーが押されているか。
  final bool pttPressed;

  /// 実際に音声を送信しているか（ミュート・VAD・PTT をすべて反映した結果）。
  final bool transmitting;

  /// メディアが E2EE で暗号化されているか。
  final bool e2ee;

  /// ローカルカメラを配信しているか。
  final bool cameraEnabled;

  /// カメラの開始・停止・切替の処理中か（連打防止用）。
  final bool cameraBusy;

  /// 最後に配信したカメラの向き（停止後も保持される）。
  ///
  /// 配信していないときは「最後に使った向き」であり、再開始時はこの値ではなく
  /// 設定の初期向き（`BroadcastSettings.effectiveDefaultCameraFacing`）を使う。
  final VoiceCameraFacing cameraFacing;

  /// ローカル画面共有を配信しているか。
  final bool screenShareEnabled;

  /// 画面共有の開始・停止の処理中か（連打防止用）。
  final bool screenShareBusy;

  /// 共有中のキャプチャ元の表示名（モニター名・ウィンドウタイトル）。
  ///
  /// 共有していないときは null。
  final String? screenShareSourceName;

  /// SFU との往復遅延（分かる場合）。
  final int? latencyMs;

  final String? error;

  bool get isActive =>
      status == VoiceConnectionStatus.connecting ||
      status == VoiceConnectionStatus.connected ||
      status == VoiceConnectionStatus.reconnecting;
}
