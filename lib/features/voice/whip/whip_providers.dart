// WHIP サーバーとセッションを制御する Riverpod の Notifier。
//
// 対応環境では、通話中にピッカーの WHIP タブを開いている間だけサーバーを
// 動かす。タブを離れる・ダイアログを閉じるときは、共有していなければ
// セッションごと閉じる。共有中は「共有を開始」でダイアログを閉じても
// セッションと待受けを残し、OBS の配信が続く限り再共有できるようにする。
// 共有を止めてもセッションは OBS が配信をやめるまで残る (共有を開始した
// セッションを、共有の停止で閉さない)。通話から抜けるとすべて止まる。

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

import '../../../core/logging.dart';
import '../voice_controller.dart' show VoiceController, WhipScreenShareSource;
import '../voice_models.dart';
import '../voice_providers.dart';
import 'whip_models.dart';
import 'whip_server.dart';
import 'whip_session.dart';
import 'whip_settings.dart';

/// WHIP 入力が使えるか (Linux かつエンコード済みリレー対応のビルド)。
///
/// 開発者向け設定では判定しない。ネイティブ插件が無いテスト環境では
/// false になるため、UI テストでは override する。
final whipInputSupportedProvider = FutureProvider<bool>((ref) async {
  if (kIsWeb || !Platform.isLinux) return false;
  try {
    return await WhipWebRtcRelay.isSupported();
  } on Object catch (e) {
    log('voice').fine('WHIP リレーの対応状況を確認できませんでした', e);
    return false;
  }
});

/// WHIP の設定 (ポートとトークン)。
class WhipConfigNotifier extends AsyncNotifier<WhipConfig> {
  final _store = const WhipSettingsStore();

  @override
  Future<WhipConfig> build() => _store.load();

  /// ポートを保存する。サーバーが稼働中の場合は再起動する。
  Future<void> setPort(int port) async {
    final next = await _store.savePort(port);
    state = AsyncData(next);
  }

  /// ベアラートークンを作り直す。
  Future<void> regenerateToken() async {
    final next = await _store.regenerateToken();
    state = AsyncData(next);
  }
}

final whipConfigProvider =
    AsyncNotifierProvider<WhipConfigNotifier, WhipConfig>(
      WhipConfigNotifier.new,
    );

/// セッションの作成口。テストではネイティブ不要の偽物に override する。
final whipSessionFactoryProvider = Provider<WhipSessionFactory>(
  (_) => WhipSessionFactoryImpl(),
);

/// WHIP の URL (`http://127.0.0.1:<port>/whip`)。
String whipUrl(int port) => 'http://127.0.0.1:$port/whip';

/// WHIP サーバーとセッションの実行状態。
@immutable
class WhipRuntimeState {
  const WhipRuntimeState({
    this.server = const WhipServerStopped(),
    this.session,
    this.endedSeq = 0,
    this.endedReason,
  });

  /// 待受けの状態。
  final WhipServerState server;

  /// 現在のセッションの状態 (セッションがなければ null)。
  final WhipState? session;

  /// 直前に終わったセッションの通し番号 (UI が 1 回だけ通知できるように)。
  final int endedSeq;

  /// 直前に終わったセッションの終了理由。
  final WhipEndReason? endedReason;

  /// セッションがあり、最初のキーフレームまで届いていて共有を開始できるか。
  bool get canStartShare => session is WhipStateStreaming;

  WhipRuntimeState copyWith({
    WhipServerState? server,
    WhipState? session,
    bool clearSession = false,
    int? endedSeq,
    WhipEndReason? endedReason,
  }) => WhipRuntimeState(
    server: server ?? this.server,
    session: clearSession ? null : (session ?? this.session),
    endedSeq: endedSeq ?? this.endedSeq,
    endedReason: endedReason ?? this.endedReason,
  );
}

/// WHIP サーバーとセッションのライフサイクルを管理する。
class WhipRuntime extends Notifier<WhipRuntimeState> {
  WhipServer? _server;
  WhipConfig? _serverConfig;
  WhipObservableSession? _session;
  StreamSubscription<WhipState>? _sessionStateSub;

  /// WHIP タブが開かれているか。
  bool _tabOpen = false;

  /// プロバイダ破棄済み (マイクロタスクからの遅延同期のガード)。
  bool _disposed = false;

  /// 「共有を開始」でハンドオフ中 (タブは閉じたが、共有開始まで残す)。
  bool _handoff = false;

  /// WHIP での共有が有効か。
  bool _shareActive = false;

