// 音声通話の制御（UI から使う唯一の入口）。
//
// Riverpod には依存しない素の Dart クラス。UI 側でラップして使う。
//
// ## 公開 API
//
// ```dart
// final vc = VoiceController(
//   client,
//   settings: savedAudioSettings,
//   broadcastSettings: savedBroadcastSettings,
// );
// vc.state / vc.stateStream                 // 自分の通話の状態（VoiceCallState）
// await vc.join(room);                      // 通話に参加（別ルームに参加中なら先に退出）
// await vc.leave();                         // 退出
// await vc.setMuted(true);                  // マイクミュート
// await vc.setDeafened(true);               // スピーカーミュート（自分のマイクもミュート）
// vc.setPttPressed(true);                   // PTT キーの押下状態
// await vc.setParticipantVolume(uid, did, 0.5);
// await vc.setCameraEnabled(true);          // ローカルカメラ配信の開始／停止
// await vc.switchCamera();                  // 配信中カメラの前面／背面切替
// await vc.listScreenShareSources();        // 画面共有のキャプチャ元（モニター・ウィンドウ）
// await vc.startScreenShare(sourceId: id);  // 画面共有の開始
// await vc.stopScreenShare();               // 画面共有の停止
// await vc.updateSettings(newSettings);     // デバイス・音声処理・VAD・入力モード
// await vc.updateBroadcastSettings(s);      // カメラ・画面共有の配信設定
// vc.roomParticipants(room);                // サイドバー用（未参加ルームの通話参加者）
// vc.roomParticipantsChanged                // 参加者が変わったルーム ID
// vc.activeCallRoomIds                      // 通話が行われているルーム ID
// await vc.startMicTest(); vc.inputLevelDb; await vc.stopMicTest();
// await vc.listAudioDevices(); vc.audioDevicesChanged
// await vc.dispose();
// ```
//
// ## 参加の流れ（docs/design/implementation_plan.md「参加シーケンス」）
//
// 1. トランスポートの探索（/rtc/transports → well-known）
// 2. OpenID トークン → lk-jwt-service で JWT（`/sfu/get` → `/get_token` の順。
//    理由は rtc/livekit_token.dart の冒頭を参照）
// 3. LiveKit に接続し、マイクを publish（暗号化ルームでは E2EE を有効にする）
// 4. `org.matrix.msc3401.call.member` を送信（以後 expires の 80% ごとに更新）
// 5. 暗号化ルームでは `io.element.call.encryption_keys` で鍵を配る
//
// ## 送信の制御
//
// - ミュート/スピーカーミュート: LiveKit の mute（相手にミュートとして通知される）
// - VAD/PTT のゲート: 送信トラックの `enabled` を切り替える（相手にはミュートとして
//   通知しない。Discord と同じく「話していない」だけに見える）
// - VAD のレベルは、送信用とは別のメーター用トラックから測る（送信トラックを
//   無効化している間もレベルを測れるようにするため）。設定画面のマイクテストも同じ
//   メーターを使う。メーターが動かない環境では VAD は「常に開」になる。
// - 送信トラックをすべて無効にすると WebRTC が録音ごと止め、同じ録音から音を
//   受け取るメーターにも音が届かなくなる。デスクトップではメーターを常に
//   カスタムキャプチャ（録音を通らない）にし、Android ではメーターを動かしている
//   間は録音の継続を要求する（buildMeterCaptureOptions、android_recording.dart）。
//   それでもレベルが途絶えたら「常に開」に切り替える。

import 'dart:async';

// flutter_webrtc は livekit_client 経由の推移的依存（Helper.setVolume に使う）。
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:meta/meta.dart';

import '../../core/logging.dart';
import '../../l10n/generated/app_localizations.dart';
import 'audio_backend.dart';
import 'audio_settings.dart';
import 'broadcast_settings.dart';
import 'controller/voice_audio_preferences.dart';
import 'controller/voice_camera_controller.dart';
import 'controller/voice_capture.dart';
import 'controller/voice_identity.dart' as voice_identity;
import 'controller/voice_mic_meter_controller.dart';
import 'controller/voice_participant_builder.dart';
import 'controller/voice_screen_share_controller.dart';
import 'controller/voice_subscriber_sfu_manager.dart';
import 'controller/voice_track_subscriptions.dart' as voice_track_subscriptions;
import 'controller/voice_track_utils.dart';
import 'participant_audio_settings.dart';
import 'rtc/call_membership.dart';
import 'rtc/key_transport.dart';
import 'rtc/livekit_token.dart';
import 'rtc/matrix_key_provider.dart';
import 'rtc/matrix_rtc_api.dart';
import 'rtc/matrix_rtc_session.dart';
import 'rtc/membership_manager.dart';
import 'rtc/transport_discovery.dart';
import 'stream_audio_settings.dart';
import 'voice_error_format.dart';
import 'voice_models.dart';

export 'controller/voice_camera_controller.dart' show CameraTrackFactory;
export 'controller/voice_capture.dart';
export 'controller/voice_screen_share_controller.dart'
    show
        ScreenShareTracksFactory,
        DesktopSourcesFetcher,
        PreparedScreenShare,
        WhipScreenShareSource,
        whipNegotiatedCodecMismatch,
        fixWhipAv1ScalabilityMode,
        isLinuxWaylandSession,
        desktopCaptureSourceTypes;

/// リモート音声トラックの音量適用関数（テスト差し替え用）。
typedef RemoteAudioVolumeApplier = Future<void> Function(
  double volume,
  rtc.MediaStreamTrack track,
);

/// リモート音声トラックのノイズ除去適用関数（テスト差し替え用）。
typedef RemoteAudioNoiseSuppressionApplier = Future<bool> Function(
  bool enabled,
  rtc.MediaStreamTrack track, {
  double volume,
});

class VoiceController {
  VoiceController(
    this.client, {
    AudioSettings settings = const AudioSettings(),
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    http.Client? httpClient,
    MatrixRtcSessionManager? sessionManager,
    this.tokenEndpointOrder = const [
      LivekitTokenEndpoint.sfuGet,
      LivekitTokenEndpoint.getToken,
    ],
    this.membershipConfig = const RtcMembershipConfig(),
    StreamAudioSettingsStore? streamAudioSettingsStore,
    ParticipantNoiseSuppressionStore? participantNoiseSuppressionStore,
    RemoteAudioVolumeApplier? applyRemoteVolume,
    RemoteAudioNoiseSuppressionApplier? applyRemoteNoiseSuppression,
    CameraTrackFactory? cameraTrackFactory,
    ScreenShareTracksFactory? screenShareTracksFactory,
    DesktopSourcesFetcher? desktopSourcesFetcher,
    AppLocalizations Function()? l10n,
  }) : _settings = settings,
       // 公開引数名を broadcastSettings に保つため、フィールドは非公開のまま初期化する。
       // ignore: prefer_initializing_formals
       _broadcastSettings = broadcastSettings,
       _l10n = l10n ?? (() => lookupAppLocalizations(const Locale('ja'))),
       _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null,
       _applyRemoteVolume = applyRemoteVolume ?? rtc.Helper.setVolume,
       _applyRemoteNoiseSuppression =
           applyRemoteNoiseSuppression ??
           rtc.Helper.setRemoteAudioNoiseSuppression,
       sessions = sessionManager ?? MatrixRtcSessionManager(client),
       _ownsSessions = sessionManager == null {
    _state = VoiceCallState(inputMode: settings.inputMode);
    _participantBuilder = const VoiceParticipantBuilder();
    _subscriptions = voice_track_subscriptions.VoiceTrackSubscriptionController(
      allRooms: () => _allLkRooms,
      keyForIdentity: _keyForIdentity,
      isDeafened: () => _deafened,
      isStreamAudioMuted: (streamId) =>
          _audioPreferences.isStreamAudioMuted(streamId),
    );
    _camera = VoiceCameraController(
      trackFactory: cameraTrackFactory ?? lk.LocalVideoTrack.createCameraTrack,
      room: () => _lkRoom,
      isConnected: () => _state.status == VoiceConnectionStatus.connected,
      generation: () => _generation,
      broadcastSettings: () => _broadcastSettings,
      isE2ee: () => _state.e2ee,
      localStreamId: () => _localCameraStreamId,
      applyOwnKeyIndex: () => _applyOwnKeyIndex(),
      onStateChanged: ({required busy, enabled, facing}) {
        _emit(
          _state.copyWith(
            cameraBusy: busy,
            cameraEnabled: enabled,
            cameraFacing: facing,
          ),
        );
      },
      onStreamStarted: _subscriptions.addLocalWatch,
      onStreamStopped: _subscriptions.removeLocalWatch,
      onRebuildParticipants: _rebuildParticipants,
    );
    _screenShare = VoiceScreenShareController(
      tracksFactory: screenShareTracksFactory,
      desktopSourcesFetcher: desktopSourcesFetcher,
      room: () => _lkRoom,
      isConnected: () => _state.status == VoiceConnectionStatus.connected,
      generation: () => _generation,
      broadcastSettings: () => _broadcastSettings,
      isE2ee: () => _state.e2ee,
      localStreamId: () => _localScreenShareStreamId,
      applyOwnKeyIndex: () => _applyOwnKeyIndex(),
      onStateChanged:
          ({required busy, enabled, sourceName, required clearSourceName}) {
            _emit(
              _state.copyWith(
                screenShareBusy: busy,
                screenShareEnabled: enabled,
                screenShareSourceName: sourceName,
                clearScreenShareSourceName: clearSourceName,
              ),
            );
          },
      onLocalStreamStarted: _subscriptions.addLocalWatch,
      onLocalStreamStopped: _subscriptions.removeLocalWatch,
      onRebuildParticipants: _rebuildParticipants,
    );
    _subscriberSfuManager = VoiceSubscriberSfuManager(
      generation: () => _generation,
      matrixRoom: () => _room,
      tokenProvider: () => _tokenProvider,
      publishTransportKeys: () => _publishTransportKeys,
      ownUserId: () => client.userID,
      ownDeviceId: () => client.deviceID,
      encryption: () => _encryption,
      outputDeviceId: () => _settings.outputDeviceId,
      findDevice: _findDevice,
      applyRemoteAudio: _applyRemoteAudio,
      forgetPendingSid: (pub) => _subscriptions.forgetPendingSid(pub.sid),
      clearPendingForRoom: _subscriptions.clearPendingForRoom,
      syncParticipant: _subscriptions.syncParticipant,
      syncPublication: _subscriptions.syncPublication,
      syncAllSubscriptions: _subscriptions.syncAll,
      rebuildParticipants: _rebuildParticipants,
    );
    _micMeter = VoiceMicMeterController(
      settings: () => _settings,
      isNeeded: () => _micTrack != null && !_selfMuted && !_deafened,
      isTransmitting: () => _state.transmitting,
      onTransmitStateChanged: () => unawaited(_applyTransmit()),
      onSpeakingChanged: _rebuildParticipants,
    );
    _audioPreferences = VoiceAudioPreferences(
      streamAudioSettingsStore:
          streamAudioSettingsStore ?? const StreamAudioSettingsStore(),
      participantNoiseSuppressionStore:
          participantNoiseSuppressionStore ??
          const ParticipantNoiseSuppressionStore(),
      applyStreamAudioToRooms: _applyStreamAudioToRooms,
      syncTrackSubscriptions: _syncTrackSubscriptions,
      rebuildParticipants: _rebuildParticipants,
      isDeafened: () => _deafened,
      applyNoiseSuppressionToUserRooms: _applyNoiseSuppressionToUserRooms,
    );
    sessions.start();
    _sessionsSub = sessions.onRoomChanged.listen(_roomChanged.add);
    _roomMemberSub = client.onRoomState.stream.listen((update) {
      if (update.state.type != EventTypes.RoomMember) return;
      final userId = update.state.stateKey;
      if (userId == null) return;
      final isCallMember = sessions
          .membershipsFor(update.roomId)
          .any((m) => m.userId == userId);
      if (_state.isActive && _state.roomId == update.roomId) {
        if (isCallMember ||
            _state.participants.any((p) => p.userId == userId)) {
          _rebuildParticipants();
        }
        return;
      }
      if (isCallMember && !_roomChanged.isClosed) {
        _roomChanged.add(update.roomId);
      }
    });
  }

