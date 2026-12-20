// matrix SDK の Client を生成・保持する。
//
// - DB: MatrixSdkDatabase + sqlite（デスクトップは sqflite_common_ffi）
// - E2EE: flutter_vodozemac を初期化してから Client.init() する
// - ログイン状態は Client.init() が DB から復元する

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_vodozemac/flutter_vodozemac.dart' as vod;
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import '../features/voice/rtc/sticky_events.dart';
import 'app_config.dart';
import 'logging.dart';
import 'secure_store.dart';

/// 通話メンバーシップなど、起動時から全ルーム分を読み込んでおきたい状態イベント。
/// サイドバーに「未参加のボイスチャンネルの参加者」を出すために必要。
const extraImportantStateEvents = {
  'org.matrix.msc3401.call.member',
  EventTypes.RoomPowerLevels,
  EventTypes.RoomTopic,
  EventTypes.RoomJoinRules,
  // 開いていないルーム（特にスペース）の画像パックも読めるようにする。
  AppConfig.imagePackEventType,
  AppConfig.legacyRoomEmotesEventType,
};

class ClientManager {
  ClientManager._(this.client, this._stickyCollector) {
    _loginSub = client.onLoginStateChanged.stream.listen((state) {
      if (state == LoginState.loggedOut) {
        _stickyCollector.clear();
      }
    });
  }

  final Client client;
  final StickySyncCollector _stickyCollector;
  late final StreamSubscription<LoginState> _loginSub;

  static bool _vodozemacReady = false;

  /// vodozemac（Olm/Megolm）の初期化。失敗しても起動は続ける（E2EE だけ無効）。
  static Future<void> initVodozemac() async {
    if (_vodozemacReady) return;
    try {
      await vod.init();
      _vodozemacReady = true;
    } catch (e, s) {
      log('client').severe('vodozemac を初期化できません。E2EE は無効です', e, s);
    }
  }

  static bool get vodozemacReady => _vodozemacReady;

  /// Client を作り、DB からログイン状態を復元する。
  static Future<ClientManager> create({
    SecureStore? secureStore,
    DatabaseApi? database,
    String dbName = 'sardry',
  }) async {
    await initVodozemac();
    await SecureStore.probe();
    final store = secureStore ?? SecureStore();
    final db = database ?? await _openDatabase(dbName, store);

    final stickyCollector = StickySyncCollector();
    final client = Client(
      AppConfig.clientName,
      database: db,
      httpClient: StickySyncHttpClient(collector: stickyCollector),
      importantStateEvents: {...extraImportantStateEvents},
      supportedLoginTypes: {
        AuthenticationTypes.password,
        AuthenticationTypes.sso,
        AuthenticationTypes.token,
      },
      verificationMethods: {
        KeyVerificationMethod.emoji,
        KeyVerificationMethod.numbers,
      },
      nativeImplementations: NativeImplementationsIsolate(
        compute,
        vodozemacInit: () => vod.init(),
      ),
      logLevel: kDebugMode ? Level.info : Level.warning,
      // トークンの期限切れ（soft logout）はリフレッシュトークンで復帰する。
      onSoftLogout: handleSoftLogout,
      requestHistoryOnLimitedTimeline: false,
    );

    StickySyncCollector.attach(client, stickyCollector);

    // 復元に失敗してもログイン画面に戻れるよう、例外は記録だけする。
    try {
      await client.init(
        waitForFirstSync: false,
        waitUntilLoadCompletedLoaded: false,
      );
    } catch (e, s) {
      log('client').severe('セッションの復元に失敗しました', e, s);
    }
    return ClientManager._(client, stickyCollector);
  }

  @visibleForTesting
  static Future<Directory> prepareFileStorageDir(
    Directory appSupportDir,
  ) async {
    final filesDir = Directory(p.join(appSupportDir.path, 'files'));
    await filesDir.create(recursive: true);
    return filesDir;
  }

  static Future<DatabaseApi> _openDatabase(
    String name,
    SecureStore store,
  ) async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final path = p.join(dir.path, '$name.sqlite');
    final filesDir = await prepareFileStorageDir(dir);

    final sqflite.Database database;
    if (Platform.isAndroid) {
      database = await sqflite.openDatabase(path);
    } else {
      ffi.sqfliteFfiInit();
      database = await ffi.databaseFactoryFfi.openDatabase(path);
    }

