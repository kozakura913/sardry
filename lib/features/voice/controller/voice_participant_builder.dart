// ID 解決済みの参加者一覧・映像配信一覧を組み立てる純粋ビルダー。

import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';

import '../rtc/call_membership.dart';
import '../voice_models.dart';
import 'voice_capture.dart';
import 'voice_identity.dart';

/// リスト同士が同じ要素を同じ順序で持つかを返す。
bool voiceListEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// セット同士が同じ要素を持つかを返す。
bool voiceSetEquals<T>(Set<T> a, Set<T> b) =>
    a.length == b.length && a.containsAll(b);

bool _preferRemoteParticipant(
  lk.RemoteParticipant candidate,
  lk.RemoteParticipant existing,
) {
  // Multi-SFU では相手がこちらの SFU に受信専用で接続し、別 SFU に音声・映像を publish
  // しているため、同一参加者が複数 SFU に現れる。メディアトラックを持つ方を優先する。
  final candHasMedia =
      candidate.audioTrackPublications.isNotEmpty ||
      candidate.videoTrackPublications.isNotEmpty;
  final existHasMedia =
      existing.audioTrackPublications.isNotEmpty ||
      existing.videoTrackPublications.isNotEmpty;
  if (candHasMedia != existHasMedia) return candHasMedia;
  if (candidate.isSpeaking != existing.isSpeaking) {
    return candidate.isSpeaking;
  }
  return false;
}

VoiceQuality _quality(lk.ConnectionQuality? q) => switch (q) {
  lk.ConnectionQuality.excellent => VoiceQuality.excellent,
  lk.ConnectionQuality.good => VoiceQuality.good,
  lk.ConnectionQuality.poor || lk.ConnectionQuality.lost => VoiceQuality.poor,
  _ => VoiceQuality.unknown,
};

/// `_rebuildParticipants` に渡すスナップショット。
class VoiceParticipantBuildInput {
  const VoiceParticipantBuildInput({
    required this.room,
    required this.lkRooms,
    required this.primaryLkRoom,
    required this.memberships,
    required this.ownUserId,
    required this.ownDeviceId,
    required this.selfMuted,
    required this.deafened,
    required this.transmitting,
    required this.lastLevelDb,
    required this.vadThresholdDb,
    required this.cameraFacing,
    required this.localCameraTrack,
    required this.localCameraPublicationSid,
    required this.localCameraStreamId,
    required this.localScreenShareTrack,
    required this.localScreenSharePublicationSid,
    required this.localScreenShareStreamId,
    required this.participantVolume,
    required this.effectiveNoiseSuppression,
    required this.isStreamAudioMuted,
    required this.streamAudioVolumeOrDefault,
    required this.deafenedAttributeValue,
  });

  final Room room;
  final Iterable<lk.Room> lkRooms;
  final lk.Room? primaryLkRoom;
  final List<RtcCallMembership> memberships;
  final String? ownUserId;
  final String? ownDeviceId;
  final bool selfMuted;
  final bool deafened;
  final bool transmitting;
  final double lastLevelDb;
  final double vadThresholdDb;
  final VoiceCameraFacing cameraFacing;
  final lk.LocalVideoTrack? localCameraTrack;
  final String? localCameraPublicationSid;
  final String? localCameraStreamId;
  final lk.LocalVideoTrack? localScreenShareTrack;
  final String? localScreenSharePublicationSid;
  final String? localScreenShareStreamId;
  final double? Function(String participantKey) participantVolume;
  final bool Function(String userId) effectiveNoiseSuppression;
  final bool Function(String streamId) isStreamAudioMuted;
  final double Function(String streamId) streamAudioVolumeOrDefault;
  final String deafenedAttributeValue;
}

/// [VoiceParticipantBuilder.build] の結果。
class VoiceParticipantBuildOutput {
  const VoiceParticipantBuildOutput({
    required this.participants,
    required this.videoStreams,
    required this.videoTracks,
    required this.activeStreamIds,
  });