  /// スピーカーミュートを共有する LiveKit の参加者属性のキー（このアプリ独自）。
  static const deafenedAttribute = 'matrix_voice.deafened';

  final Client client;

  /// ユーザー向け文言の取得（ロケールは呼び出し時点のもの）。
  final AppLocalizations Function() _l10n;

  /// 全ルームの通話メンバーシップ。
  final MatrixRtcSessionManager sessions;
  final bool _ownsSessions;

  /// lk-jwt-service のエンドポイントを試す順番。
  final List<LivekitTokenEndpoint> tokenEndpointOrder;

  /// メンバーシップの送信設定。delayed events の使用はサーバーの対応状況で上書きする。
  final RtcMembershipConfig membershipConfig;

  final http.Client _http;
  final bool _ownsHttp;
  final RemoteAudioVolumeApplier _applyRemoteVolume;
  final RemoteAudioNoiseSuppressionApplier _applyRemoteNoiseSuppression;

  AudioSettings _settings;
  AudioSettings get settings => _settings;

  BroadcastSettings _broadcastSettings;
  BroadcastSettings get broadcastSettings => _broadcastSettings;

  late VoiceCallState _state;
  VoiceCallState get state => _state;
  final _stateController = StreamController<VoiceCallState>.broadcast();
  Stream<VoiceCallState> get stateStream => _stateController.stream;

  final _roomChanged = StreamController<String>.broadcast();
  StreamSubscription<String>? _sessionsSub;
  StreamSubscription<Object?>? _roomMemberSub;

  /// 通話参加者が変わったルームの ID。
  Stream<String> get roomParticipantsChanged => _roomChanged.stream;

  /// マイクの入力レベル（dBFS、-100〜0）。マイクテスト中か VAD 動作中だけ流れる。
  Stream<double> get inputLevelDb => _micMeter.inputLevelDb;

  // ---- 通話中だけ有効なもの ----
  int _generation = 0;
  Room? _room;
  lk.Room? _lkRoom;
  lk.EventsListener<lk.RoomEvent>? _lkListener;
  lk.LocalAudioTrack? _micTrack;
  RtcMembershipManager? _membership;
  MatrixRtcSession? _session;
  StreamSubscription<List<RtcCallMembership>>? _sessionSub;
  StreamSubscription<Object>? _membershipErrorSub;
  MatrixKeyProvider? _keyProvider;
  ToDeviceKeyTransport? _keyTransport;
  RtcEncryptionManager? _encryption;
  StreamSubscription<ToDeviceEvent>? _toDeviceSub;
  String? _localIdentity;
  Set<String> _publishTransportKeys = const {};
  LivekitTokenProvider? _tokenProvider;
  late final VoiceSubscriberSfuManager _subscriberSfuManager;

  /// 視聴中の映像トラック（リモート配信とローカルカメラ・ローカル画面共有）。
  final Map<String, lk.VideoTrack> _videoTracks = {};

  // ---- トラック購読・視聴/拡大状態 ----
  late final voice_track_subscriptions.VoiceTrackSubscriptionController
  _subscriptions;

  // ---- 参加者・映像配信一覧ビルダー ----
  late final VoiceParticipantBuilder _participantBuilder;

  // ---- ローカルカメラ配信 ----
  late final VoiceCameraController _camera;

  /// ローカルカメラ配信の配信 ID（ログイン情報が無ければ null）。
  String? get _localCameraStreamId {
    final me = client.userID;
    final device = client.deviceID;
    if (me == null || device == null) return null;
    return '$me|$device|${VoiceVideoSource.camera.name}';
  }

  // ---- ローカル画面共有 ----
  late final VoiceScreenShareController _screenShare;

  /// ローカル画面共有の配信 ID（ログイン情報が無ければ null）。
  String? get _localScreenShareStreamId {
    final me = client.userID;
    final device = client.deviceID;
    if (me == null || device == null) return null;
    return '$me|$device|${VoiceVideoSource.screenShare.name}';
  }

  Iterable<lk.Room> get _allLkRooms sync* {
    if (_lkRoom != null) yield _lkRoom!;
    yield* _subscriberSfuManager.rooms;
  }

  // ---- ユーザー操作の状態 ----
  // _selfMuted / _deafened は join() のたびに _settings の初期設定でリセットされる。
  bool _selfMuted = false;
  bool _deafened = false;
  bool _pttPressed = false;

  // ---- 配信音声・参加者ノイズ除去・音量の永続設定 ----
  late final VoiceAudioPreferences _audioPreferences;

  // ---- 入力レベル・VAD ----
  late final VoiceMicMeterController _micMeter;

  bool get micTestRunning => _micMeter.micTestRunning;

  void _emit(VoiceCallState s) {
    _state = s;
    if (!_stateController.isClosed) _stateController.add(s);
  }

  void _checkGen(int gen) {
    if (gen != _generation) throw const _JoinCancelled();
  }

  // ===================================================================
  // 参加・退出
  // ===================================================================

  /// 同じルームへの多重 join（別ルームからの退出待機中の連打など）を防ぐ。
  String? _joiningRoomId;

  /// [room] の通話に参加する。失敗しても例外は投げず、状態を failed にする。
  Future<void> join(Room room) async {
    if (_joiningRoomId == room.id) return;
    if (_state.isActive && _state.roomId == room.id) return;
    _joiningRoomId = room.id;
    try {
      if (_state.isActive) {
        await _leaveInternal();
        if (_joiningRoomId != room.id) return;
      }
      final gen = ++_generation;
      _room = room;
      _selfMuted = _settings.joinWithMicMuted;
      _deafened = _settings.joinWithSpeakerMuted;
      _emit(
        VoiceCallState(
          roomId: room.id,
          status: VoiceConnectionStatus.connecting,
          selfMuted: _selfMuted,
          selfDeafened: _deafened,
          inputMode: _settings.inputMode,
          pttPressed: _pttPressed,
          e2ee: room.encrypted,
        ),
      );
      try {
        await _connect(gen, room);
      } on _JoinCancelled {
        return;
      } on Object catch (e) {
        if (gen != _generation) return;
        await _teardown(sendLeave: true);
        _emit(
          VoiceCallState(
            roomId: room.id,
            status: VoiceConnectionStatus.failed,
            selfMuted: _selfMuted,
            selfDeafened: _deafened,
            inputMode: _settings.inputMode,
            e2ee: room.encrypted,
            error: formatVoiceError(e, _l10n()),
          ),
        );
      }
    } finally {
      if (_joiningRoomId == room.id) _joiningRoomId = null;
    }
  }

