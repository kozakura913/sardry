// LiveKit のトラック購読制御と視聴状態の管理。

import 'dart:async';

import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/logging.dart';
import '../voice_models.dart';
import 'voice_identity.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// 参加者マイク音声トラックを購読すべきかを返す。
bool shouldSubscribeParticipantAudio({required bool deafened}) => !deafened;

/// 指定の配信映像トラックを購読すべきかを返す。
bool shouldSubscribeStreamVideo({
  required String streamId,
  required Set<String> watchedStreamIds,
}) => watchedStreamIds.contains(streamId);

/// 指定の配信音声トラック（`screenShareAudio`）を購読すべきかを返す。
bool shouldSubscribeStreamAudio({
  required String streamId,
  required Set<String> watchedStreamIds,
  required bool deafened,
  required bool muted,
}) => !deafened && !muted && watchedStreamIds.contains(streamId);

/// LiveKit のトラック購読と視聴中の配信状態を管理する。
///
/// `VoiceController` の通話状態・ルーム・設定はコールバック経由で毎回参照し、
/// キャッシュしない。
class VoiceTrackSubscriptionController {
  VoiceTrackSubscriptionController({
    required Iterable<lk.Room> Function() allRooms,
    required String Function(String identity) keyForIdentity,
    required bool Function() isDeafened,
    required bool Function(String streamId) isStreamAudioMuted,
  }) : _allRooms = allRooms,
       _keyForIdentity = keyForIdentity,
       _isDeafened = isDeafened,
       _isStreamAudioMuted = isStreamAudioMuted;

  final Iterable<lk.Room> Function() _allRooms;
  final String Function(String identity) _keyForIdentity;
  final bool Function() _isDeafened;
  final bool Function(String streamId) _isStreamAudioMuted;

  /// `subscribe()` 送信済みで `TrackSubscribedEvent` 待ちのトラック SID。
  final Set<String> _pendingSubscribeSids = {};

  /// 視聴中の映像トラック（リモート配信とローカルカメラ・ローカル画面共有）。
  final Set<String> _watchedStreamIds = {};

  /// 視聴中だが下部の「その他の配信」に小画面表示している配信 ID。
  ///
  /// 購読は継続するため常に [_watchedStreamIds] の部分集合になる。
  final Set<String> _minimizedStreamIds = {};

  /// 通話中に認識済みの配信 ID の集合（ベースライン）。null は参加完了前で未確立。
  ///
  /// 参加前から存在していた配信や、ユーザーが手動で視聴をやめた配信を
  /// 自動視聴の対象から除外するために使う。
  Set<String>? _seenStreamIds;

  Set<String> get watchedStreamIds => _watchedStreamIds;
  Set<String> get minimizedStreamIds => _minimizedStreamIds;

  void forgetPendingSid(String sid) {
    _pendingSubscribeSids.remove(sid);
  }