  /// 一度でも共有を開始したセッションか。
  ///
  /// 共有を開始したセッションは、共有を止めても OBS が配信をやめるまで残す
  /// (そのまま再共有できる)。タブを閉じた直後に共有の停止だけで消えると、
  /// 配信中のピア接続を無駄に破壊することになる。
  bool _shareStarted = false;

  int _endedSeq = 0;

  @override
  WhipRuntimeState build() {
    // 通話の状態を見て、切断したらサーバーとセッションを止める。
    // 共有が止まったとき (_shareActive のまま screenShareEnabled が落ちた) は
    // 共有だけを止めた状態なので、セッションは OBS の配信終了まで残す。
    // ライフサイクルコールバック内で Ref を使えないため、同期は翌マイクロタスクへ回す。
    ref.listen(voiceCallStateProvider, (prev, next) {
      final wasCall = _inCallFrom(prev);
      final nowCall = _inCallFrom(next);
      var changed = wasCall != nowCall;
      if (_shareActive) {
        final wasSharing = prev?.value?.screenShareEnabled ?? false;
        final nowSharing = next.value?.screenShareEnabled ?? false;
        if (wasSharing && !nowSharing) {
          _shareActive = false;
          changed = true;
        }
      }
      if (changed) scheduleMicrotask(_runSync);
    });
    // 設定 (ポート・トークン) の変更は、稼働中のサーバーに即反映する。
    ref.listen(whipConfigProvider, (prev, next) {
      final current = _serverConfig;
      final changed = next.value;
      if (_server != null && current != null && changed != current) {
        scheduleMicrotask(() async {
          if (_disposed) return;
          await _restartServer();
        });
      }
    });
    ref.onDispose(() {
      _disposed = true;
      _tabOpen = false;
      _handoff = false;
      _shareActive = false;
      _shareStarted = false;
      // 破棄中なので state の更新と Ref 使用はしない (publish: false)。
      unawaited(_tearDownSession());
      unawaited(_stopServer(publish: false));
    });
    return const WhipRuntimeState();
  }

  bool _inCallFrom(AsyncValue<VoiceCallState>? value) {
    final call = value?.value;
    return call != null && call.isActive;
  }

  bool _inCall() => _inCallFrom(ref.read(voiceCallStateProvider));

  /// マイクロタスクから呼ぶ同期 (ライフサイクルコールバックの Ref 制限を避ける)。
  void _runSync() {
    if (_disposed) return;
    unawaited(_sync());
  }

  // ---------------------------------------------------------------- 公開操作

  /// WHIP タブを開いた。
  Future<void> openTab() async {
    _tabOpen = true;
    await _sync();
  }

  /// WHIP タブを離れた (ピッカーを閉じたときも含む)。
  Future<void> closeTab() async {
    _tabOpen = false;
    await _sync();
  }

  /// 「共有を開始」のハンドオフ。タブを閉じてもセッションを残す。
  void beginHandoff() {
    _handoff = true;
  }

  /// 現在共有できるソース (リレーができていて配信中のセッション)。
  WhipScreenShareSource? get shareSource {
    final session = _session;
    if (session == null || session.relaySourceId == null) return null;
    return _WhipShareHandle(session);
  }

  /// 現在のセッションのリレー統計 (セッションがなければ null)。
  Future<WhipRelayStats?> currentStats() async {
    final session = _session;
    if (session == null) return null;
    return session.stats();
  }

  /// 送信側 (OBS) にキーフレームを要求する。
  Future<void> requestKeyFrame() async {
    try {
      await _session?.requestKeyFrame();
    } on Object catch (e) {
      log('voice').fine('WHIP のキーフレーム要求に失敗しました', e);
    }
  }

  /// WHIP で画面共有を開始する。
  ///
  /// 開始できないときは何もしない (共有中・セッションなしなど)。失敗時は
  /// 例外を呼び出し側へ渡す。
  Future<void> startShare(
    VoiceController controller, {
    String? sourceName,
  }) async {
    final handle = shareSource;
    if (handle == null || _shareActive) return;
    _handoff = false;
    _shareActive = true;
    try {
      await controller.startWhipScreenShare(handle, sourceName: sourceName);
      // 共有を一度でも開始したセッションは、共有を止めても残す。
      _shareStarted = true;
    } on Object {
      _shareActive = false;
      rethrow;
    } finally {
      await _sync();
    }
  }

  // ---------------------------------------------------------------- 内部制御