  Future<void> _connect(int gen, Room room) async {
    if (!audioBackendAvailable) throw const NoAudioBackendException();
    final userId = client.userID;
    final deviceId = client.deviceID;
    final homeserver = client.homeserver;
    if (userId == null || deviceId == null || homeserver == null) {
      throw const VoiceNotLoggedInException();
    }
    final memberId = '$userId:$deviceId';

    // 1. トランスポート
    final discovery = RtcTransportDiscovery(
      homeserver: homeserver,
      accessToken: () => client.accessToken,
      serverName: userId.domain ?? homeserver.host,
      httpClient: _http,
    );
    final transport = await discovery.discoverPreferredLivekit();
    _checkGen(gen);

    // 2. JWT
    final tokens = LivekitTokenProvider(
      openIdToken: () => requestRtcOpenIdToken(client),
      httpClient: _http,
      endpointOrder: tokenEndpointOrder,
      homeserver: homeserver,
      accessToken: () => client.accessToken,
    );
    _tokenProvider = tokens;
    final serviceUrl = transport.livekitServiceUrl;
    final LivekitSfuConfig sfu;
    if (serviceUrl != null) {
      sfu = await tokens.getSfuConfig(
        serviceUrl: serviceUrl,
        roomId: room.id,
        userId: userId,
        deviceId: deviceId,
        memberId: memberId,
      );
    } else {
      sfu = await tokens.getSfuConfigViaHomeserver(
        sfuUrl: transport.url!,
        roomId: room.id,
        memberId: memberId,
        serverName: transport.serverName ?? userId.domain,
      );
    }
    _checkGen(gen);
    _localIdentity = sfu.identity.isNotEmpty ? sfu.identity : memberId;
    final sfuUrlKey = livekitUrlEndpointKey(sfu.url);
    _publishTransportKeys = {...transport.endpointKeys, ?sfuUrlKey};

    // 3. LiveKit
    final e2ee = room.encrypted;
    final keyProvider = e2ee ? await MatrixKeyProvider.create() : null;
    _checkGen(gen);
    _keyProvider = keyProvider;
    final lkRoom = lk.Room(
      roomOptions: lk.RoomOptions(
        adaptiveStream: true,
        defaultAudioCaptureOptions: _captureOptions(),
        defaultAudioPublishOptions: const lk.AudioPublishOptions(red: false),
        // フレームだけを暗号化する（Element Call と同じ。データチャネルは暗号化しない）。
        // ignore: deprecated_member_use
        e2eeOptions: keyProvider == null
            ? null
            : lk.E2EEOptions(keyProvider: keyProvider.keyProvider),
      ),
    );
    _lkRoom = lkRoom;
    final listener = lkRoom.createListener();
    _lkListener = listener;
    listener.listen((event) => _onLivekitEvent(gen, event));
    await lkRoom.connect(
      sfu.url,
      sfu.jwt,
      connectOptions: const lk.ConnectOptions(autoSubscribe: false),
    );
    if (gen != _generation) {
      // 接続中に退出・別ルームへの参加が要求された。
      try {
        await lkRoom.disconnect();
        await lkRoom.dispose();
      } on Object {
        // 退出処理側で既に破棄されている。
      }
      throw const _JoinCancelled();
    }
    for (final p in lkRoom.remoteParticipants.values) {
      for (final pub in p.audioTrackPublications) {
        _checkGen(gen);
        final t = pub.track;
        if (t != null) {
          await _applyRemoteAudio(p.identity, t, source: pub.source);
        }
      }
    }
    _syncTrackSubscriptions();
    _checkGen(gen);
    final outputId = _settings.outputDeviceId;
    if (outputId != null) {
      final out = await _findDevice(outputId, input: false);
      if (out != null) await lkRoom.setAudioOutputDevice(out);
    }
    await _publishDeafenedAttribute();

    // 4. メンバーシップの監視と E2EE の準備
    final session = sessions.sessionFor(room);
    _session = session;
    _sessionSub = session.onMembershipsChanged.listen(
      (list) => _onMembershipsChanged(gen, list),
    );
    if (e2ee) {
      _startEncryption(room, userId, deviceId, memberId, session);
      // 自分の最初の鍵を LiveKit に設定してから publish する。
      await _flushKeyOps();
    }
    _checkGen(gen);

    // 5. マイク
    final inputId = _settings.inputDeviceId;
    if (inputId != null) {
      final inDev = await _findDevice(inputId, input: true);
      if (inDev != null) {
        await lkRoom.setAudioInputDevice(inDev);
      } else {
        log('voice').warning('設定済みの入力デバイスが見つかりません: $inputId');
      }
    }
    final captureOpts = _captureOptions();
    log('voice').info(
      'マイクキャプチャ開始: deviceId=${captureOpts.deviceId ?? "(default)"} '
      'nsMode=${_settings.noiseSuppressionMode.name} rnnoise=${captureOpts.rnnoise} '
      'gainDb=${captureOpts.inputGainDb.toStringAsFixed(1)} '
      'ns=${captureOpts.noiseSuppression} aec=${captureOpts.echoCancellation} '
      'agc=${captureOpts.autoGainControl} mode=${_settings.inputMode.name}',
    );
    final track = await lk.LocalAudioTrack.create(captureOpts);
    _micTrack = track;
    if (gen != _generation) {
      await track.stop();
      throw const _JoinCancelled();
    }
    // 初期ミュート設定が有効な場合、publish 前にトラックを無効化して一瞬の音声漏れを防ぐ。
    // LiveKit へのミュート通知は publish 直後の _applyTransmit() で track.mute() により行う。
    if (_selfMuted || _deafened) {
      track.mediaStreamTrack.enabled = false;
    }
    await lkRoom.localParticipant?.publishAudioTrack(
      track,
      publishOptions: const lk.AudioPublishOptions(red: false),
    );
    _checkGen(gen);
    if (e2ee) await _applyOwnKeyIndex();
    await _applyTransmit();
    await _micMeter.update();

    // 6. メンバーシップ
    final membership = RtcMembershipManager(
      api: MatrixRtcMembershipApi(client),
      roomId: room.id,
      userId: userId,
      deviceId: deviceId,
      // 旧い Element Call との互換のため livekit_alias（= ルーム ID）も載せる。
      transports: serviceUrl != null
          ? [
              RtcTransport.livekit(
                livekitServiceUrl: serviceUrl,
                livekitAlias: room.id,
              ),
            ]
          : [transport],
      roomVersion:
          room.getState(EventTypes.RoomCreate)?.content['room_version']
              as String?,
      config: membershipConfig.copyWith(
        // サーバーが MSC4140 を有効にしているときだけ delayed leave を使う。
        useDelayedEvents:
            membershipConfig.useDelayedEvents &&
            await serverSupportsDelayedEvents(client),
      ),
    );
    _membership = membership;
    _checkGen(gen);
    _membershipErrorSub = membership.errors.listen((e) {
      if (gen != _generation) return;
      final l10n = _l10n();
      unawaited(
        _failCall(l10n.voiceErrorMembershipLost(formatVoiceError(e, l10n))),
      );
    });
    await membership.join();
    _checkGen(gen);
    membership.onMembershipsChanged(session.memberships);
    _encryption?.onMembershipsUpdate();
    _subscriberSfuManager.sync(gen, session.memberships);

    _emit(
      _state.copyWith(
        status: VoiceConnectionStatus.connected,
        clearError: true,
      ),
    );
    _rebuildParticipants();
  }

  void _startEncryption(
    Room room,
    String userId,
    String deviceId,
    String memberId,
    MatrixRtcSession session,
  ) {
    final api = MatrixRtcToDeviceApi(client);
    final transport = ToDeviceKeyTransport(
      api: api,
      roomId: room.id,
      userId: userId,
      deviceId: deviceId,
      memberId: memberId,
    );
    _keyTransport = transport;
    _toDeviceSub = client.onToDeviceEvent.stream.listen((e) {
      final enc = e.encryptedContent;
      final senderKey = enc?['sender_key'];
      transport.handleToDeviceEvent(
        type: e.type,
        sender: e.senderId,
        content: e.content,
        wasEncrypted: enc != null,
        senderCurve25519Key: senderKey is String ? senderKey : null,
        knownDeviceCurve25519Key: api.curve25519KeyOf,
      );
    });
    final encryption = RtcEncryptionManager(
      userId: userId,
      deviceId: deviceId,
      memberId: memberId,
      ownBackendIdentities: [_localIdentity ?? memberId],
      getMemberships: () => session.memberships,
      transport: transport,
      onMediaKey: _onMediaKey,
    );
    _encryption = encryption;
    encryption
      ..join()
      ..onMembershipsUpdate();
  }

  final List<Future<void>> _keyOps = [];

