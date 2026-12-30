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

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:logger/logger.dart' as pkglg;
import 'package:meta/meta.dart';

import '../../../core/logging.dart';
import '../voice_controller.dart' show VoiceController, WhipScreenShareSource;
import '../voice_models.dart';
import '../voice_providers.dart';
import 'whip_models.dart';
import 'whip_server.dart';
import 'whip_session.dart';
import 'whip_settings.dart';
import 'whip_webrtc_init.dart' show whipNativeLogsConfigured;

/// WHIP 入力を使うためのプラットフォームか。
///
/// Web は対象外。Linux と Windows のデスクトップビルドは、ネイティブの
/// エンコード済みリレーがあれば使える。
bool isWhipInputPlatformSupported({
  bool? isWeb,
  bool? isLinux,
  bool? isWindows,
}) {
  if (isWeb ?? kIsWeb) return false;
  return (isLinux ?? Platform.isLinux) || (isWindows ?? Platform.isWindows);
}

/// WHIP 入力が使えるか (Linux / Windows でエンコード済みリレー対応のビルド)。
///
/// 開発者向け設定では判定しない。ネイティブ插件が無いテスト環境では
/// false になるため、UI テストでは override する。
final whipInputSupportedProvider = FutureProvider<bool>((ref) async {
  if (!isWhipInputPlatformSupported()) return false;
  try {
    return await WhipWebRtcRelay.isSupported();
  } on Object catch (e) {
    log('voice').fine('WHIP リレーの対応状況を確認できませんでした', e);
    return false;
  }
});

/// WHIP の設定 (ポート・トークン・他 PC からの接続)。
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

  /// 他 PC からの接続を受け付けるかを保存する (稼働中は設定変更で再起動する)。
  Future<void> setAllowRemote(bool allowRemote) async {
    final next = await _store.saveAllowRemote(allowRemote);
    state = AsyncData(next);
  }
}

final whipConfigProvider =
    AsyncNotifierProvider<WhipConfigNotifier, WhipConfig>(
      WhipConfigNotifier.new,
    );

/// OBS 入力のプレビューを表示するか (設定画面で切り替え、保存する)。
class WhipPreviewSettingsNotifier extends AsyncNotifier<bool> {
  final _store = const WhipSettingsStore();

  @override
  Future<bool> build() => _store.loadPreviewEnabled();

  Future<void> setEnabled(bool enabled) async {
    final next = await _store.savePreviewEnabled(enabled);
    state = AsyncData(next);
  }
}

