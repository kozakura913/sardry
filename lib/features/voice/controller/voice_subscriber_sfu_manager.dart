// Multi-SFU で他参加者の音声を受信するためのサブスクライブ SFU 接続管理。

import 'dart:async';
import 'dart:typed_data';

import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:meta/meta.dart';

import '../../../core/logging.dart';
import '../rtc/call_membership.dart';
import '../rtc/key_transport.dart';
import '../rtc/livekit_token.dart';
import '../rtc/matrix_key_provider.dart';
import 'voice_audio_output_controller.dart';
import 'voice_track_utils.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// [VoiceSubscriberSfuManager.beginTeardown] が返す破棄ハンドル。
///
/// 退出時に同期的に停止した購読 SFU 接続を、後続の非同期処理で解放するために使う。
class SubscriberSfuCleanupHandle {
  SubscriberSfuCleanupHandle._(this._sub);

  final _SubscriberSfu _sub;
}

/// サブスクライブ SFU 用 LiveKit ルーム生成関数（テスト差し替え用）。
typedef SubscriberRoomFactory = lk.Room Function(lk.RoomOptions options);

/// Multi-SFU で他参加者の音声を受信するための追加 SFU 接続を管理する。
///
/// `VoiceController` のルーム・トークン・状態はコールバック経由で毎回参照し、
/// キャッシュしない（接続中に退出・再接続したときの状態と元実装のタイミングを
/// 維持するため）。
class VoiceSubscriberSfuManager {
  VoiceSubscriberSfuManager({
    required int Function() generation,
    required Room? Function() matrixRoom,
    required LivekitTokenProvider? Function() tokenProvider,
    required Set<String> Function() publishTransportKeys,
    required String? Function() ownUserId,
    required String? Function() ownDeviceId,
    required RtcEncryptionManager? Function() encryption,
    required String? Function() outputDeviceId,
    required VoiceAudioOutputController audioOutput,
    required Future<void> Function(
      String identity,
      lk.RemoteAudioTrack track, {
      required lk.TrackSource source,
    })
    applyRemoteAudio,
    required void Function(lk.RemoteTrackPublication pub) forgetPendingSid,
    required void Function(lk.Room? room) clearPendingForRoom,
    required void Function(lk.Room? room, lk.RemoteParticipant p)
    syncParticipant,
    required void Function(
      lk.Room? room,
      lk.RemoteParticipant p,
      lk.RemoteTrackPublication pub,
    )
    syncPublication,
    required void Function() syncAllSubscriptions,
    required void Function() rebuildParticipants,
    SubscriberRoomFactory? roomFactory,
    @visibleForTesting
    Future<void> Function(lk.Room room, String url, String jwt)? connectRoom,
    @visibleForTesting Duration Function(int retryCount)? retryDelay,
  }) : _generation = generation,
       _matrixRoom = matrixRoom,
       _tokenProvider = tokenProvider,
       _publishTransportKeys = publishTransportKeys,
       _ownUserId = ownUserId,
       _ownDeviceId = ownDeviceId,
       _encryption = encryption,
       _outputDeviceId = outputDeviceId,
       _audioOutput = audioOutput,
       _applyRemoteAudio = applyRemoteAudio,
       _forgetPendingSid = forgetPendingSid,
       _clearPendingForRoom = clearPendingForRoom,
       _syncParticipant = syncParticipant,
       _syncPublication = syncPublication,
       _syncAllSubscriptions = syncAllSubscriptions,
       _rebuildParticipants = rebuildParticipants,
       _roomFactory =
           roomFactory ?? ((options) => lk.Room(roomOptions: options)),
       _connectRoom = connectRoom,
       _retryDelay = retryDelay;