  void _onMediaKey(RtcMediaKeyUpdate u) {
    final kp = _keyProvider;
    final subProviders = u.isLocal
        ? const <MatrixKeyProvider>[]
        : _subscriberSfuManager.snapshotKeyProviders();
    if (kp == null && subProviders.isEmpty) return;
    final op = () async {
      if (kp != null) {
        if (u.isLocal) {
          await kp.setKey(
            participantIdentity: u.backendIdentity,
            index: u.index,
            key: u.key,
          );
          // ネイティブの送信側 FrameCryptor は鍵インデックスを自動で切り替えないので、
          // 自分の鍵が変わったら明示的に切り替える（JS 版 LiveKit は setKey で切り替わる）。
          await _applyOwnKeyIndex(u.index);
        } else {
          try {
            await kp.setKey(
              participantIdentity: u.backendIdentity,
              index: u.index,
              key: u.key,
            );
          } on Object catch (e) {
            log('voice').fine('プライマリ SFU へのリモート鍵設定をスキップ: $e');
          }
        }
      }
      if (subProviders.isNotEmpty) {
        await _subscriberSfuManager.setRemoteKeyOn(
          subProviders,
          participantIdentity: u.backendIdentity,
          index: u.index,
          key: u.key,
        );
      }
    }();
    _keyOps.add(op);
    unawaited(op.whenComplete(() => _keyOps.remove(op)));
  }

  Future<void> _flushKeyOps() async {
    while (_keyOps.isNotEmpty) {
      await Future.wait(List.of(_keyOps));
    }
  }

  Future<void> _applyOwnKeyIndex([int? index]) async {
    final i = index ?? _encryption?.currentKeyIndex;
    final mgr = _lkRoom?.e2eeManager;
    if (i == null || mgr == null) return;
    try {
      await mgr.setKeyIndex(i);
    } on Object {
      // 送信トラックがまだ無い場合など。publish 後にもう一度呼ぶ。
    }
  }

  void _onMembershipsChanged(int gen, List<RtcCallMembership> list) {
    if (gen != _generation) return;
    _membership?.onMembershipsChanged(list);
    _encryption?.onMembershipsUpdate();
    _subscriberSfuManager.sync(gen, list);
    _rebuildParticipants();
    if (_audioPreferences.hasAnyRemoteAudioCustomization ||
        _settings.defaultRemoteNoiseSuppression) {
      unawaited(_reapplyRemoteAudioStates(gen, list));
    }
  }

  /// メンバーシップより先にハッシュ化 ID の音声トラックを受信していた場合に
  /// 個別音量・ノイズ除去（マイク）および配信音声ミュート（画面共有）を再適用する。
  Future<void> _reapplyRemoteAudioStates(
    int gen,
    List<RtcCallMembership> memberships,
  ) async {
    if (gen != _generation || _deafened) return;
    final idMap = voice_identity.buildIdentityKeyMap(memberships);
    for (final r in _allLkRooms) {
      for (final p in r.remoteParticipants.values) {
        if (gen != _generation || _deafened) return;
        final participantKey = voice_identity.lookupIdentityKey(
          p.identity,
          idMap,
        );
        final userId = voice_identity.userIdFromParticipantKey(participantKey);
        final v = _audioPreferences.participantVolume(participantKey);
        final nsEnabled = effectiveParticipantNoiseSuppression(userId);
        for (final pub in p.audioTrackPublications) {
          final t = pub.track;
          if (t == null) continue;
          if (pub.source == lk.TrackSource.screenShareAudio) {
            await _applyRemoteAudio(p.identity, t, source: pub.source);
            continue;
          }
          await _applyRemoteMicAudioProcessing(
            t.mediaStreamTrack,
            volume: v,
            noiseSuppression: nsEnabled,
          );
        }
      }
    }
  }

  /// 通話から退出する。
  Future<void> leave() async {
    _joiningRoomId = null;
    await _leaveInternal();
  }

  Future<void> _leaveInternal() async {
    _generation++;
    final roomId = _state.roomId;
    await _teardown(sendLeave: true);
    _emit(
      VoiceCallState(
        selfMuted: _selfMuted,
        selfDeafened: _deafened,
        inputMode: _settings.inputMode,
      ),
    );
    if (roomId != null && !_roomChanged.isClosed) _roomChanged.add(roomId);
    // 退出直後に終了しても直前の音量・ノイズ除去変更を失わないようにする。
    await _audioPreferences.flushStreamAudioSave();
    await _audioPreferences.flushParticipantNoiseSuppressionSave();
  }

  Future<void> _failCall(String message) async {
    final roomId = _state.roomId;
    final e2ee = _state.e2ee;
    _generation++;
    await _teardown(sendLeave: true);
    _emit(
      VoiceCallState(
        roomId: roomId,
        status: VoiceConnectionStatus.failed,
        selfMuted: _selfMuted,
        selfDeafened: _deafened,
        inputMode: _settings.inputMode,
        e2ee: e2ee,
        error: message,
      ),
    );
  }

  Future<void> _teardown({required bool sendLeave}) async {
    // 最初の await より前にカメラの進行中操作を中断し、新しい配信を防ぐ。
    final cameraTrack = _camera.beginTeardown();
    // 画面共有も同じく、最初の await より前に中断フラグとフィールドを落とす。
    final share = _screenShare.beginTeardown();
    // 最初の await より前に全サブスクライブ SFU のタイマーを停止し、新規接続・再試行を防ぐ。
    final subHandles = _subscriberSfuManager.beginTeardown();
    final membership = _membership;
    _membership = null;
    await _membershipErrorSub?.cancel();
    _membershipErrorSub = null;
    await _sessionSub?.cancel();
    _sessionSub = null;
    _session = null;
    if (membership != null) {
      if (sendLeave) {
        try {
          await membership.leave(timeout: const Duration(seconds: 5));
        } on Object {
          // 送れなくても expires で消える。
        }
      }
      await membership.dispose();
    }
    await _toDeviceSub?.cancel();
    _toDeviceSub = null;
    await _encryption?.leave();
    _encryption = null;
    await _keyTransport?.dispose();
    _keyTransport = null;
    _keyOps.clear();
    final listener = _lkListener;
    _lkListener = null;
    await listener?.dispose();
    final track = _micTrack;
    _micTrack = null;
    final lkRoom = _lkRoom;
    _lkRoom = null;
    try {
      await lkRoom?.disconnect();
    } on Object {
      // 既に切断されている。
    }
    try {
      await track?.stop();
    } on Object {
      // 既に止まっている。
    }
    await disposeLocalTrack(cameraTrack);
    await disposeLocalTrack(share.video);
    await disposeLocalTrack(share.audio);
    try {
      await lkRoom?.dispose();
    } on Object {
      // 破棄済み。
    }
    if (subHandles.isNotEmpty) {
      await _subscriberSfuManager.disposeHandles(subHandles);
    }
    _publishTransportKeys = const {};
    _tokenProvider = null;
    _keyProvider = null;
    _room = null;
    _localIdentity = null;
    _videoTracks.clear();
    _subscriptions.clearPendingIds();
    // 配信音声の音量・ローカルミュートは通話をまたいで記憶するためクリアしない。
    _subscriptions.clearWatchedAndFocus();
    _micMeter.resetGate();
    await _micMeter.update();
  }

  // ===================================================================
  // LiveKit のイベント
  // ===================================================================

  void _onLivekitEvent(int gen, lk.RoomEvent event) {
    if (gen != _generation) return;
    switch (event) {
      case lk.RoomReconnectingEvent():
      case lk.RoomAttemptReconnectEvent():
        if (_state.status == VoiceConnectionStatus.connected) {
          _emit(_state.copyWith(status: VoiceConnectionStatus.reconnecting));
        }
      case lk.RoomReconnectedEvent():
        if (_state.status == VoiceConnectionStatus.reconnecting) {
          _emit(_state.copyWith(status: VoiceConnectionStatus.connected));
        }
        unawaited(_publishDeafenedAttribute());
        _subscriptions.clearPendingForRoom(_lkRoom);
        _subscriptions.syncAll();
      case lk.RoomDisconnectedEvent(:final reason):
        if (reason != lk.DisconnectReason.clientInitiated && _state.isActive) {
          unawaited(
            _failCall(_l10n().voiceErrorSfuDisconnected('${reason?.name}')),
          );
          return;
        }
      case lk.ParticipantConnectedEvent(:final participant):
        _subscriptions.syncParticipant(_lkRoom, participant);
      case lk.TrackPublishedEvent(:final participant, :final publication):
        _subscriptions.syncPublication(_lkRoom, participant, publication);
      case lk.TrackUnpublishedEvent(:final publication):
      case lk.TrackUnsubscribedEvent(:final publication):
        _subscriptions.forgetPendingSid(publication.sid);
      case lk.TrackSubscribedEvent(
        :final participant,
        :final publication,
        :final track,
      ):
        _subscriptions.forgetPendingSid(publication.sid);
        if (track is lk.RemoteAudioTrack) {
          log('voice').info(
            'プライマリ SFU の音声トラックを購読: '
            'identity=${participant.identity} source=${publication.source.name}',
          );
          unawaited(
            _applyRemoteAudio(
              participant.identity,
              track,
              source: publication.source,
            ),
          );
        } else if (track is lk.RemoteVideoTrack) {
          log('voice').info(
            'プライマリ SFU の映像トラックを購読: '
            'identity=${participant.identity} source=${publication.source.name}',
          );
        }
        _subscriptions.syncPublication(_lkRoom, participant, publication);
      case lk.TrackE2EEStateEvent(:final participant, :final state):
        if (state != lk.E2EEState.kOk && state != lk.E2EEState.kNew) {
          log('voice').warning(
            'プライマリ SFU E2EE 状態: identity=${participant.identity} state=${state.name}',
          );
        }
      default:
        break;
    }
    _rebuildParticipants();
  }