  final List<VoiceParticipant> participants;
  final List<VoiceVideoStream> videoStreams;
  final Map<String, lk.VideoTrack> videoTracks;
  final Set<String> activeStreamIds;
}

/// メンバーシップと LiveKit の情報から参加者・映像配信一覧を組み立てる。
class VoiceParticipantBuilder {
  const VoiceParticipantBuilder();

  VoiceParticipantBuildOutput build(VoiceParticipantBuildInput input) {
    final identityMap = buildIdentityKeyMap(input.memberships);
    final membershipByKey = <String, RtcCallMembership>{};
    for (final m in input.memberships) {
      membershipByKey.putIfAbsent(m.key, () => m);
    }
    final lkRoom = input.primaryLkRoom;
    final me = input.ownUserId;
    final myDevice = input.ownDeviceId;
    final remoteByKey = <String, lk.RemoteParticipant>{};
    final nextVideoTracks = <String, lk.VideoTrack>{};
    final videoMetaByStreamId =
        <String, ({String participantKey, VoiceVideoSource source})>{};
    final screenShareAudioKeys = <String>{};
    final livekitStreamingKeys = <String>{};
    for (final r in input.lkRooms) {
      for (final p in r.remoteParticipants.values) {
        final key = lookupIdentityKey(p.identity, identityMap);
        final existing = remoteByKey[key];
        if (existing == null || _preferRemoteParticipant(p, existing)) {
          remoteByKey[key] = p;
        }
        for (final pub in p.audioTrackPublications) {
          if (pub.source == lk.TrackSource.screenShareAudio && !pub.muted) {
            screenShareAudioKeys.add(key);
          }
        }
        for (final pub in p.videoTrackPublications) {
          if (pub.muted) continue;
          final source = switch (pub.source) {
            lk.TrackSource.screenShareVideo => VoiceVideoSource.screenShare,
            lk.TrackSource.camera => VoiceVideoSource.camera,
            _ => null,
          };
          if (source == null) continue;
          livekitStreamingKeys.add(key);
          final streamId = '$key|${source.name}';
          videoMetaByStreamId[streamId] = (participantKey: key, source: source);
          final track = pub.track;
          if (track != null) {
            nextVideoTracks[streamId] = track;
          }
        }
      }
    }
    final localCameraId = input.localCameraStreamId;
    final localCamera = input.localCameraTrack;
    final localScreenShareId = input.localScreenShareStreamId;
    final localScreenShare = input.localScreenShareTrack;
    if (localScreenShare != null && localScreenShareId != null) {
      nextVideoTracks[localScreenShareId] = localScreenShare;
    }
    if (localCamera != null && localCameraId != null) {
      nextVideoTracks[localCameraId] = localCamera;
    }
    final out = <VoiceParticipant>[];
    final participantByKey = <String, VoiceParticipant>{};
    final seen = <String>{};
    VoiceParticipant buildParticipant(String userId, String deviceId) {
      final key = '$userId|$deviceId';
      final isLocal = userId == me && deviceId == myDevice;
      final base = _baseParticipant(input, userId, deviceId, isLocal: isLocal);
      if (isLocal) {
        final local = lkRoom?.localParticipant;
        final speaking = resolveLocalSpeaking(
          transmitting: input.transmitting,
          livekitSpeaking: local?.isSpeaking ?? false,
          lastLevelDb: input.lastLevelDb,
          vadThresholdDb: input.vadThresholdDb,
        );
        return base.copyWith(
          isSpeaking: speaking,
          isMuted: input.selfMuted || input.deafened,
          isDeafened: input.deafened,
          isStreaming:
              (localScreenShare != null && localScreenShareId != null) ||
              (localCamera != null && localCameraId != null),
          quality: _quality(local?.connectionQuality),
        );
      }
      final p = remoteByKey[key];
      final m = membershipByKey[key];
      final ns = input.effectiveNoiseSuppression(userId);
      if (p == null) {
        return base.copyWith(
          isMuted: m?.isMuted ?? false,
          isDeafened: m?.isDeafened ?? false,
          isStreaming: m?.isStreaming ?? false,
          volume: input.participantVolume(key) ?? base.volume,
          noiseSuppression: ns,
        );
      }
      return base.copyWith(
        isSpeaking: p.isSpeaking,
        isMuted: p.isMuted,
        isDeafened:
            p.attributes[input.deafenedAttributeValue] == 'true' ||
            (m?.isDeafened ?? false),
        isStreaming: livekitStreamingKeys.contains(key),
        quality: _quality(p.connectionQuality),
        volume: input.participantVolume(key) ?? base.volume,
        noiseSuppression: ns,
      );
    }

    void addParticipant(String userId, String deviceId) {
      final vp = buildParticipant(userId, deviceId);
      out.add(vp);
      participantByKey[vp.key] = vp;
    }

    for (final m in input.memberships) {
      if (!seen.add(m.key)) continue;
      addParticipant(m.userId, m.deviceId);
    }
    // メンバーシップがまだ sync で届いていない自分も表示する。
    if (me != null && myDevice != null && seen.add('$me|$myDevice')) {
      addParticipant(me, myDevice);
    }
    // メンバーシップが無いが SFU にはいる参加者（期限切れ直前など）。
    for (final e in remoteByKey.entries) {
      if (seen.contains(e.key)) continue;
      final parsed = parseLegacyIdentity(e.value.identity);
      if (parsed == null) continue;
      seen.add(e.key);
      addParticipant(parsed.userId, parsed.deviceId);
    }

    // 映像配信一覧を構築する。
    //
    // 並び順は「ローカル画面共有 → ローカルカメラ → リモートの画面共有 →
    // リモートのカメラ」に固定する。自分の配信を先頭に置き、タイルの停止操作が
    // 別の配信に当たらないようにする。リモートは画面共有を優先し、参加者順を維持する。
    final streams = <VoiceVideoStream>[];
    final localVp = me != null && myDevice != null
        ? participantByKey['$me|$myDevice']
        : null;
    if (localScreenShare != null &&
        localScreenShareId != null &&
        localVp != null) {
      streams.add(
        VoiceVideoStream(
          streamId: localScreenShareId,
          userId: localVp.userId,
          deviceId: localVp.deviceId,
          displayName: localVp.displayName,
          avatarUrl: localVp.avatarUrl,
          source: VoiceVideoSource.screenShare,
          isLocal: true,
          trackId: input.localScreenSharePublicationSid,
          // ローカル音声は再生しないため、リモート用の音声操作（ミュート・音量）は
          // UI に出さない。hasAudio はその表示条件なので常に false にする。
          hasAudio: false,
        ),
      );
    }
    if (localCamera != null && localCameraId != null && localVp != null) {
      streams.add(
        VoiceVideoStream(
          streamId: localCameraId,
          userId: localVp.userId,
          deviceId: localVp.deviceId,
          displayName: localVp.displayName,
          avatarUrl: localVp.avatarUrl,
          source: VoiceVideoSource.camera,
          isLocal: true,
          cameraFacing: input.cameraFacing,
          trackId: input.localCameraPublicationSid,
          hasAudio: false,
        ),
      );
    }
    for (final source in const [
      VoiceVideoSource.screenShare,
      VoiceVideoSource.camera,
    ]) {
      for (final vp in out) {
        final streamId = '${vp.key}|${source.name}';
        if (!videoMetaByStreamId.containsKey(streamId)) continue;
        final track = nextVideoTracks[streamId];
        final hasAudio =
            source == VoiceVideoSource.screenShare &&
            screenShareAudioKeys.contains(vp.key);
        streams.add(
          VoiceVideoStream(
            streamId: streamId,
            userId: vp.userId,
            deviceId: vp.deviceId,
            displayName: vp.displayName,
            avatarUrl: vp.avatarUrl,
            source: source,
            trackId: track == null
                ? null
                : (track.sid ?? '${identityHashCode(track)}'),
            hasAudio: hasAudio,
            isAudioMuted: hasAudio && input.isStreamAudioMuted(streamId),
            audioVolume: input.streamAudioVolumeOrDefault(streamId),
          ),
        );
      }
    }
    // 参加者一覧にまだ無いが映像トラックが届いているリモート参加者も補完する。
    for (final e in videoMetaByStreamId.entries) {
      if (streams.any((s) => s.streamId == e.key)) continue;
      final track = nextVideoTracks[e.key];
      final meta = e.value;
      final vp = participantByKey[meta.participantKey];
      final parts = meta.participantKey.split('|');
      final uid = vp?.userId ?? parts.first;
      final did = vp?.deviceId ?? (parts.length > 1 ? parts[1] : '');
      final hasAudio =
          meta.source == VoiceVideoSource.screenShare &&
          screenShareAudioKeys.contains(meta.participantKey);
      streams.add(
        VoiceVideoStream(
          streamId: e.key,
          userId: uid,
          deviceId: did,
          displayName: vp?.displayName ?? uid,
          avatarUrl: vp?.avatarUrl,
          source: meta.source,
          trackId: track == null
              ? null
              : (track.sid ?? '${identityHashCode(track)}'),
          hasAudio: hasAudio,
          isAudioMuted: hasAudio && input.isStreamAudioMuted(e.key),
          audioVolume: input.streamAudioVolumeOrDefault(e.key),
        ),
      );
    }

    return VoiceParticipantBuildOutput(
      participants: out,
      videoStreams: streams,
      videoTracks: nextVideoTracks,
      activeStreamIds: {for (final s in streams) s.streamId},
    );
  }