  final int Function() _generation;
  final Room? Function() _matrixRoom;
  final LivekitTokenProvider? Function() _tokenProvider;
  final Set<String> Function() _publishTransportKeys;
  final String? Function() _ownUserId;
  final String? Function() _ownDeviceId;
  final RtcEncryptionManager? Function() _encryption;
  final String? Function() _outputDeviceId;
  final VoiceAudioOutputController _audioOutput;
  final Future<void> Function(
    String identity,
    lk.RemoteAudioTrack track, {
    required lk.TrackSource source,
  })
  _applyRemoteAudio;
  final void Function(lk.RemoteTrackPublication pub) _forgetPendingSid;
  final void Function(lk.Room? room) _clearPendingForRoom;
  final void Function(lk.Room? room, lk.RemoteParticipant p) _syncParticipant;
  final void Function(
    lk.Room? room,
    lk.RemoteParticipant p,
    lk.RemoteTrackPublication pub,
  )
  _syncPublication;
  final void Function() _syncAllSubscriptions;
  final void Function() _rebuildParticipants;
  final SubscriberRoomFactory _roomFactory;
  final Future<void> Function(lk.Room room, String url, String jwt)?
  _connectRoom;
  final Duration Function(int retryCount)? _retryDelay;

  final Map<String, _SubscriberSfu> _subscriberSfus = {};

  /// 接続中・接続済みの購読 SFU ルーム（接続開始前・破棄済みのものは含まない）。
  Iterable<lk.Room> get rooms sync* {
    for (final s in _subscriberSfus.values) {
      if (s.room != null) yield s.room!;
    }
  }

  /// 既存配信をベースラインへ静かに取り込む途中の購読 SFU ルーム。
  ///
  /// 初回参加時（[sync] の `initialJoin: true`）の `lkRoom.connect` 完了直後まで、
  /// および再接続（切断後リトライ・自動再接続）中のルームのみを返す。
  /// 通話参加後に新しく追加された別 SFU の初回接続や、接続完了後の通常状態は含まない。
  Iterable<lk.Room> get settlingRooms sync* {
    for (final s in _subscriberSfus.values) {
      if ((s.settling || s.reconnecting) && s.room != null) {
        yield s.room!;
      }
    }
  }

  /// 現在の購読 SFU が持つ鍵プロバイダのスナップショットを返す。
  ///
  /// `_onMediaKey` の呼び出し時点で取得し、非同期の鍵適用中に接続が
  /// 追加・切断されても元の対象へ順に適用するために使う。
  List<MatrixKeyProvider> snapshotKeyProviders() => [
    for (final s in _subscriberSfus.values)
      if (s.keyProvider != null) s.keyProvider!,
  ];

  /// スナップショットした鍵プロバイダへリモート鍵を順に設定する。
  Future<void> setRemoteKeyOn(
    List<MatrixKeyProvider> providers, {
    required String participantIdentity,
    required int index,
    required Uint8List key,
  }) async {
    for (final skp in providers) {
      try {
        await skp.setKey(
          participantIdentity: participantIdentity,
          index: index,
          key: key,
        );
      } on Object catch (e) {
        log('voice').fine('サブスクライブ SFU への鍵設定をスキップ: $e');
      }
    }
  }

  /// 他参加者が publish している別 SFU（Multi-SFU）へのサブスクライブ接続を同期する。
  ///
  /// [initialJoin] が true（通話参加時の初回同期）のときに新規追加された SFU は、
  /// 参加前から配信中の映像を自動再生しないよう接続完了直後まで settling 扱いにする。
  /// 通話参加後に新しく参加した別 SFU の配信は自動視聴対象とするため false を渡す。
  void sync(
    int gen,
    List<RtcCallMembership> memberships, {
    bool initialJoin = false,
  }) {
    if (gen != _generation()) return;
    final room = _matrixRoom();
    final tokens = _tokenProvider();
    final userId = _ownUserId();
    final deviceId = _ownDeviceId();
    if (room == null || tokens == null || userId == null || deviceId == null) {
      return;
    }
    final desired = selectSubscriberTransports(
      memberships: memberships,
      ownUserId: userId,
      ownDeviceId: deviceId,
      ownTransportKeys: _publishTransportKeys(),
    );
    for (final key in _subscriberSfus.keys.toList()) {
      if (!desired.containsKey(key)) {
        unawaited(_removeSubscriberSfu(gen, key));
      }
    }
    for (final entry in desired.entries) {
      final existing = _subscriberSfus[entry.key];
      if (existing != null) {
        existing.target = entry.value;
        continue;
      }
      final sub = _SubscriberSfu(
        target: entry.value,
        suppressInitialStreams: initialJoin,
      );
      _subscriberSfus[entry.key] = sub;
      unawaited(
        _connectSubscriberSfu(gen, sub, room, tokens, userId, deviceId),
      );
    }
  }