  /// テスト用: 受信したリモート音声トラックへのミュート・音量・RNNoise 適用を直接実行する。
  @visibleForTesting
  Future<void> applyRemoteAudioForTest(
    String identity,
    lk.RemoteAudioTrack track, {
    required lk.TrackSource source,
  }) => _applyRemoteAudio(identity, track, source: source);

  Future<void> _applyRemoteAudio(
    String identity,
    lk.RemoteAudioTrack track, {
    required lk.TrackSource source,
  }) async {
    try {
      final participantKey = _keyForIdentity(identity);
      if (source == lk.TrackSource.screenShareAudio) {
        final streamId = '$participantKey|${VoiceVideoSource.screenShare.name}';
        if (_deafened ||
            !_subscriptions.watchedStreamIds.contains(streamId) ||
            _audioPreferences.isStreamAudioMuted(streamId)) {
          track.mediaStreamTrack.enabled = false;
          await track.disable();
          await _applyRemoteVolume(0, track.mediaStreamTrack);
        } else {
          track.mediaStreamTrack.enabled = true;
          await track.enable();
          final v =
              _audioPreferences.streamAudioVolume(streamId) ??
              kDefaultParticipantVolume;
          await _applyRemoteVolume(v, track.mediaStreamTrack);
        }
        return;
      }
      if (_deafened) {
        track.mediaStreamTrack.enabled = false;
        await track.disable();
        await _applyRemoteVolume(0, track.mediaStreamTrack);
      } else {
        track.mediaStreamTrack.enabled = true;
        await track.enable();
        final v = _audioPreferences.participantVolume(participantKey);
        final userId = voice_identity.userIdFromParticipantKey(participantKey);
        final nsEnabled = effectiveParticipantNoiseSuppression(userId);
        await _applyRemoteMicAudioProcessing(
          track.mediaStreamTrack,
          volume: v ?? kDefaultParticipantVolume,
          noiseSuppression: nsEnabled,
        );
      }
    } on Object {
      // 破棄済みのトラックなど。
    }
  }

  Future<void> _applyRemoteMicAudioProcessing(
    rtc.MediaStreamTrack mediaTrack, {
    required double? volume,
    required bool noiseSuppression,
  }) async {
    final effectiveVolume = volume ?? kDefaultParticipantVolume;
    try {
      await _applyRemoteNoiseSuppression(
        noiseSuppression,
        mediaTrack,
        volume: effectiveVolume,
      );
    } on Object {
      // 非対応または破棄済み。
    }
    if (!noiseSuppression && volume != null) {
      try {
        await _applyRemoteVolume(volume, mediaTrack);
      } on Object {
        // 非対応または破棄済み。
      }
    }
  }

  /// LiveKit の参加者 ID（`<user_id>:<device_id>` または MSC4195 ハッシュ化 ID）を
  /// VoiceParticipant.key に変換する。
  String _keyForIdentity(
    String identity, [
    Iterable<RtcCallMembership>? memberships,
  ]) => voice_identity.resolveIdentityKey(
    identity,
    memberships ?? _session?.memberships ?? const [],
  );

  /// LiveKit の参加者 ID をメンバーシップ一覧から VoiceParticipant.key に解決する。
  static String resolveIdentityKey(
    String identity,
    Iterable<RtcCallMembership> memberships,
  ) => voice_identity.resolveIdentityKey(identity, memberships);

  /// `@user:server:DEVICE` を分解する（デバイス ID は最後の `:` 以降）。
  static ({String userId, String deviceId})? parseLegacyIdentity(
    String identity,
  ) => voice_identity.parseLegacyIdentity(identity);

  /// ハッシュ化 ID ベースだった配信 ID を、メンバーシップ解決後の正規 ID へ移行する。
  static String migrateStreamId(
    String streamId,
    Map<String, String> identityMap,
  ) => voice_identity.migrateStreamId(streamId, identityMap);

  // ===================================================================
  // 参加者一覧
  // ===================================================================

  void _rebuildParticipants() {
    final room = _room;
    if (room == null || !_state.isActive) return;
    final prevWatched = Set<String>.of(_subscriptions.watchedStreamIds);
    final prevFocused = _subscriptions.focusedStreamId;
    final memberships = _session?.memberships ?? const <RtcCallMembership>[];
    final identityMap = voice_identity.buildIdentityKeyMap(memberships);
    // メンバーシップ遅延到着でハッシュ化 ID が解決された場合、配信ミュート・音量・視聴・選択状態を引き継ぐ。
    if (identityMap.isNotEmpty) {
      migrateStreamAudioKeys(identityMap);
      _subscriptions.migrateWatchedIds(identityMap);
    }
    final cameraTrack = _camera.track;
    final screenShareTrack = _screenShare.track;
    final output = _participantBuilder.build(
      VoiceParticipantBuildInput(
        room: room,
        lkRooms: _allLkRooms,
        primaryLkRoom: _lkRoom,
        memberships: memberships,
        ownUserId: client.userID,
        ownDeviceId: client.deviceID,
        selfMuted: _selfMuted,
        deafened: _deafened,
        transmitting: _state.transmitting,
        lastLevelDb: _micMeter.lastLevelDb,
        vadThresholdDb: _settings.vadThresholdDb,
        cameraFacing: _camera.facing,
        localCameraTrack: cameraTrack,
        localCameraPublicationSid: cameraTrack == null
            ? null
            : _camera.publicationSidFor(cameraTrack),
        localCameraStreamId: _localCameraStreamId,
        localScreenShareTrack: screenShareTrack,
        localScreenSharePublicationSid: screenShareTrack == null
            ? null
            : _screenShare.publicationSidFor(screenShareTrack),
        localScreenShareStreamId: _localScreenShareStreamId,
        participantVolume: (key) => _audioPreferences.participantVolume(key),
        effectiveNoiseSuppression: effectiveParticipantNoiseSuppression,
        isStreamAudioMuted: (streamId) =>
            _audioPreferences.isStreamAudioMuted(streamId),
        streamAudioVolumeOrDefault: (streamId) =>
            _audioPreferences.streamAudioVolume(streamId) ??
            kDefaultParticipantVolume,
        deafenedAttributeValue: deafenedAttribute,
      ),
    );
    _videoTracks
      ..clear()
      ..addAll(output.videoTracks);
    final out = output.participants;
    final streams = output.videoStreams;
    _subscriptions.pruneToActive(output.activeStreamIds);
    if (!voiceSetEquals(_subscriptions.watchedStreamIds, prevWatched) ||
        _subscriptions.focusedStreamId != prevFocused) {
      _syncTrackSubscriptions();
    }

    final participantsUnchanged = voiceListEquals(out, _state.participants);
    final streamsUnchanged = voiceListEquals(streams, _state.videoStreams);
    final watchedUnchanged = voiceSetEquals(
      _subscriptions.watchedStreamIds,
      _state.watchedStreamIds,
    );
    final focusUnchanged =
        _subscriptions.focusedStreamId == _state.focusedStreamId;
    final cameraEnabled = _camera.isActive;
    final cameraBusy = _camera.busy;
    final cameraFacing = _camera.facing;
    final screenShareEnabled = _screenShare.isSharing;
    final screenShareBusy = _screenShare.busy;
    final screenShareSourceName = _screenShare.sourceName;
    // カメラと画面共有の配信状態（busy・有効・共有元名）が変わったか。
    final broadcastUnchanged =
        cameraEnabled == _state.cameraEnabled &&
        cameraBusy == _state.cameraBusy &&
        cameraFacing == _state.cameraFacing &&
        screenShareEnabled == _state.screenShareEnabled &&
        screenShareBusy == _state.screenShareBusy &&
        screenShareSourceName == _state.screenShareSourceName;
    if (participantsUnchanged &&
        streamsUnchanged &&
        watchedUnchanged &&
        focusUnchanged &&
        broadcastUnchanged) {
      return;
    }
    _emit(
      _state.copyWith(
        participants: List.unmodifiable(out),
        videoStreams: List.unmodifiable(streams),
        watchedStreamIds: Set.unmodifiable(_subscriptions.watchedStreamIds),
        focusedStreamId: _subscriptions.focusedStreamId,
        clearFocusedStreamId: _subscriptions.focusedStreamId == null,
        cameraEnabled: cameraEnabled,
        cameraBusy: cameraBusy,
        cameraFacing: cameraFacing,
        screenShareEnabled: screenShareEnabled,
        screenShareBusy: screenShareBusy,
        screenShareSourceName: screenShareSourceName,
        clearScreenShareSourceName: screenShareSourceName == null,
      ),
    );
    if (!participantsUnchanged && !_roomChanged.isClosed) {
      _roomChanged.add(room.id);
    }
  }

  /// サイドバー用: [room] の通話参加者。
  ///
  /// 自分が参加中のルームなら LiveKit の情報で補完した一覧、それ以外はルーム状態の
  /// メンバーシップから作った一覧（発話中などは分からない）を返す。
  List<VoiceParticipant> roomParticipants(Room room) {
    if (_state.isActive && _state.roomId == room.id) {
      return _state.participants;
    }
    return _participantBuilder.buildRoomParticipants(
      room: room,
      memberships: sessions.sessionFor(room).memberships,
      ownUserId: client.userID,
      ownDeviceId: client.deviceID,
      participantVolume: (key) => _audioPreferences.participantVolume(key),
      effectiveNoiseSuppression: effectiveParticipantNoiseSuppression,
    );
  }

