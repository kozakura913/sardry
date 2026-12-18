// 音声通話まわりの例外を、ユーザー向けのローカライズ済み文言へ変換する。

import '../../l10n/generated/app_localizations.dart';
import 'audio_backend.dart';
import 'rtc/livekit_token.dart';
import 'rtc/transport_discovery.dart';
import 'whip/whip_models.dart';
import 'whip/whip_server.dart';

/// ログイン情報（userID / deviceID / homeserver）が揃っておらず通話を開始できない。
class VoiceNotLoggedInException implements Exception {
  const VoiceNotLoggedInException();

  @override
  String toString() => 'VoiceNotLoggedInException';
}

/// カメラ配信の失敗理由。
enum VoiceCameraErrorCode {
  /// 設定ですべてのカメラが無効になっている。
  disabled,

  /// カメラ権限が拒否された。
  permissionDenied,

  /// 利用可能なカメラがない、またはカメラを開けなかった。
  unavailable,

  /// 映像トラックの publish に失敗した。
  publishFailed,

  /// 配信中カメラの切り替えに失敗した。
  switchFailed,
}

/// カメラ配信まわりの例外（通話自体は切断しない）。
class VoiceCameraException implements Exception {
  const VoiceCameraException(this.code, [this.detail]);

  final VoiceCameraErrorCode code;

  /// 診断用の元例外など。UI には出さない。
  final Object? detail;

  @override
  String toString() =>
      'VoiceCameraException(${code.name}'
      '${detail == null ? '' : ': $detail'})';
}

/// 画面共有の失敗理由。
enum VoiceScreenShareErrorCode {
  /// キャンセル通知用（将来、ピッカーがキャンセルを例外で伝える場合に使う）。
  ///
  /// 現状のピッカーはキャンセル時に null を返し、コントローラもこのコードを
  /// 生成しないため未使用。
  cancelled,

  /// 画面キャプチャの権限が拒否された。
  permissionDenied,

  /// 指定された共有元が見つからない、または既に閉じられている。
  sourceNotFound,

  /// 画面共有を開始できなかった（キャプチャ元の列挙失敗・非対応環境など）。
  unavailable,

  /// 映像トラックの publish に失敗した。
  publishFailed,

  /// サーバーが H.264 / AV1 の配信を許可しておらず、パススルーできなかった。
  codecUnsupported,

  /// OBS（WHIP 送信側）の配信が終わった。
  peerDisconnected,
}

/// 画面共有まわりの例外（通話自体は切断しない）。
class VoiceScreenShareException implements Exception {
  const VoiceScreenShareException(this.code, [this.detail]);

  final VoiceScreenShareErrorCode code;

  /// 診断用の元例外など。UI には出さない。
  final Object? detail;

  @override
  String toString() =>
      'VoiceScreenShareException(${code.name}'
      '${detail == null ? '' : ': $detail'})';
}

/// [error] を [l10n] の文言にする。未知の例外はそのまま文字列化する。
String formatVoiceError(Object error, AppLocalizations l10n) {
  if (error is LivekitTokenException) {
    return switch (error.code) {
      LivekitTokenErrorCode.openIdFailed => l10n.voiceErrorOpenIdFailed,
      LivekitTokenErrorCode.jwtUnavailable => l10n.voiceErrorJwtUnavailable,
      LivekitTokenErrorCode.homeserverUrlMissing =>
        l10n.voiceErrorHomeserverUrlMissing,
      LivekitTokenErrorCode.invalidResponse => l10n.voiceErrorInvalidResponse,
      LivekitTokenErrorCode.requestFailed => l10n.voiceErrorRequestFailed,
      LivekitTokenErrorCode.endpointUnsupported =>
        l10n.voiceErrorEndpointUnsupported,
      LivekitTokenErrorCode.httpError => l10n.voiceErrorHttp(
        error.statusCode ?? 0,
      ),
    };
  }
  if (error is RtcTransportDiscoveryException) {
    return switch (error.code) {
      RtcTransportDiscoveryErrorCode.noLivekitTransport =>
        l10n.voiceErrorNoTransport,
    };
  }
  if (error is NoAudioBackendException) {
    return l10n.voiceErrorNoAudioBackend;
  }
  if (error is VoiceNotLoggedInException) {
    return l10n.voiceErrorNotLoggedIn;
  }
  if (error is VoiceCameraException) {
    return switch (error.code) {
      VoiceCameraErrorCode.disabled => l10n.voiceErrorCameraDisabled,
      VoiceCameraErrorCode.permissionDenied =>
        l10n.voiceErrorCameraPermissionDenied,
      VoiceCameraErrorCode.unavailable => l10n.voiceErrorCameraUnavailable,
      VoiceCameraErrorCode.publishFailed => l10n.voiceErrorCameraPublishFailed,
      VoiceCameraErrorCode.switchFailed => l10n.voiceErrorCameraSwitchFailed,
    };
  }
  if (error is VoiceScreenShareException) {
    return switch (error.code) {
      VoiceScreenShareErrorCode.cancelled =>
        l10n.voiceErrorScreenShareCancelled,
      VoiceScreenShareErrorCode.permissionDenied =>
        l10n.voiceErrorScreenSharePermissionDenied,
      VoiceScreenShareErrorCode.sourceNotFound =>
        l10n.voiceErrorScreenShareSourceNotFound,
      VoiceScreenShareErrorCode.unavailable =>
        l10n.voiceErrorScreenShareUnavailable,
      VoiceScreenShareErrorCode.publishFailed =>
        l10n.voiceErrorScreenSharePublishFailed,
      VoiceScreenShareErrorCode.codecUnsupported =>
        l10n.voiceErrorScreenShareCodecUnsupported,
      VoiceScreenShareErrorCode.peerDisconnected =>
        l10n.voiceErrorScreenSharePeerDisconnected,
    };
  }
  if (error is WhipEndReason) {
    return switch (error) {
      WhipEndReason.clientClosed => l10n.voiceErrorScreenSharePeerDisconnected,
      WhipEndReason.stopped => l10n.voiceWhipEndedStopped,
      WhipEndReason.connectionFailed => l10n.voiceWhipEndedConnectionFailed,
      WhipEndReason.unsupportedVideoCodec =>
        l10n.voiceErrorScreenShareCodecUnsupported,
      WhipEndReason.unsupportedAudioCodec ||
      WhipEndReason.audioRelayFailed => l10n.voiceWhipEndedAudioFailed,
      WhipEndReason.setupFailed => l10n.voiceWhipEndedSetupFailed,
    };
  }
  if (error is WhipPortInUseException) {
    return l10n.voiceWhipErrorPortInUse(error.port);
  }
  return error.toString();
}
