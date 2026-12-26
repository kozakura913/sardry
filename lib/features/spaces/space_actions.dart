// スペース・ルーム・DM の作成と参加。

import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';

import '../../core/app_config.dart';
import '../../core/client_manager.dart';
import '../../core/logging.dart';
import 'space_hierarchy_cache.dart';
import 'space_tree.dart';

export 'space_dialogs.dart';

/// ルームを作成し、スペースの子として登録する。
/// ボイスルームは Element の「ビデオルーム」と同じルームタイプにする。
Future<RoomId> createRoom(
  Client client, {
  required Room parent,
  required String name,
  required RoomKind kind,
  bool encrypted = true,
  String? topic,
}) async {
  final initialState = <StateEvent>[
    if (encrypted)
      StateEvent(
        type: EventTypes.Encryption,
        content: {'algorithm': AlgorithmTypes.megolmV1AesSha2},
      ),
    // スペースのメンバーなら参加できるようにする（restricted、ルームバージョン 8 以上）。
    StateEvent(
      type: EventTypes.RoomJoinRules,
      content: {
        'join_rule': 'restricted',
        'allow': [
          {'type': 'm.room_membership', 'room_id': parent.id},
        ],
      },
    ),
    StateEvent(
      type: EventTypes.SpaceParent,
      stateKey: parent.id,
      content: {
        'via': [client.userID!.domain],
        'canonical': true,
      },
    ),
  ];
  final roomId = await client.createRoom(
    name: name,
    topic: topic,
    preset: CreateRoomPreset.privateChat,
    creationContent: kind == RoomKind.voice
        ? {'type': AppConfig.voiceRoomType}
        : null,
    initialState: initialState,
    powerLevelContentOverride: kind == RoomKind.voice
        ? {
            'events': {
              // 通話のメンバーシップは誰でも送れるようにする（Element Call と同じ）。
              'org.matrix.msc3401.call.member': 0,
              'org.matrix.msc3401.call': 100,
            },
          }
        : null,
  );
  await parent.setSpaceChild(roomId);
  return roomId;
}

/// 参加に使う via を決める。
///
/// m.space.child の via を優先し、空なら `!localpart:server` 形式のルーム ID の
/// ドメイン部を 1 件だけ使う。Room v12 の `!hash` 形式ではサーバーを推測
/// できないので null（サーバーに任せる）。
List<String>? resolveJoinVia(String roomId, List<String> via) {
  final normalized = normalizeSpaceVia(via);
  if (normalized.isNotEmpty) return normalized;
  final colon = roomId.indexOf(':');
  if (!roomId.startsWith('!') || colon < 0 || colon == roomId.length - 1) {
    return null;
  }
  return [roomId.substring(colon + 1)];
}

/// 同期にルームが join として現れるのを待つ購読。
///
/// [Client.waitForRoomInSync] は `onSync.stream.firstWhere` を使うため
/// 外からキャンセルできず、参加失敗やタイムアウトのたびに購読が残る。
/// ここでは自前で購読し、待機の終了時に必ず解除する。
class _RoomSyncWait {
  _RoomSyncWait(Client client, this.roomId) {
    _subscription = client.onSync.stream.listen(
      (sync) {
        if (sync.rooms?.join?.containsKey(roomId) ?? false) _complete();
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!_completer.isCompleted) {
          _completer.completeError(error, stackTrace);
        }
      },
      onDone: () {
        if (!_completer.isCompleted) {
          _completer.completeError(StateError('onSync が閉じられました'));
        }
      },
    );
    // wait() が呼ばれる前に onSync がエラー・終了すると、エラーが未処理の
    // 非同期例外として報告されるのを防ぐ。wait() 側では引き続き受け取れる。
    _completer.future.ignore();
  }

  final RoomId roomId;
  final _completer = Completer<void>();
  late final StreamSubscription<SyncUpdate> _subscription;

  void _complete() {
    if (!_completer.isCompleted) _completer.complete();
  }

  /// ルームが join として同期に現れるまで待つ。購読は [wait] の終了時に
  /// 必ず解除する。待機の失敗はログだけ残して続行する。
  Future<void> wait(Duration timeout) async {
    try {
      await _completer.future.timeout(timeout);
    } catch (e, s) {
      log('spaces').warning('ルーム $roomId の参加を確認できませんでした。続行します', e, s);
    } finally {
      cancel();
    }
  }

  /// 待機を打ち切り、購読を解除する。
  void cancel() {
    _complete();
    unawaited(_subscription.cancel());
  }
}

/// 参加済みのルームが同期へ現れるのを待つ。
///
/// join の応答より先に `/sync` が処理されていると、その後の sync には
/// 既存ルームが含まれず待機が永久に続く。そのため既にローカルで参加済みなら
/// 待たず、待つ場合もタイムアウトして購読を解除する。
Future<void> waitForRoomJoinInSync(
  Client client,
  RoomId roomId, {
  Duration syncTimeout = const Duration(seconds: 15),
}) async {
  if (client.getRoomById(roomId)?.membership == Membership.join) return;
  await _RoomSyncWait(client, roomId).wait(syncTimeout);
}