  /// 通話が行われている（参加者が 1 人以上いる）ルームの ID。
  Set<String> get activeCallRoomIds => sessions.activeCalls.keys.toSet();

  // ===================================================================
  // ミュート・スピーカーミュート・PTT・音量
  // ===================================================================

  Future<void> setMuted(bool muted) async {
    _selfMuted = muted;
    if (!muted && _deafened) {
      // Discord と同じく、スピーカーミュート中にマイクを戻したら両方解除する。
      await setDeafened(false);
      return;
    }
    _emit(_state.copyWith(selfMuted: muted));
    await _applyTransmit();
    await _micMeter.update();
    _rebuildParticipants();
  }

  Future<void> setDeafened(bool deafened) async {
    _deafened = deafened;
    _emit(_state.copyWith(selfMuted: _selfMuted, selfDeafened: deafened));
    for (final r in _allLkRooms) {
      for (final p in r.remoteParticipants.values) {
        for (final pub in p.audioTrackPublications) {
          final t = pub.track;
          if (t != null) {
            await _applyRemoteAudio(p.identity, t, source: pub.source);
          }
        }
      }
    }
    _syncTrackSubscriptions();
    await _publishDeafenedAttribute();
    await _applyTransmit();
    await _micMeter.update();
    _rebuildParticipants();
  }

  Future<void> _publishDeafenedAttribute() async {
    final local = _lkRoom?.localParticipant;
    if (local == null) return;
    try {
      await local.setAttributes({
        deafenedAttribute: _deafened ? 'true' : 'false',
      });
    } on Object {
      // JWT に属性更新の権限が無い場合は共有できないだけ。
    }
  }

  /// PTT キーの押下状態。入力モードが PTT のときだけ送信に影響する。
  void setPttPressed(bool pressed) {
    if (_pttPressed == pressed) return;
    _pttPressed = pressed;
    _emit(_state.copyWith(pttPressed: pressed));
    unawaited(_applyTransmit());
  }

  /// 参加者ごとの再生音量（0.0〜2.0、1.0 = 100%）。マイク音声のみを対象とする。
  Future<void> setParticipantVolume(
    String userId,
    String deviceId,
    double volume,
  ) async {
    final v = clampParticipantVolume(volume);
    final key = '$userId|$deviceId';
    _audioPreferences.setParticipantVolume(key, v);
    if (!_deafened) {
      for (final r in _allLkRooms) {
        for (final p in r.remoteParticipants.values) {
          if (_keyForIdentity(p.identity) != key) continue;
          for (final pub in p.audioTrackPublications) {
            if (pub.source == lk.TrackSource.screenShareAudio) continue;
            final t = pub.track;
            if (t == null) continue;
            try {
              await _applyRemoteVolume(v, t.mediaStreamTrack);
            } on Object {
              // 非対応のプラットフォーム。
            }
          }
        }
      }
    }
    _rebuildParticipants();
  }

  /// 指定ユーザーに対する実効ノイズ除去設定（個別設定 > 全ユーザー既定値）。
  bool effectiveParticipantNoiseSuppression(String userId) =>
      _audioPreferences.participantNsOverride(userId) ??
      _settings.defaultRemoteNoiseSuppression;

  /// ユーザー単位のノイズ除去（RNNoise）を切り替える。マイク音声のみを対象とする。
  Future<void> setParticipantNoiseSuppression(
    String userId,
    String deviceId,
    bool enabled,
  ) async {
    _audioPreferences.updateParticipantNsOverride(
      userId,
      enabled,
      defaultValue: _settings.defaultRemoteNoiseSuppression,
    );
    if (!_deafened) {
      await _applyNoiseSuppressionToUserRooms(userId);
    }
    _rebuildParticipants();
  }

  /// 保存済みのユーザー別ノイズ除去オーバーライドを復元する。
  Future<void> restoreParticipantNoiseSuppressionPreferences() =>
      _audioPreferences.restoreParticipantNoiseSuppressionPreferences();

  Future<void> _applyNoiseSuppressionToUserRooms(String userId) async {
    final nsEnabled = effectiveParticipantNoiseSuppression(userId);
    for (final r in _allLkRooms) {
      for (final p in r.remoteParticipants.values) {
        final participantKey = _keyForIdentity(p.identity);
        if (voice_identity.userIdFromParticipantKey(participantKey) != userId) {
          continue;
        }
        final v = _audioPreferences.participantVolume(participantKey);
        for (final pub in p.audioTrackPublications) {
          if (pub.source == lk.TrackSource.screenShareAudio) continue;
          final t = pub.track;
          if (t == null) continue;
          await _applyRemoteMicAudioProcessing(
            t.mediaStreamTrack,
            volume: v,
            noiseSuppression: nsEnabled,
          );
        }
      }
    }
  }

  Future<void> _applyNoiseSuppressionToAllRooms() async {
    if (_deafened) return;
    for (final r in _allLkRooms) {
      for (final p in r.remoteParticipants.values) {
        final participantKey = _keyForIdentity(p.identity);
        final userId = voice_identity.userIdFromParticipantKey(participantKey);
        final v = _audioPreferences.participantVolume(participantKey);
        final nsEnabled = effectiveParticipantNoiseSuppression(userId);
        for (final pub in p.audioTrackPublications) {
          if (pub.source == lk.TrackSource.screenShareAudio) continue;
          final t = pub.track;
          if (t == null) continue;
          await _applyRemoteMicAudioProcessing(
            t.mediaStreamTrack,
            volume: v,
            noiseSuppression: nsEnabled,
          );
        }
      }
    }
  }

  /// 参加者マイク音声トラックを購読すべきかを返す。
  @visibleForTesting
  static bool shouldSubscribeParticipantAudio({required bool deafened}) =>
      voice_track_subscriptions.shouldSubscribeParticipantAudio(
        deafened: deafened,
      );

  /// 指定の配信映像トラックを購読すべきかを返す。
  @visibleForTesting
  static bool shouldSubscribeStreamVideo({
    required String streamId,
    required Set<String> watchedStreamIds,
  }) => voice_track_subscriptions.shouldSubscribeStreamVideo(
    streamId: streamId,
    watchedStreamIds: watchedStreamIds,
  );

  /// 指定の配信音声トラック（`screenShareAudio`）を購読すべきかを返す。
  @visibleForTesting
  static bool shouldSubscribeStreamAudio({
    required String streamId,
    required Set<String> watchedStreamIds,
    required bool deafened,
    required bool muted,
  }) => voice_track_subscriptions.shouldSubscribeStreamAudio(
    streamId: streamId,
    watchedStreamIds: watchedStreamIds,
    deafened: deafened,
    muted: muted,
  );

  /// スピーカーミュート中は音声トラックを購読せず、配信映像・配信音声は視聴中のものだけ購読する。
  void _syncTrackSubscriptions() => _subscriptions.syncAll();

  /// 指定した配信の視聴（購読）を開始する（拡大表示には切り替えない）。
  void watchStream(String streamId) {
    if (!_state.videoStreams.any((s) => s.streamId == streamId)) return;
    if (_subscriptions.watchedStreamIds.contains(streamId)) return;
    _subscriptions.addLocalWatch(streamId);
    _emit(
      _state.copyWith(
        watchedStreamIds: Set.unmodifiable(_subscriptions.watchedStreamIds),
      ),
    );
    _subscriptions.syncAll();
  }

  /// 指定した配信の視聴（購読）を終了する。拡大表示中だった場合は解除する。
  void unwatchStream(String streamId) {
    final removed = _subscriptions.watchedStreamIds.contains(streamId);
    final clearedFocus = _subscriptions.focusedStreamId == streamId;
    if (!removed && !clearedFocus) return;
    _subscriptions.removeLocalWatch(streamId);
    _emit(
      _state.copyWith(
        watchedStreamIds: Set.unmodifiable(_subscriptions.watchedStreamIds),
        clearFocusedStreamId: clearedFocus,
      ),
    );
    _subscriptions.syncAll();
  }

  /// メインステージに拡大表示する配信を選択する（null で小画面モードへ戻す）。
  ///
  /// 未視聴の配信を指定した場合は自動的に視聴（購読）も開始する。
  /// null を指定した場合は拡大表示のみ解除し、視聴（購読）は継続する。
  void setFocusedStream(String? streamId) {
    if (streamId != null &&
        !_state.videoStreams.any((s) => s.streamId == streamId)) {
      return;
    }
    final addedWatch =
        streamId != null && !_subscriptions.watchedStreamIds.contains(streamId);
    if (_subscriptions.focusedStreamId == streamId && !addedWatch) return;
    if (addedWatch) _subscriptions.addLocalWatch(streamId);
    _subscriptions.setFocusedId(streamId);
    _emit(
      _state.copyWith(
        watchedStreamIds: addedWatch
            ? Set.unmodifiable(_subscriptions.watchedStreamIds)
            : null,
        focusedStreamId: streamId,
        clearFocusedStreamId: streamId == null,
      ),
    );
    if (addedWatch) _subscriptions.syncAll();
  }

  /// 配信 ID に対応する映像トラックを返す（UI の VideoTrackRenderer 用）。
  lk.VideoTrack? videoTrackFor(String streamId) => _videoTracks[streamId];