  /// サイドバー用: 未参加ルームのメンバーシップから通話参加者一覧を作る。
  List<VoiceParticipant> buildRoomParticipants({
    required Room room,
    required Iterable<RtcCallMembership> memberships,
    required String? ownUserId,
    required String? ownDeviceId,
    required double? Function(String participantKey) participantVolume,
    required bool Function(String userId) effectiveNoiseSuppression,
  }) {
    final seen = <String>{};
    return [
      for (final m in memberships)
        if (seen.add(m.key))
          _baseParticipantValues(
            room,
            m.userId,
            m.deviceId,
            isLocal: m.userId == ownUserId && m.deviceId == ownDeviceId,
            participantVolume: participantVolume,
            effectiveNoiseSuppression: effectiveNoiseSuppression,
          ).copyWith(
            isMuted: m.isMuted,
            isDeafened: m.isDeafened,
            isStreaming: m.isStreaming,
          ),
    ];
  }

  VoiceParticipant _baseParticipant(
    VoiceParticipantBuildInput input,
    String userId,
    String deviceId, {
    bool isLocal = false,
  }) => _baseParticipantValues(
    input.room,
    userId,
    deviceId,
    isLocal: isLocal,
    participantVolume: input.participantVolume,
    effectiveNoiseSuppression: input.effectiveNoiseSuppression,
  );

  VoiceParticipant _baseParticipantValues(
    Room room,
    String userId,
    String deviceId, {
    required bool isLocal,
    required double? Function(String participantKey) participantVolume,
    required bool Function(String userId) effectiveNoiseSuppression,
  }) {
    final user = room.unsafeGetUserFromMemoryOrFallback(UserId(userId));
    return VoiceParticipant(
      userId: userId,
      deviceId: deviceId,
      displayName: user.calcDisplayname(),
      avatarUrl: user.avatarUrl,
      isLocal: isLocal,
      volume:
          participantVolume('$userId|$deviceId') ?? kDefaultParticipantVolume,
      noiseSuppression: isLocal ? false : effectiveNoiseSuppression(userId),
    );
  }
}