  Future<LivekitSfuConfig> _acquireSubscriberSfuConfig({
    required RtcSubscriberTarget target,
    required LivekitTokenProvider tokens,
    required String roomId,
    required String userId,
    required String deviceId,
    required String memberId,
  }) async {
    Object? lastError;
    for (final t in target.transports) {
      // 1. livekit_service_url がある場合は OpenID フロー（/sfu/get → /get_token）
      final serviceUrl = t.livekitServiceUrl?.trim();
      if (serviceUrl != null && serviceUrl.isNotEmpty) {
        try {
          return await tokens.getSfuConfig(
            serviceUrl: serviceUrl,
            roomId: roomId,
            userId: userId,
            deviceId: deviceId,
            memberId: memberId,
          );
        } on Object catch (e) {
          lastError = e;
          log('voice').fine('リモート SFU (${target.key}) OpenID 取得に失敗、次を試行: $e');
        }
      }
      // 2. url がある場合は MSC4195 CS API フロー（相手サーバーの server_name を指定）
      final url = t.url?.trim();
      if (url != null && url.isNotEmpty) {
        try {
          return await tokens.getSfuConfigViaHomeserver(
            sfuUrl: url,
            roomId: roomId,
            memberId: memberId,
            serverName: t.serverName ?? target.ownerServerName,
          );
        } on Object catch (e) {
          lastError = e;
          log('voice').fine(
            'リモート SFU (${target.key}) CS API 取得に失敗 (server_name=${t.serverName ?? target.ownerServerName}): $e',
          );
        }
      }
    }
    throw lastError ??
        LivekitTokenException(
          'リモート SFU の JWT を取得できませんでした',
          code: LivekitTokenErrorCode.jwtUnavailable,
        );
  }

  Future<void> _connectSubscriberSfu(
    int gen,
    _SubscriberSfu sub,
    Room room,
    LivekitTokenProvider tokens,
    String userId,
    String deviceId,
  ) async {
    if (gen != _generation() || sub.disposed || sub.connecting) return;
    sub.retryTimer?.cancel();
    sub.retryTimer = null;
    final myAttempt = ++sub.attempt;
    sub.connecting = true;
    sub.settling = sub.suppressInitialStreams;
    final memberId = '$userId:$deviceId';
    lk.Room? localRoom;
    lk.EventsListener<lk.RoomEvent>? localListener;
    try {
      final target = sub.target;
      log('voice').info(
        'リモート SFU にサブスクライブ接続を開始: ${sub.key} '
        '(server=${target.ownerServerName}, transports=${target.transports.length})',
      );
      final sfu = await _acquireSubscriberSfuConfig(
        target: target,
        tokens: tokens,
        roomId: room.id,
        userId: userId,
        deviceId: deviceId,
        memberId: memberId,
      );
      if (gen != _generation() || sub.disposed) return;

      final e2ee = room.encrypted;
      final keyProvider = e2ee ? await MatrixKeyProvider.create() : null;
      if (gen != _generation() || sub.disposed) return;
      sub.keyProvider = keyProvider;

      // 既に受信済みのリモート鍵をスナップショットしてから接続前に投入する
      // （await 中の _keyRings 更新による ConcurrentModificationError を防ぐ）。
      final enc = _encryption();
      if (keyProvider != null && enc != null) {
        final existingKeys = enc.allKeys.where((u) => !u.isLocal).toList();
        for (final u in existingKeys) {
          if (gen != _generation() || sub.disposed) return;
          await keyProvider.setKey(
            participantIdentity: u.backendIdentity,
            index: u.index,
            key: u.key,
          );
        }
      }
      if (gen != _generation() || sub.disposed) return;

      final lkRoom = _roomFactory(
        lk.RoomOptions(
          adaptiveStream: true,
          // ignore: deprecated_member_use
          e2eeOptions: keyProvider == null
              ? null
              : lk.E2EEOptions(keyProvider: keyProvider.keyProvider),
        ),
      );
      localRoom = lkRoom;
      sub.room = lkRoom;
      final listener = lkRoom.createListener();
      localListener = listener;
      sub.listener = listener;
      listener.listen((event) => _onSubscriberLivekitEvent(gen, sub, event));

      if (_connectRoom != null) {
        await _connectRoom(lkRoom, sfu.url, sfu.jwt);
      } else {
        await lkRoom.connect(
          sfu.url,
          sfu.jwt,
          connectOptions: const lk.ConnectOptions(autoSubscribe: false),
        );
      }
      if (gen != _generation() || sub.disposed) {
        await _disposeSubscriberRoom(sub);
        await disposeLivekitPair(localListener, localRoom);
        return;
      }
      sub.retryCount = 0;
      if (sub.settling) {
        // 接続時点で既に存在していた配信をベースラインへ静かに取り込んだ直後に
        // settling を解除し、以降の非同期処理中に開始される新規配信は自動視聴する。
        _rebuildParticipants();
        sub.settling = false;
      }
      sub.suppressInitialStreams = false;

      for (final p in lkRoom.remoteParticipants.values) {
        for (final pub in p.audioTrackPublications) {
          if (gen != _generation() || sub.disposed) return;
          final t = pub.track;
          if (t != null) {
            await _applyRemoteAudio(p.identity, t, source: pub.source);
          }
        }
      }
      _syncAllSubscriptions();
      if (gen != _generation() || sub.disposed) return;
      await _audioOutput.applyToRoom(
        lkRoom,
        _outputDeviceId(),
        isCancelled: () => gen != _generation() || sub.disposed,
      );
      if (gen != _generation() || sub.disposed) return;
      log('voice').info('リモート SFU にサブスクライブ接続完了: ${sub.key}');
      _rebuildParticipants();
    } on Object catch (e) {
      if (gen != _generation() || sub.disposed) {
        await _disposeSubscriberRoom(sub);
        await disposeLivekitPair(localListener, localRoom);
        return;
      }
      log('voice').warning('リモート SFU (${sub.key}) への接続に失敗しました', e);
      await _disposeSubscriberRoom(sub);
      await disposeLivekitPair(localListener, localRoom);
      _scheduleSubscriberRetry(gen, sub, room, tokens, userId, deviceId);
    } finally {
      if (sub.attempt == myAttempt) {
        sub.connecting = false;
        sub.settling = false;
      }
    }
  }