  /// 保存済みの配信音声設定（音量・ローカルミュート）を復元する。
  ///
  /// 既に購読中の画面共有音声があれば再適用し、参加者一覧にも反映する。
  /// 復元の完了前にユーザーが操作した設定は上書きしない。
  Future<void> restoreStreamAudioPreferences() =>
      _audioPreferences.restoreStreamAudioPreferences();

  /// メンバーシップ遅延到着でハッシュ化 ID が解決されたときに、
  /// 配信音声のミュート・音量・操作履歴を正規キーへ移行する。
  @visibleForTesting
  void migrateStreamAudioKeys(Map<String, String> identityMap) {
    final migrated = _audioPreferences.migrateStreamAudioKeys(identityMap);
    if (migrated.isNotEmpty) {
      for (final streamId in migrated) {
        unawaited(_applyStreamAudioToRooms(streamId));
      }
      _syncTrackSubscriptions();
    }
  }

  /// 配信（画面共有）の独立音声トラックのみをローカルミュート／解除する。
  ///
  /// 配信者のマイク音声（`TrackSource.microphone`）には影響しない。
  Future<void> setStreamAudioMuted(String streamId, bool muted) async {
    _audioPreferences.setStreamAudioMuted(streamId, muted);
    await _applyStreamAudioToRooms(streamId);
    _syncTrackSubscriptions();
    _rebuildParticipants();
  }

  /// 配信（画面共有）の独立音声トラックの再生音量（0.0〜2.0、1.0 = 100%）を設定する。
  ///
  /// 配信者のマイク音声（`TrackSource.microphone`）には影響しない。
  Future<void> setStreamAudioVolume(String streamId, double volume) async {
    _audioPreferences.setStreamAudioVolume(
      streamId,
      clampParticipantVolume(volume),
    );
    await _applyStreamAudioToRooms(streamId);
    _rebuildParticipants();
  }

  Future<void> _applyStreamAudioToRooms(String streamId) async {
    final suffix = '|${VoiceVideoSource.screenShare.name}';
    if (!streamId.endsWith(suffix)) return;
    final participantKey = streamId.substring(
      0,
      streamId.length - suffix.length,
    );
    for (final r in _allLkRooms) {
      for (final p in r.remoteParticipants.values) {
        if (_keyForIdentity(p.identity) != participantKey) continue;
        for (final pub in p.audioTrackPublications) {
          if (pub.source != lk.TrackSource.screenShareAudio) continue;
          final t = pub.track;
          if (t != null) {
            await _applyRemoteAudio(p.identity, t, source: pub.source);
          }
        }
      }
    }
  }

  bool _gateOpen() => _settings.inputMode == VoiceInputMode.vad
      ? _micMeter.vadGateOpen
      : _pttPressed;

  /// ミュート・VAD・PTT を送信トラックに反映する。
  Future<void> _applyTransmit() async {
    final effectiveMuted = _selfMuted || _deafened;
    final gateOpen = _gateOpen();
    final track = _micTrack;
    if (track != null) {
      try {
        if (effectiveMuted) {
          if (!track.muted) await track.mute();
        } else {
          if (track.muted) {
            await track.unmute();
            if (_state.e2ee) await _applyOwnKeyIndex();
          }
          track.mediaStreamTrack.enabled = gateOpen;
        }
      } on Object catch (e) {
        // トラックが破棄された直後など。
        log('voice').fine('送信トラックの更新をスキップ: $e');
      }
    }
    final transmitting =
        track != null &&
        _state.status != VoiceConnectionStatus.disconnected &&
        !effectiveMuted &&
        gateOpen;
    if (transmitting != _state.transmitting) {
      log('voice').fine(
        '送信状態変更: transmitting=$transmitting mode=${_settings.inputMode.name} '
        'gateOpen=$gateOpen muted=$effectiveMuted',
      );
      _emit(_state.copyWith(transmitting: transmitting));
      _rebuildParticipants();
    }
  }

  // ===================================================================
  // ローカルカメラ配信
  // ===================================================================

  /// カメラ向きを LiveKit の [lk.CameraPosition] へ変換する。
  static lk.CameraPosition toLivekitCameraPosition(VoiceCameraFacing facing) =>
      VoiceCameraController.toLivekitCameraPosition(facing);

  /// テスト用: 接続済み扱いの LiveKit ルームを差し込む。
  ///
  /// 本番経路からは呼ばない。`_connect` を通さずにカメラ・画面共有の制御だけを検証する
  /// ためのシーム。[matrixRoom] を渡すと参加者一覧・映像配信一覧まで構築される。
  @visibleForTesting
  void debugAttachLkRoomForCameraTest(
    lk.Room room, {
    VoiceConnectionStatus status = VoiceConnectionStatus.connected,
    Room? matrixRoom,
  }) {
    _lkRoom = room;
    _room = matrixRoom;
    _emit(_state.copyWith(status: status, roomId: '!camera-test:example.org'));
  }

  /// テスト用: 接続状態だけを変更する（再接続中の停止処理の検証用）。
  @visibleForTesting
  void debugSetConnectionStatusForCameraTest(VoiceConnectionStatus status) =>
      _emit(_state.copyWith(status: status));

  /// カメラ配信を開始（true）／停止（false）する。
  ///
  /// 開始は接続済みのときだけ行い、未接続・再接続中なら何もしない（例外にしない）。
  /// 停止は再接続中でも実行し、端末のカメラを確実に解放する。開始に失敗しても
  /// 通話は切断せず、[VoiceCameraException] を投げて呼び出し側が通知できるようにする。
  /// 開始・停止は直列に処理し、処理中は [VoiceCallState.cameraBusy] を立てる。
  Future<void> setCameraEnabled(bool enabled) => _camera.setEnabled(enabled);

  /// 配信中カメラを前面／背面へ切り替える。
  ///
  /// カメラ未起動・未接続・切替先が設定で無効なら何もしない。
  Future<void> switchCamera() => _camera.switchCamera();

  /// テスト用: 進行中・予約済みのカメラ操作が終わるまで待つ。
  @visibleForTesting
  Future<void> waitForCameraOperations() => _camera.waitForOperations();

  /// カメラ権限拒否とみなせる例外か。
  ///
  /// flutter_webrtc の `getUserMedia` は `PlatformException` を握りつぶして
  /// `"Unable to getUserMedia: DOMException, NotAllowedError"` のような **String** を
  /// throw することがあるため、文字列表現も併せて判定する。
  @visibleForTesting
  static bool isCameraPermissionDenied(Object error) =>
      VoiceCameraController.isCameraPermissionDenied(error);

  // ===================================================================
  // ローカル画面共有配信
  // ===================================================================

  /// 画面共有のキャプチャ元（モニター・ウィンドウ）を列挙する。
  ///
  /// 非対応プラットフォームでは空リストが返る。列挙に失敗した場合は
  /// [VoiceScreenShareException]（unavailable）を投げ、通話は継続する。
  Future<List<VoiceScreenShareSource>> listScreenShareSources() =>
      _screenShare.listSources();

  /// OS のネイティブポータル（Wayland）で画面共有トラックを事前取得する。
  ///
  /// まだ LiveKit へ publish せず、呼び出し側（ダイアログ）がプレビュー確認や
  /// ビットレート調整を終えてから [startPreparedScreenShare] で公開する。
  /// キャンセル時は必ず [discardPreparedScreenShare] を呼ぶこと。
  Future<PreparedScreenShare> prepareScreenShare({String sourceId = '0'}) =>
      _screenShare.prepare(sourceId: sourceId);

  /// [prepareScreenShare] で取得した未公開の画面共有トラックを破棄する。
  Future<void> discardPreparedScreenShare(PreparedScreenShare prepared) =>
      _screenShare.discardPrepared(prepared);

  /// [prepareScreenShare] で取得済みの画面共有を公開する。
  ///
  /// 未接続・再接続中・共有中・処理中などで公開できない場合は、[prepared] の
  /// トラックをここで解放してリークを防ぐ。
  Future<void> startPreparedScreenShare(
    PreparedScreenShare prepared, {
    String? sourceName,
  }) => _screenShare.startPrepared(prepared, sourceName: sourceName);

  /// 画面共有を開始する。
  ///
  /// 開始は接続済みのときだけ行い、未接続・再接続中なら何もしない（例外にしない）。
  /// 既に共有中・開始処理中でも何もしない。開始に失敗しても通話は切断せず、
  /// [VoiceScreenShareException] を投げて呼び出し側が通知できるようにする。
  Future<void> startScreenShare({
    required String sourceId,
    String? sourceName,
  }) => _screenShare.start(sourceId: sourceId, sourceName: sourceName);

  /// WHIP（OBS 入力）で画面共有を開始する。
  ///
  /// リレー由来の映像・音声トラックをパススルー配信する。開始条件と失敗時の
  /// 挙動は [startScreenShare] と同じ。
  Future<void> startWhipScreenShare(
    WhipScreenShareSource source, {
    String? sourceName,
  }) => _screenShare.startWhip(source: source, sourceName: sourceName);

  /// 画面共有を停止する。
  ///
  /// 共有中でも開始処理中でもないときは何もしない。停止は再接続中でも実行し、
  /// キャプチャを確実に解放する。
  Future<void> stopScreenShare() => _screenShare.stop();

  /// テスト用: 進行中・予約済みの画面共有操作が終わるまで待つ。
  @visibleForTesting
  Future<void> waitForScreenShareOperations() =>
      _screenShare.waitForOperations();