/// ルームに参加し、ローカルに参加済みルームが現れるまで待つ。
///
/// `/sync` のレースを避けるため同期の購読は join の前に登録する。同期が
/// 来なくてもハングしないようタイムアウト付きで待つ。
Future<RoomId> joinRoomAndWait(
  Client client,
  String roomIdOrAlias, {
  List<String>? via,
  Duration syncTimeout = const Duration(seconds: 15),
}) async {
  final knownRoomId = roomIdOrAlias.startsWith('!')
      ? RoomId(roomIdOrAlias)
      : null;
  final alreadyJoined =
      knownRoomId != null &&
      client.getRoomById(knownRoomId)?.membership == Membership.join;
  final syncWait = (knownRoomId != null && !alreadyJoined)
      ? _RoomSyncWait(client, knownRoomId)
      : null;

  final RoomId joinedId;
  try {
    joinedId = await client.joinRoom(
      roomIdOrAlias,
      via: (via == null || via.isEmpty) ? null : via,
    );
  } catch (_) {
    // 参加に失敗したら待機は不要。購読を必ず解除する。
    syncWait?.cancel();
    rethrow;
  }

  if (client.getRoomById(joinedId)?.membership == Membership.join) {
    syncWait?.cancel();
    return joinedId;
  }

  if (syncWait != null) {
    await syncWait.wait(syncTimeout);
  } else {
    // エイリアス入力など join するまでルーム ID が分からない場合。
    await waitForRoomJoinInSync(client, joinedId, syncTimeout: syncTimeout);
  }
  return joinedId;
}

/// サイドバーの未参加ルームに参加する。
///
/// 未参加の子スペース（カテゴリ）配下のルームは、その子スペースの
/// メンバーシップが参加条件になっている（restricted）ため、先に親へ参加する。
/// 親への参加に失敗しても（public なルーム等）子の参加は試みる。
Future<RoomId> joinRoom(Client client, RoomEntry entry) async {
  final parentSpaceId = entry.parentSpaceId;
  if (parentSpaceId != null && !entry.parentSpaceJoined) {
    try {
      // restricted の判定はサーバー側のメンバーシップで行われるため、
      // 親の /sync 反映は待たない（待つと子の参加まで最大 15 秒遅れる）。
      await client.joinRoom(
        parentSpaceId,
        via: resolveJoinVia(parentSpaceId, entry.parentSpaceVia),
      );
    } catch (e, s) {
      log('spaces')
          .warning('親スペース $parentSpaceId に参加できませんでした。ルーム参加を続行します', e, s);
    }
  }
  return joinRoomAndWait(
    client,
    entry.roomId,
    via: resolveJoinVia(entry.roomId, entry.via),
  );
}

/// スペース階層 API の 1 ページあたりの取得件数。
const spaceHierarchyPageLimit = 200;

/// 無限ページングを避けるための最大ページ数。
const spaceHierarchyMaxPages = 50;

/// スペース階層 API（未参加ルーム・カテゴリ）の自動更新間隔。
/// `Duration.zero` 以下にすると定期更新を無効化する（テスト用）。
final spaceHierarchyRefreshIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 60),
);

/// スペース階層の再取得をまとめるデバウンス時間。
/// 短時間に連続する `m.space.child` 更新などを 1 回の再取得に合流させる。
final spaceHierarchyRefreshDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 100),
);

/// アプリがフォアグラウンドにあるとみなせるか。
/// Flutter バインディング未初期化の純粋ユニットテストでは true として扱う。
bool _isAppForeground() {
  try {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  } catch (_) {
    return true;
  }
}