  void _scheduleSubscriberRetry(
    int gen,
    _SubscriberSfu sub,
    Room room,
    LivekitTokenProvider tokens,
    String userId,
    String deviceId,
  ) {
    if (gen != _generation() || sub.disposed) return;
    final shift = sub.retryCount < 4 ? sub.retryCount : 4;
    final delaySec = (2 << shift).clamp(2, 30);
    final delay =
        _retryDelay?.call(sub.retryCount) ?? Duration(seconds: delaySec);
    sub.retryCount++;
    sub.retryTimer?.cancel();
    sub.retryTimer = Timer(delay, () {
      if (gen != _generation() || sub.disposed) return;
      unawaited(
        _connectSubscriberSfu(gen, sub, room, tokens, userId, deviceId),
      );
    });
  }

  void _onSubscriberLivekitEvent(
    int gen,
    _SubscriberSfu sub,
    lk.RoomEvent event,
  ) {
    if (gen != _generation() || sub.disposed) return;
    var clearReconnectingAfterRebuild = false;
    switch (event) {
      case lk.RoomReconnectingEvent():
      case lk.RoomAttemptReconnectEvent():
        sub.reconnecting = true;
      case lk.RoomReconnectedEvent():
        // 再接続直後の rebuild では既存配信を静かにベースライン登録するため、
        // rebuild 完了まで settling 扱いを維持する。
        sub.reconnecting = true;
        clearReconnectingAfterRebuild = true;
        _clearPendingForRoom(sub.room);
        _syncAllSubscriptions();
      case lk.RoomDisconnectedEvent(:final reason):
        sub.settling = false;
        sub.reconnecting = false;
        // connect() 中の失敗による切断は _connectSubscriberSfu の catch 側でリトライする。
        if (reason != lk.DisconnectReason.clientInitiated && !sub.connecting) {
          // 接続確立後の切断からリトライ再接続する場合は既存配信を再再生しない。
          sub.suppressInitialStreams = true;
          log('voice')
              .warning('リモート SFU (${sub.key}) から切断されました（${reason?.name}）');
          final room = _matrixRoom();
          final tokens = _tokenProvider();
          final userId = _ownUserId();
          final deviceId = _ownDeviceId();
          if (room != null &&
              tokens != null &&
              userId != null &&
              deviceId != null) {
            unawaited(() async {
              await _disposeSubscriberRoom(sub);
              _scheduleSubscriberRetry(
                gen,
                sub,
                room,
                tokens,
                userId,
                deviceId,
              );
            }());
          }
        }
      case lk.ParticipantConnectedEvent(:final participant):
        _syncParticipant(sub.room, participant);
      case lk.TrackPublishedEvent(:final participant, :final publication):
        _syncPublication(sub.room, participant, publication);
      case lk.TrackUnpublishedEvent(:final publication):
      case lk.TrackUnsubscribedEvent(:final publication):
        _forgetPendingSid(publication);
      case lk.TrackSubscribedEvent(
        :final participant,
        :final publication,
        :final track,
      ):
        _forgetPendingSid(publication);
        if (track is lk.RemoteAudioTrack) {
          log('voice').info(
            'リモート SFU (${sub.key}) の音声トラックを購読: '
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
            'リモート SFU (${sub.key}) の映像トラックを購読: '
            'identity=${participant.identity} source=${publication.source.name}',
          );
        }
        _syncPublication(sub.room, participant, publication);
      case lk.TrackE2EEStateEvent(:final participant, :final state):
        if (state != lk.E2EEState.kOk && state != lk.E2EEState.kNew) {
          log('voice').warning(
            'リモート SFU (${sub.key}) E2EE 状態: identity=${participant.identity} state=${state.name}',
          );
        }
      default:
        break;
    }
    try {
      _rebuildParticipants();
    } finally {
      if (clearReconnectingAfterRebuild) {
        sub.reconnecting = false;
      }
    }
  }