  /// 画面共有の取得失敗を [VoiceScreenShareErrorCode] へ分類する。
  ///
  /// flutter_webrtc は `getUserMedia` の失敗を `PlatformException` ではなく
  /// `"Unable to getUserMedia: DOMException, NotAllowedError"` のような **String** で
  /// throw することがあるため、文字列表現も併せて判定する（カメラと同じ扱い）。
  /// ユーザーがピッカーを取り消した場合の [VoiceScreenShareErrorCode.cancelled] は
  /// キャプチャ開始前に分かるので、UI 側（ピッカー）が付ける。
  @visibleForTesting
  static VoiceScreenShareErrorCode classifyScreenShareCaptureError(
    Object error,
  ) => VoiceScreenShareController.classifyScreenShareCaptureError(error);

  // ===================================================================
  // 設定
  // ===================================================================

  MvAudioCaptureOptions _captureOptions() =>
      buildAudioCaptureOptions(_settings);

  bool _updatingSettings = false;
  AudioSettings? _pendingSettings;

  /// 設定を反映する（保存は呼び出し側で AudioSettingsStore を使う）。
  ///
  /// 連続呼び出し（スライダーのドラッグ等）による `restartTrack` やメーター再起動の
  /// 並行競合を防ぐため、実行中は最新の設定を保留して直列に適用する。
  Future<void> updateSettings(AudioSettings next) async {
    _pendingSettings = next;
    if (_updatingSettings) return;
    _updatingSettings = true;
    try {
      while (_pendingSettings != null) {
        final target = _pendingSettings!;
        _pendingSettings = null;
        await _applySettings(target);
      }
    } finally {
      _updatingSettings = false;
    }
  }

  Future<void> _applySettings(AudioSettings next) async {
    final prev = _settings;
    final prevOpts = buildAudioCaptureOptions(prev);
    final nextOpts = buildAudioCaptureOptions(next);
    _settings = next;
    _micMeter.vadThresholdDb = next.vadThresholdDb;
    final gainChanged = prev.inputGainDb != next.inputGainDb;
    final capturerModeSwitched =
        rnnoiseDisablesAec &&
        (prevOpts.usesCustomCapturer != nextOpts.usesCustomCapturer);
    final captureChanged =
        prev.inputDeviceId != next.inputDeviceId ||
        prev.noiseSuppressionMode != next.noiseSuppressionMode ||
        prev.echoCancellation != next.echoCancellation ||
        prev.autoGainControl != next.autoGainControl ||
        capturerModeSwitched;
    if (captureChanged) {
      final lkRoom = _lkRoom;
      final inputId = next.inputDeviceId;
      if (lkRoom != null && inputId != null) {
        final dev = await _findDevice(inputId, input: true);
        if (dev != null) await lkRoom.setAudioInputDevice(dev);
      }
      final track = _micTrack;
      if (track != null && !track.muted) {
        try {
          await track.restartTrack(nextOpts);
          if (identical(_micTrack, track)) {
            // 新トラックは enabled=true で開始されるため、ゲート状態を即時反映して音漏れを防ぐ。
            track.mediaStreamTrack.enabled =
                !(_selfMuted || _deafened) && _gateOpen();
            if (_state.e2ee) await _applyOwnKeyIndex();
          }
        } on Object catch (e) {
          // 失敗したら次のミュート解除で新しい設定が使われる。
          log('voice').warning('マイクトラックの再起動に失敗しました', e);
        }
      } else if (track != null) {
        track.currentOptions = nextOpts;
      }
      await _micMeter.restart();
    } else if (gainChanged &&
        (nextOpts.usesCustomCapturer ||
            (rnnoiseSupported && !rnnoiseDisablesAec))) {
      // ミュート解除時の restartTrack で旧ゲインへ巻き戻らないよう currentOptions も同期する。
      _micTrack?.currentOptions = nextOpts;
      // カスタムキャプチャまたは Android の Capture Post-Processing 稼働中なら
      // トラック再起動なしでリアルタイムにゲインを反映。
      await rtc.Helper.setMicInputGain(nextOpts.inputGainDb);
    }
    if (prev.outputDeviceId != next.outputDeviceId) {
      final outId = next.outputDeviceId;
      final dev = outId == null ? null : await _findDevice(outId, input: false);
      if (dev != null) {
        final rooms = _allLkRooms.toList();
        if (rooms.isNotEmpty) {
          for (final r in rooms) {
            await r.setAudioOutputDevice(dev);
          }
        } else {
          await lk.Hardware.instance.selectAudioOutput(dev);
        }
      }
    }
    if (prev.inputMode != next.inputMode) {
      _micMeter.resetGate();
      _emit(_state.copyWith(inputMode: next.inputMode));
    }
    if (prev.defaultRemoteNoiseSuppression !=
        next.defaultRemoteNoiseSuppression) {
      await _applyNoiseSuppressionToAllRooms();
      _rebuildParticipants();
    }
    await _applyTransmit();
    await _micMeter.update();
  }

  bool _updatingBroadcastSettings = false;
  BroadcastSettings? _pendingBroadcastSettings;

  /// 配信設定を反映する（保存は呼び出し側で BroadcastSettingsStore を使う）。
  ///
  /// 連続呼び出しを直列化し、実行中は最新の設定を保留する。
  Future<void> updateBroadcastSettings(BroadcastSettings next) async {
    _pendingBroadcastSettings = next;
    if (_updatingBroadcastSettings) return;
    _updatingBroadcastSettings = true;
    try {
      while (_pendingBroadcastSettings != null) {
        final target = _pendingBroadcastSettings!;
        _pendingBroadcastSettings = null;
        await _applyBroadcastSettings(target);
      }
    } finally {
      _updatingBroadcastSettings = false;
    }
  }

  Future<void> _applyBroadcastSettings(BroadcastSettings next) async {
    final prev = _broadcastSettings;
    _broadcastSettings = next;
    // 配信中・開始処理中のカメラが無効化されたら、勝手に別の向きへ切り替えず停止する。
    final activeCameraFacing = _camera.activeOrStartingFacing;
    if (activeCameraFacing != null &&
        !next.isCameraFacingEnabled(activeCameraFacing)) {
      // 配信設定の反映（および呼び出し元）をカメラ停止待ちで遅らせない。
      // 停止要求は同期的に立ち、実際の解放はカメラ操作の直列キューで進む。
      unawaited(
        setCameraEnabled(false).catchError((Object e, StackTrace s) {
          log('voice').warning('カメラの自動停止に失敗しました', e, s);
        }),
      );
    }
    // 画面共有中にフレームレート・ビットレートが変わったら、次回の開始を待たずに
    // 送信エンコーディングへ即時反映する。ただしネイティブのキャプチャ FPS は
    // 開始時に固定されるため、フレームレートは開始時の値以下への引き下げのみ効く。
    // 解像度・システム音声の有無・カーソル表示・FPS の引き上げは次回開始時に反映される。
    if (_screenShare.isSharing &&
        (prev.screenShareFps != next.screenShareFps ||
            prev.screenShareBitrateKbps != next.screenShareBitrateKbps)) {
      await _screenShare.applyEncoding(next);
    }
  }

  Future<lk.MediaDevice?> _findDevice(String id, {required bool input}) async {
    if (!audioBackendAvailable) return null;
    final list = input
        ? await lk.Hardware.instance.audioInputs()
        : await lk.Hardware.instance.audioOutputs();
    for (final d in list) {
      if (d.deviceId == id) return d;
    }
    return null;
  }

  /// 入出力デバイスの一覧。
  Future<List<VoiceAudioDevice>> listAudioDevices() async {
    if (!audioBackendAvailable) return const [];
    final all = await lk.Hardware.instance.enumerateDevices();
    return [
      for (final d in all)
        if (d.kind == 'audioinput' || d.kind == 'audiooutput')
          VoiceAudioDevice(
            id: d.deviceId,
            label: d.label,
            isInput: d.kind == 'audioinput',
          ),
    ];
  }

  /// デバイスの抜き差し。
  Stream<void> get audioDevicesChanged => audioBackendAvailable
      ? lk.Hardware.instance.onDeviceChange.stream.map((_) {})
      : const Stream<void>.empty();

  // ===================================================================
  // 入力レベル（マイクテスト・VAD）
  // ===================================================================

  /// 設定画面のマイクテストを始める（通話していなくても使える）。
  Future<void> startMicTest() => _micMeter.startMicTest();

  Future<void> stopMicTest() => _micMeter.stopMicTest();

  Future<void> dispose() async {
    _generation++;
    await _sessionsSub?.cancel();
    await _roomMemberSub?.cancel();
    // teardown の待ち時間で終了タイムアウトに巻き込まれないよう、先に書き切る。
    await _audioPreferences.flushStreamAudioSave();
    await _audioPreferences.flushParticipantNoiseSuppressionSave();
    await _teardown(sendLeave: true);
    // _teardown の update() はマイクテスト中のまま実行し、そのあとでメーターを
    // 止める（元実装と同じ順序）。
    await _micMeter.dispose();
    if (_ownsSessions) await sessions.dispose();
    await _stateController.close();
    await _roomChanged.close();
    if (_ownsHttp) _http.close();
  }
}

class _JoinCancelled implements Exception {
  const _JoinCancelled();
}