  /// 状態規則に従い、サーバーとセッションの起動・停止をまとめて反映する。
  Future<void> _sync() async {
    final inCall = _inCall();
    // タブも開いておらず共有もしていないのに OBS だけ繋がっている状態は
    // 残さない (設定画面だけを開いているときなど)。一度共有を開始した
    // セッションは、共有を止めても OBS の配信が続く限り残す。
    // 通話から抜けたときは共有の有無にかかわらず閉じる。
    if (_session != null &&
        (!inCall ||
            (!_tabOpen && !_shareActive && !_handoff && !_shareStarted))) {
      await _tearDownSession();
    }
    final wantServer =
        inCall && (_tabOpen || _session != null || _shareActive || _handoff);
    if (wantServer) {
      await _ensureServer();
    } else {
      await _stopServer();
    }
  }

  Future<void> _restartServer() async {
    await _stopServer();
    await _sync();
  }

  Future<void> _ensureServer() async {
    if (_server != null) return;
    final config = ref.read(whipConfigProvider).value;
    if (config == null) return;
    final server = WhipServer(
      config: config,
      sessionFactory: _RuntimeSessionFactory(
        this,
        ref.read(whipSessionFactoryProvider),
      ),
    );
    try {
      await server.start();
    } on Object catch (e) {
      log('voice').warning('WHIP サーバーの起動に失敗しました', e);
      state = state.copyWith(server: WhipServerStartFailed(e));
      return;
    }
    _server = server;
    _serverConfig = config;
    state = state.copyWith(
      server: WhipServerListening(server.boundPort ?? config.port),
    );
  }

  Future<void> _stopServer({bool publish = true}) async {
    final server = _server;
    _server = null;
    _serverConfig = null;
    if (server != null) {
      try {
        await server.stop();
      } on Object catch (e) {
        log('voice').fine('WHIP サーバーの停止に失敗しました', e);
      }
    }
    if (!publish) return;
    state = state.copyWith(server: const WhipServerStopped());
  }

  /// セッションが作られたときの受け口 (`_RuntimeSessionFactory` から呼ぶ)。
  void _adoptSession(WhipObservableSession session) {
    _session = session;
    _sessionStateSub = session.states.listen(
      (s) {
        if (!identical(_session, session)) return;
        state = state.copyWith(session: s);
      },
      onError: (Object e) {
        log('voice').fine('WHIP セッション状態の受信でエラー', e);
      },
    );
    unawaited(session.done.then((_) => _handleSessionDone(session)));
    state = state.copyWith(session: session.currentState);
    unawaited(_sync());
  }

  Future<void> _handleSessionDone(WhipObservableSession session) async {
    if (_disposed || !identical(_session, session)) return;
    await _tearDownSession();
    final reason = session.endReason ?? WhipEndReason.clientClosed;
    _endedSeq++;
    state = state.copyWith(
      clearSession: true,
      endedSeq: _endedSeq,
      endedReason: reason,
    );
    if (_shareActive) {
      _shareActive = false;
      // OBS の配信終了で共有も止める (理由は通話画面がスナックバーで出す)。
      try {
        await ref.read(voiceControllerProvider).stopScreenShare();
      } on Object catch (e) {
        log('voice').warning('OBS 終了時の画面共有停止に失敗しました', e);
      }
    }
    await _sync();
  }

  Future<void> _tearDownSession() async {
    final session = _session;
    _session = null;
    _shareStarted = false;
    await _sessionStateSub?.cancel();
    _sessionStateSub = null;
    if (session != null) {
      try {
        await session.close();
      } on Object catch (e) {
        log('voice').fine('WHIP セッションの停止に失敗しました', e);
      }
    }
  }
}

/// 作られたセッションをランタイムへ引き渡すセッションファクトリ。
class _RuntimeSessionFactory implements WhipSessionFactory {
  _RuntimeSessionFactory(this._runtime, this._impl);

  final WhipRuntime _runtime;
  final WhipSessionFactory _impl;

  @override
  Future<WhipServerSession> create(String offerSdp) async {
    final session = await _impl.create(offerSdp);
    if (session is WhipObservableSession) {
      _runtime._adoptSession(session);
    }
    return session;
  }
}

/// セッションを共有ソースとして公開する薄いアダプタ。
class _WhipShareHandle implements WhipScreenShareSource {
  _WhipShareHandle(this._session);

  final WhipObservableSession _session;

  @override
  String get sourceId => _session.relaySourceId ?? '';

  @override
  WhipVideoCodec get codec => _session.videoCodec;

  @override
  bool get hasAudio => _session.audioRelayEnabled;
}

final whipRuntimeProvider = NotifierProvider<WhipRuntime, WhipRuntimeState>(
  WhipRuntime.new,
);