  Future<void> _removeSubscriberSfu(int gen, String key) async {
    final sub = _subscriberSfus.remove(key);
    if (sub == null) return;
    sub.disposed = true;
    sub.retryTimer?.cancel();
    sub.retryTimer = null;
    await _disposeSubscriberRoom(sub);
    if (gen == _generation()) _rebuildParticipants();
  }

  Future<void> _disposeSubscriberRoom(_SubscriberSfu sub) async {
    final listener = sub.listener;
    sub.listener = null;
    final lkRoom = sub.room;
    sub.room = null;
    sub.keyProvider = null;
    await disposeLivekitPair(listener, lkRoom);
  }

  /// 退出・破棄時に、最初の await より前に全購読 SFU のタイマーを停止する。
  ///
  /// 接続中の処理は `generation` と `disposed` で中断させる。返り値のハンドルは
  /// 後続の [disposeHandles] で非同期に解放する。
  List<SubscriberSfuCleanupHandle> beginTeardown() {
    final subs = _subscriberSfus.values.toList();
    _subscriberSfus.clear();
    for (final sub in subs) {
      sub.disposed = true;
      sub.settling = false;
      sub.reconnecting = false;
      sub.retryTimer?.cancel();
      sub.retryTimer = null;
    }
    return [for (final sub in subs) SubscriberSfuCleanupHandle._(sub)];
  }

  /// [beginTeardown] が返したハンドルの接続を解放する。
  ///
  /// 既に破棄済みでも `disposeLivekitPair` が例外を握りつぶすため安全。
  Future<void> disposeHandles(List<SubscriberSfuCleanupHandle> handles) async {
    if (handles.isEmpty) return;
    await Future.wait(handles.map((h) => _disposeSubscriberRoom(h._sub)));
  }
}

/// Multi-SFU で他参加者の音声を受信するためだけの追加 SFU 接続。
class _SubscriberSfu {
  _SubscriberSfu({required this.target, this.suppressInitialStreams = false});

  RtcSubscriberTarget target;
  String get key => target.key;
  lk.Room? room;
  lk.EventsListener<lk.RoomEvent>? listener;
  MatrixKeyProvider? keyProvider;
  Timer? retryTimer;
  int retryCount = 0;
  int attempt = 0;
  bool connecting = false;
  bool suppressInitialStreams;
  bool settling = false;
  bool reconnecting = false;
  bool disposed = false;
}