  void clearPendingForRoom(lk.Room? room) {
    if (room == null) return;
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.trackPublications.values) {
        _pendingSubscribeSids.remove(pub.sid);
      }
    }
  }

  void clearPendingIds() {
    _pendingSubscribeSids.clear();
  }

  /// スピーカーミュート中は音声トラックを購読せず、配信映像・配信音声は視聴中のものだけ購読する。
  void syncAll() {
    for (final r in _allRooms()) {
      if (r.connectionState != lk.ConnectionState.connected) continue;
      for (final p in r.remoteParticipants.values) {
        syncParticipant(r, p);
      }
    }
  }

  void syncParticipant(lk.Room? room, lk.RemoteParticipant p) {
    if (room == null || room.connectionState != lk.ConnectionState.connected) {
      return;
    }
    for (final pub in p.videoTrackPublications) {
      syncPublication(room, p, pub);
    }
    for (final pub in p.audioTrackPublications) {
      syncPublication(room, p, pub);
    }
  }

  void syncPublication(
    lk.Room? room,
    lk.RemoteParticipant p,
    lk.RemoteTrackPublication pub,
  ) {
    if (room == null || room.connectionState != lk.ConnectionState.connected) {
      return;
    }
    final key = _keyForIdentity(p.identity);
    final bool want;
    if (pub.kind == lk.TrackType.VIDEO) {
      final source = switch (pub.source) {
        lk.TrackSource.screenShareVideo => VoiceVideoSource.screenShare,
        lk.TrackSource.camera => VoiceVideoSource.camera,
        _ => null,
      };
      if (source == null) return;
      final streamId = '$key|${source.name}';
      want = shouldSubscribeStreamVideo(
        streamId: streamId,
        watchedStreamIds: _watchedStreamIds,
      );
    } else if (pub.kind == lk.TrackType.AUDIO) {
      if (pub.source == lk.TrackSource.screenShareAudio) {
        final streamId = '$key|${VoiceVideoSource.screenShare.name}';
        want = shouldSubscribeStreamAudio(
          streamId: streamId,
          watchedStreamIds: _watchedStreamIds,
          deafened: _isDeafened(),
          muted: _isStreamAudioMuted(streamId),
        );
      } else {
        // スピーカーミュート中は参加者マイク音声も購読しない。
        want = shouldSubscribeParticipantAudio(deafened: _isDeafened());
      }
    } else {
      return;
    }

    if (want) {
      if (!pub.subscribed &&
          pub.subscriptionAllowed &&
          _pendingSubscribeSids.add(pub.sid)) {
        unawaited(_subscribePublication(pub));
      }
    } else {
      _pendingSubscribeSids.remove(pub.sid);
      if (pub.subscribed) {
        unawaited(_unsubscribePublication(pub));
      }
    }
  }

  Future<void> _subscribePublication(lk.RemoteTrackPublication pub) async {
    try {
      await pub.subscribe();
    } on Object catch (e) {
      _pendingSubscribeSids.remove(pub.sid);
      log('voice').fine('トラック購読要求をスキップ (sid=${pub.sid}): $e');
    }
  }

  Future<void> _unsubscribePublication(lk.RemoteTrackPublication pub) async {
    try {
      await pub.unsubscribe();
    } on Object catch (e) {
      log('voice').fine('トラック購読解除をスキップ (sid=${pub.sid}): $e');
    }
  }

  void addLocalWatch(String streamId) {
    _watchedStreamIds.add(streamId);
  }

  void removeLocalWatch(String streamId) {
    _watchedStreamIds.remove(streamId);
    _minimizedStreamIds.remove(streamId);
  }

  /// 視聴中の配信を最小化する。視聴していない配信は最小化しない。
  void minimizeStream(String streamId) {
    if (!_watchedStreamIds.contains(streamId)) return;
    _minimizedStreamIds.add(streamId);
  }

  /// 最小化した配信を通常表示へ戻す。購読状態は変更しない。
  void restoreMinimizedStream(String streamId) {
    _minimizedStreamIds.remove(streamId);
  }

  void clearWatched() {
    _watchedStreamIds.clear();
    _minimizedStreamIds.clear();
    _seenStreamIds = null;
  }

  /// 通話参加完了時などに、既に存在する配信をベースラインとして静かに登録する。
  ///
  /// ここで登録された配信は自動視聴の対象にしない。
  void seedStreamBaseline(Iterable<String> streamIds) {
    _seenStreamIds = streamIds.toSet();
  }

  /// 現在アクティブな配信をベースラインへ記録し、[autoWatch] が true なら
  /// 今回新しく開始された配信だけを自動で視聴対象へ追加する。
  ///
  /// ベースライン未確立（参加完了前）の間は何もしない。
  /// 既に認識済みの配信（参加前から配信中・手動で視聴をやめた配信を含む）や
  /// [silentStreamIds] に含まれる配信（接続中・再接続中のサブスクライブ SFU 由来）は
  /// 自動視聴せずベースラインへ静かに登録する。
  void recordActiveStreams(
    Set<String> activeStreamIds, {
    required bool autoWatch,
    Set<String> silentStreamIds = const {},
  }) {
    final seen = _seenStreamIds;
    if (seen == null) return;
    if (autoWatch) {
      for (final id in activeStreamIds) {
        if (!seen.contains(id) && !silentStreamIds.contains(id)) {
          _watchedStreamIds.add(id);
        }
      }
    }
    seen.addAll(activeStreamIds);
  }

  /// メンバーシップ遅延到着でハッシュ化 ID が解決されたときに、
  /// 視聴中・認識済みの配信 ID を正規キーへ移行する。
  void migrateWatchedIds(Map<String, String> identityMap) {
    if (identityMap.isEmpty) return;
    if (_watchedStreamIds.isNotEmpty) {
      final migrated = {
        for (final id in _watchedStreamIds) migrateStreamId(id, identityMap),
      };
      _watchedStreamIds
        ..clear()
        ..addAll(migrated);
    }
    if (_minimizedStreamIds.isNotEmpty) {
      final migrated = {
        for (final id in _minimizedStreamIds) migrateStreamId(id, identityMap),
      };
      _minimizedStreamIds
        ..clear()
        ..addAll(migrated);
    }
    final seen = _seenStreamIds;
    if (seen != null && seen.isNotEmpty) {
      _seenStreamIds = {
        for (final id in seen) migrateStreamId(id, identityMap),
      };
    }
  }

  /// 視聴中・認識済みの状態を現在存在する配信だけに絞る。
  /// 視聴中の状態に何か変わったら true を返す。
  bool pruneToActive(Set<String> activeStreamIds) {
    _seenStreamIds?.removeWhere((id) => !activeStreamIds.contains(id));
    final watchedBefore = _watchedStreamIds.length;
    final minimizedBefore = _minimizedStreamIds.length;
    _watchedStreamIds.removeWhere((id) => !activeStreamIds.contains(id));
    _minimizedStreamIds.removeWhere((id) => !activeStreamIds.contains(id));
    return _watchedStreamIds.length != watchedBefore ||
        _minimizedStreamIds.length != minimizedBefore;
  }
}