final whipPreviewEnabledProvider =
    AsyncNotifierProvider<WhipPreviewSettingsNotifier, bool>(
      WhipPreviewSettingsNotifier.new,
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
    this.previewSource,
    this.shareActive = false,
    this.endedSeq = 0,
    this.endedReason,
  });

  /// 待受けの状態。
  final WhipServerState server;

  /// 現在のセッションの状態 (セッションがなければ null)。
  final WhipState? session;

  /// プレビュー描画用の受信トラック (セッション・トラックがなければ null)。
  final WhipPreviewSource? previewSource;

  /// 「共有を開始」で WHIP 共有が始まっているか。
  final bool shareActive;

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
    WhipPreviewSource? previewSource,
    bool clearPreviewSource = false,
    bool? shareActive,
    int? endedSeq,
    WhipEndReason? endedReason,
  }) => WhipRuntimeState(
    server: server ?? this.server,
    session: clearSession ? null : (session ?? this.session),
    previewSource: clearPreviewSource
        ? null
        : (previewSource ?? this.previewSource),
    shareActive: shareActive ?? this.shareActive,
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
  StreamSubscription<WhipPreviewSource?>? _previewSourceSub;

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

  /// プレビュー設定 (保存値)。既定は ON。
  bool _previewWanted = kDefaultWhipPreviewEnabled;

  /// プレビューを描画中のオーナー (参照カウント)。
  final Set<Object> _previewOwners = <Object>{};

  /// 現在のセッションへ適用済みのプレビュー状態。
  bool? _appliedPreview;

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
    _previewWanted =
        ref.read(whipPreviewEnabledProvider).value ??
        kDefaultWhipPreviewEnabled;
    ref.listen(whipPreviewEnabledProvider, (prev, next) {
      final enabled = next.value ?? kDefaultWhipPreviewEnabled;
      if (_previewWanted == enabled) return;
      _previewWanted = enabled;
      _applyPreview();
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
      _previewOwners.clear();
      _appliedPreview = null;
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

  /// プレビューを描画中のオーナーを登録する (同じオーナーの重複は数えない)。
  void acquirePreview(Object owner) {
    if (_disposed || !_previewOwners.add(owner)) return;
    _applyPreview();
  }

  /// プレビューのオーナーを解除する。最後のオーナーが消えたらデコードを止める。
  void releasePreview(Object owner) {
    if (!_previewOwners.remove(owner)) return;
    _applyPreview();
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
    state = state.copyWith(shareActive: true);
    try {
      await controller.startWhipScreenShare(handle, sourceName: sourceName);
      // 共有を一度でも開始したセッションは、共有を止めても残す。
      _shareStarted = true;
    } on Object {
      _shareActive = false;
      state = state.copyWith(shareActive: false);
      rethrow;
    } finally {
      await _sync();
    }
  }

  bool get _previewRequested =>
      _previewWanted && _previewOwners.isNotEmpty && _session != null;

  /// 現在のセッションへプレビューの希望状態を反映する。
  void _applyPreview() {
    final session = _session;
    if (session == null) {
      _appliedPreview = null;
      return;
    }
    final desired = _previewRequested;
    if (_appliedPreview == desired) return;
    _appliedPreview = desired;
    unawaited(
      session.setPreviewEnabled(desired).catchError((Object e) {
        // セッションが直前に終わっていた場合は無視する。
        log('voice').fine('WHIP プレビューの設定を適用できませんでした', e);
      }),
    );
  }

  // ---------------------------------------------------------------- 内部制御

  /// 状態規則に従い、サーバーとセッションの起動・停止をまとめて反映する。
  Future<void> _sync() async {
    if (state.shareActive != _shareActive) {
      state = state.copyWith(shareActive: _shareActive);
    }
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
      server: WhipServerListening(
        server.boundPort ?? config.port,
        allowRemote: config.allowRemote,
      ),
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

  /// libwebrtc ネイティブログの中継をプロセスで 1 回だけ有効にしたか。
  static bool _nativeLogsEnabled = false;

  /// WHIP 診断のため、libwebrtc のネイティブ警告をアプリログへ流す。
  ///
  /// 「Can't encode frame」「dependency descriptor 失敗」など、パススルーの
  /// 故障原因はネイティブログにしか出ない。debug ビルドの WHIP セッションで
  /// だけ有効にする (一般共有のノイズを避ける)。
  /// flutter_webrtc は `package:logger` の Logger を要求するので、受け口は
  /// そちらの Output にし、実体はアプリ共通ログ (`log('webrtc')`) へ流す。
  static void _enableNativeLogs() {
    if (_nativeLogsEnabled || whipNativeLogsConfigured) return;
    // flutter_test は binding を初期化しないテストもあるため、テスト実行時は
    // 中継しない (EventChannel の購読が zone 例外になる)。
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _nativeLogsEnabled = true;
    try {
      rtc.Helper.setLogger(
        pkglg.Logger(
          filter: _NativeLogPassFilter(),
          printer: pkglg.SimplePrinter(colors: false),
          output: _NativeLogOutput(),
        ),
        'warning',
      );
    } on Object catch (e) {
      // テスト環境など、flutter_webrtc のイベントチャネルが使えない場合は
      // 中継なしで続行する。
      log('voice').fine('WHIP のネイティブログ中継を有効にできませんでした', e);
    }
  }

  /// セッションが作られたときの受け口 (`_RuntimeSessionFactory` から呼ぶ)。
  void _adoptSession(WhipObservableSession session) {
    if (kDebugMode) _enableNativeLogs();
    _session = session;
    // セッションのリレーはプレビュー無効で始まるため、既定の false は
    // 適用済みとして扱い、要求が変わるまでネイティブへ触らない。
    _appliedPreview = false;
    _sessionStateSub = session.states.listen(
      (s) {
        if (!identical(_session, session)) return;
        state = state.copyWith(session: s);
      },
      onError: (Object e) {
        log('voice').fine('WHIP セッション状態の受信でエラー', e);
      },
    );
    _previewSourceSub = session.previewSourceChanges.listen(
      (source) {
        if (!identical(_session, session)) return;
        state = state.copyWith(
          previewSource: source,
          clearPreviewSource: source == null,
        );
      },
      onError: (Object e) {
        log('voice').fine('WHIP プレビュートラックの変化の受信でエラー', e);
      },
    );
    unawaited(session.done.then((_) => _handleSessionDone(session)));
    state = state.copyWith(
      session: session.currentState,
      previewSource: session.previewSource,
      clearPreviewSource: session.previewSource == null,
    );
    _applyPreview();
    unawaited(_sync());
  }

  Future<void> _handleSessionDone(WhipObservableSession session) async {
    if (_disposed || !identical(_session, session)) return;
    await _tearDownSession();
    final reason = session.endReason ?? WhipEndReason.clientClosed;
    _endedSeq++;
    state = state.copyWith(
      clearSession: true,
      clearPreviewSource: true,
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
    _appliedPreview = null;
    await _sessionStateSub?.cancel();
    _sessionStateSub = null;
    await _previewSourceSub?.cancel();
    _previewSourceSub = null;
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

  @override
  Future<WhipRelayStats?> stats() => _session.stats();
}

final whipRuntimeProvider = NotifierProvider<WhipRuntime, WhipRuntimeState>(
  WhipRuntime.new,
);

/// ネイティブログのフィルタ (深刻度は libwebrtc 側で `warning` 以上に絞済み)。
class _NativeLogPassFilter extends pkglg.LogFilter {
  @override
  bool shouldLog(pkglg.LogEvent event) => true;
}

/// flutter_webrtc が要求する `package:logger` の受け口。実体はアプリ共通ログ
/// (`log('webrtc')`) へ流す。
class _NativeLogOutput extends pkglg.LogOutput {
  @override
  void output(pkglg.OutputEvent event) {
    log('webrtc').warning(event.lines.join('\n'));
  }
}