    return MatrixSdkDatabase.init(
      name,
      database: database,
      secureStorage: store.forSdk,
      fileStorageLocation: filesDir.uri,
      deleteFilesAfterDuration: const Duration(days: 30),
    );
  }

  Future<void> dispose() async {
    await _loginSub.cancel();
    await _stickyCollector.dispose();
    await client.dispose(closeDatabase: true);
  }
}

/// OIDC のトークンエンドポイントが返すエラーのうち、再試行しても回復しないもの。
/// `invalid_grant` は SDK 自身がセッションを破棄するためここには含めない。
const _finalOidcErrors = {
  'invalid_request',
  'invalid_client',
  'unauthorized_client',
  'unsupported_grant_type',
  'invalid_scope',
  'access_denied',
};

/// ソフトログアウト時のトークン更新ハンドラ。
///
/// matrix SDK は `onSoftLogout` の例外種別ごとに扱いを変える。
/// - [MatrixException] と `OidcException(error: 'invalid_grant')` はそのまま
///   投げて、レートリミット時の再試行やセッション破棄を SDK に任せる。
/// - 通信障害（[IOException]、タイムアウト、HTTP クライアントの例外）や
///   一時的なサーバーエラー、応答の解析失敗は次の sync で再試行させたいので
///   そのまま投げる。ここで clear するとローカルのセッションまで消えてしまう。
/// - リフレッシュトークンが無いなど再試行しても復帰できない状態と、恒久的な
///   OIDC エラーは SDK が握りつぶして softLoggedOut のままシェルに留まるので、
///   明示的に clear して loggedOut に遷移させログイン画面を出す。
Future<void> handleSoftLogout(Client client) async {
  if (!await _canRefreshSession(client)) {
    await _clearSessionAfterSoftLogoutFailure(
      client,
      StateError('リフレッシュトークンがないためセッションを更新できません'),
    );
    return;
  }
  try {
    await client.refreshAccessToken();
  } on OidcException catch (e) {
    if (!_finalOidcErrors.contains(e.error)) rethrow;
    await _clearSessionAfterSoftLogoutFailure(client, e);
  }
}

/// トークンを更新できるだけの情報が揃っているか。
Future<bool> _canRefreshSession(Client client) async {
  if (client.homeserver == null ||
      client.userID == null ||
      client.deviceID == null) {
    return false;
  }
  final stored = await client.database.getClient(client.clientName);
  return stored?.tryGet<String>('refresh_token') != null;
}

Future<void> _clearSessionAfterSoftLogoutFailure(
  Client client,
  Object error, [
  StackTrace? stackTrace,
]) async {
  log('client').warning('トークンを更新できないためセッションを破棄します', error, stackTrace);
  try {
    await client.clear(reason: SessionClearReason.softLogoutRefreshFailed);
  } catch (e, s) {
    // 握りつぶすと SDK が loggedIn を再発行してしまうため、再試行させ直す。
    log('client').severe('ソフトログアウト後のセッション破棄に失敗しました', e, s);
    rethrow;
  }
}

/// アプリ全体で 1 つの Client。main() で override する。
final clientProvider = Provider<Client>(
  (ref) => throw UnimplementedError('clientProvider は main() で override する'),
);

/// ログイン状態の変化。
final loginStateProvider = StreamProvider<LoginState>((ref) async* {
  final client = ref.watch(clientProvider);
  yield client.isLogged() ? LoginState.loggedIn : LoginState.loggedOut;
  yield* client.onLoginStateChanged.stream;
});

/// sync のたびに値が変わる（Room 一覧など、同期結果に依存する UI の再描画用）。
/// ローカル DB からのルーム一覧読み込み完了時にも 1 度更新し、初回 sync 前に
/// シェルを表示した場合でもキャッシュ済みルームがすぐ描画されるようにする。
final syncTickProvider = StreamProvider<int>((ref) {
  final client = ref.watch(clientProvider);
  var tick = 0;
  var disposed = false;
  final controller = StreamController<int>();
  void emit() {
    if (!disposed && !controller.isClosed) {
      controller.add(++tick);
    }
  }

  controller.add(tick);
  final roomsLoading = client.roomsLoading;
  if (roomsLoading != null) {
    unawaited(roomsLoading.then((_) => emit(), onError: (Object _) {}));
  }
  final sub = client.onSync.stream.listen(
    (_) => emit(),
    onError: (Object _) {},
  );
  ref.onDispose(() {
    disposed = true;
    unawaited(sub.cancel());
    unawaited(controller.close());
  });
  return controller.stream;
});