/// スペース階層 API を `next_batch` で最後までページングし、ルーム ID ごとの
/// 情報を返す。同じルームが複数ページに含まれても最初の 1 件だけを採用する。
///
/// `complete` は全ページを取得し終えたときだけ true になる。サーバーが同じ
/// トークンを返した場合・ページ数が [maxPages] に達した場合・途中ページの
/// 取得に失敗した場合・[shouldContinue] が false を返した場合は、取得済みの
/// 結果を返して `complete: false` で打ち切る。
/// 1 ページ目から失敗した場合は呼び出し側が直前の成功データを保持できるよう
/// 例外をそのまま投げる。
Future<({Map<String, SpaceRoomInfo> rooms, bool complete})>
_fetchSpaceHierarchy(
  Client client,
  String spaceId, {
  int limit = spaceHierarchyPageLimit,
  int maxPages = spaceHierarchyMaxPages,
  bool Function()? shouldContinue,
}) async {
  final rooms = <String, SpaceRoomInfo>{};
  final seenTokens = <String>{};
  String? from;
  for (var page = 0; page < maxPages; page++) {
    if (shouldContinue != null && !shouldContinue()) {
      return (rooms: rooms, complete: false);
    }
    final GetSpaceHierarchyResponse res;
    try {
      res = await client.getSpaceHierarchy(
        RoomId(spaceId),
        maxDepth: 2,
        limit: limit,
        from: from,
      );
    } catch (e, s) {
      log('spaces').warning('スペース $spaceId の階層取得に失敗したため中断します', e, s);
      if (rooms.isEmpty) rethrow;
      return (rooms: rooms, complete: false);
    }
    for (final r in res.rooms) {
      rooms.putIfAbsent(r.roomId, () => hierarchyChunkToInfo(r));
    }
    final next = res.nextBatch;
    if (next == null || next.isEmpty) return (rooms: rooms, complete: true);
    if (!seenTokens.add(next)) {
      log('spaces').warning('スペース $spaceId の階層ページングで同じトークンが返されたため中断します');
      return (rooms: rooms, complete: false);
    }
    from = next;
  }
  log('spaces').warning('スペース $spaceId の階層ページングが上限 $maxPages ページに達したため中断します');
  return (rooms: rooms, complete: false);
}

/// スペース階層 API を `next_batch` で最後までページングし、ルーム ID ごとの
/// 情報を返す。途中ページの失敗などで打ち切った場合は取得済みの結果を返す。
Future<Map<String, SpaceRoomInfo>> fetchSpaceHierarchy(
  Client client,
  String spaceId, {
  int limit = spaceHierarchyPageLimit,
  int maxPages = spaceHierarchyMaxPages,
  bool Function()? shouldContinue,
}) async {
  final fetched = await _fetchSpaceHierarchy(
    client,
    spaceId,
    limit: limit,
    maxPages: maxPages,
    shouldContinue: shouldContinue,
  );
  return fetched.rooms;
}

/// スペース階層 API で、まだ参加していない子ルームの情報を取得する。
///
/// 未参加ルームの `m.room.name` 変更は `/sync` に流れないため、スペース表示中かつ
/// フォアグラウンド時は定期的に再取得する。また対象スペース（または参加済み子スペース）
/// の `m.space.child` 状態イベント受信時にも即時再取得する。
/// 取得に失敗した場合は 1 ページ目の失敗を Riverpod の `AsyncError` として扱い、
/// 呼び出し側の `.value ?? const {}` が直前の成功データを保持できるようにする。
/// 途中ページの失敗はそれまでに取得できた結果を返す。
final spaceHierarchyProvider = FutureProvider.autoDispose
    .family<Map<String, SpaceRoomInfo>, String>(
      (ref, spaceId) async {
        final client = ref.watch(clientProvider);
        final interval = ref.watch(spaceHierarchyRefreshIntervalProvider);
        final debounce = ref.watch(spaceHierarchyRefreshDebounceProvider);

        var disposed = false;
        Timer? refreshTimer;
        // 短時間に連続するイベントをデバウンスで合流させ、最後の 1 回だけ再取得する。
        void scheduleRefresh() {
          if (disposed) return;
          refreshTimer?.cancel();
          refreshTimer = Timer(debounce, () {
            if (disposed || !ref.mounted) return;
            ref.invalidateSelf();
          });
        }

        final stateSub = client.onRoomState.stream.listen((update) {
          if (update.state.type != EventTypes.SpaceChild) return;
          final isTargetSpace = update.roomId == spaceId;
          final isChildSpace =
              client
                  .getRoomById(RoomId(spaceId))
                  ?.spaceChildren
                  .any((c) => c.roomId == update.roomId) ??
              false;
          if (isTargetSpace || isChildSpace) {
            scheduleRefresh();
          }
        });

        Timer? timer;
        if (interval > Duration.zero) {
          timer = Timer.periodic(interval, (_) {
            if (_isAppForeground()) {
              scheduleRefresh();
            }
          });
        }

        ref.onDispose(() {
          disposed = true;
          timer?.cancel();
          refreshTimer?.cancel();
          unawaited(stateSub.cancel());
        });

        final cache = ref.read(spaceHierarchyCacheProvider.notifier);
        final cacheGeneration = cache.generation;
        final fetched = await _fetchSpaceHierarchy(
          client,
          spaceId,
          shouldContinue: () => !disposed && ref.mounted,
        );
        if (fetched.complete &&
            !disposed &&
            ref.mounted &&
            cache.generation == cacheGeneration) {
          cache.put(spaceId, fetched.rooms, generation: cacheGeneration);
        }
        return fetched.rooms;
      },
      // 定期更新・復帰更新・手動更新で再取得するため、Riverpod 既定の指数バックオフ再試行は無効化する。
      retry: (_, _) => null,
    );
