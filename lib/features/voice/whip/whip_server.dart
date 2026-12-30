// WHIP の HTTP サーバー。
//
// 既定は 127.0.0.1 だけの待受けで、他 PC からの接続を許可したときだけ
// 0.0.0.0 で待ち受ける。OBS から届く SDP オファーをセッションへ渡す。
// 待受けは、通話中に画面共有ピッカーの WHIP タブを開いている間だけ行う。
// トークンはログへ記録しない。

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/logging.dart';
import 'whip_models.dart';

/// リクエストボディの上限 (64 KiB)。SDP オファーはこれを越えない。
const int kWhipMaxBodyBytes = 64 * 1024;

/// セッションの作成を担う口。実装は flutter-webrtc のピア接続と
/// エンコード済みリレーを使う。
abstract interface class WhipSessionFactory {
  /// SDP オファーからセッションを作る。オファーが不正なら
  /// [FormatException] を投げる。
  Future<WhipServerSession> create(String offerSdp);
}

/// 作られたセッション。SDP アンサーと、終了を待つ Future を公開する。
abstract interface class WhipServerSession {
  /// SDP アンサー。
  String get answerSdp;

  /// セッションが終わるまで待つ。OBS の DELETE か接続断で終わる。
  Future<void> get done;

  /// セッションを閉じる。二重に閉じても例外は投げない。
  Future<void> close();
}

/// 既定ポートが他のサービスに使われている。
class WhipPortInUseException implements Exception {
  const WhipPortInUseException(this.port);

  final int port;

  @override
  String toString() => 'WHIP のポート $port はすでに使われています';
}

/// OBS を受け付ける WHIP のエンドポイント。
///
/// セッションは同時に 1 つだけ (使用中は 409)。トリクル ICE には対応せず、
/// PATCH は 405 を返す。
class WhipServer {
  WhipServer({required this.config, required this.sessionFactory});

  /// 待ち受けポートとベアラートークン。
  final WhipConfig config;

  /// セッションの作成を担う実装。
  final WhipSessionFactory sessionFactory;

  HttpServer? _server;
  String? _sessionId;
  WhipServerSession? _session;
  Future<void>? _closing;

  /// バインドしたポート。待受けしていなければ null。
  int? get boundPort => _server?.port;

  /// バインドしたアドレス (`127.0.0.1` か `0.0.0.0`)。待受けしていなければ null。
  InternetAddress? get boundAddress => _server?.address;

  /// 待受けを始める。ポートが使用中なら [WhipPortInUseException] を投げる。
  Future<void> start() async {
    if (_server != null) return;
    // 他 PC からの接続を許可している間だけ 0.0.0.0 で待ち受ける。
    final address = config.allowRemote
        ? InternetAddress.anyIPv4
        : InternetAddress.loopbackIPv4;
    final HttpServer server;
    try {
      server = await HttpServer.bind(address, config.port);
    } on SocketException catch (e) {
      if (_isAddressInUse(e)) {
        throw WhipPortInUseException(config.port);
      }
      rethrow;
    }
    _server = server;
    log('voice')
        .info('WHIP サーバーを ${server.address.address}:${server.port} で開始しました');
    unawaited(_accept(server));
  }

  /// 待受けとセッションを閉じる。
  Future<void> stop() async {
    final closing = _closing;
    if (closing != null) return closing;
    final task = _stop();
    _closing = task;
    try {
      await task;
    } finally {
      _closing = null;
    }
  }

  Future<void> _stop() async {
    final session = _session;
    _sessionId = null;
    _session = null;
    if (session != null) {
      try {
        await session.close();
      } on Object catch (e) {
        log('voice').fine('WHIP セッションの停止に失敗しました', e);
      }
    }
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
      log('voice').info('WHIP サーバーを停止しました');
    }
  }

  Future<void> _accept(HttpServer server) async {
    try {
      await for (final request in server) {
        unawaited(_handle(request));
      }
    } on Object catch (e) {
      // force で閉じたときに飛ぶため、停止中は期待どおりの動作。
      if (_server != null) {
        log('voice').warning('WHIP サーバーのリクエスト受信でエラー', e);
      }
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    final method = request.method;
    final response = request.response;
    var status = HttpStatus.notFound;
    String? answerBody;
    try {
      if (method == 'OPTIONS') {
        status = HttpStatus.noContent;
        response.headers.set(
          HttpHeaders.allowHeader,
          'OPTIONS, POST, DELETE, PATCH',
        );
        return;
      }
      final isRoot = path == '/whip';
      final sessionPath = _sessionIdOf(path);
      if (!isRoot && sessionPath == null) {
        status = HttpStatus.notFound;
        return;
      }
      switch (method) {
        case 'POST':
          if (!isRoot) {
            status = HttpStatus.methodNotAllowed;
            return;
          }
          final created = await _handlePost(request);
          status = created.status;
          if (created.sessionId != null) {
            response.headers
              ..set(HttpHeaders.locationHeader, '/whip/${created.sessionId}')
              ..contentType = ContentType('application', 'sdp');
            answerBody = created.answerSdp;
          }
        case 'DELETE':
          status = await _handleDelete(request, sessionPath);
        case 'PATCH':
          // トリクル ICE には対応しない。
          status = HttpStatus.methodNotAllowed;
        default:
          status = HttpStatus.methodNotAllowed;
      }
    } catch (e, s) {
      log('voice').warning('WHIP リクエストの処理に失敗しました', e, s);
      status = HttpStatus.internalServerError;
      answerBody = null;
    } finally {
      response.statusCode = status;
      if (answerBody != null) {
        response.write(answerBody);
      }
      log('voice').fine('WHIP $method $path -> $status');
      try {
        await response.close();
      } on Object catch (_) {
        // すでに閉じている (destroy 済みなど)。
      }
    }
  }

  Future<_WhipPostResult> _handlePost(HttpRequest request) async {
    if (!_authorized(request)) {
      request.response.headers.set(
        HttpHeaders.wwwAuthenticateHeader,
        'Bearer error="invalid_token"',
      );
      return const _WhipPostResult(HttpStatus.unauthorized);
    }
    final contentType = request.headers.contentType;
    if (contentType == null || contentType.mimeType != 'application/sdp') {
      return const _WhipPostResult(HttpStatus.unsupportedMediaType);
    }
    if (request.contentLength > kWhipMaxBodyBytes) {
      return const _WhipPostResult(HttpStatus.requestEntityTooLarge);
    }
    final body = await _readBody(request);
    if (body == null) {
      return const _WhipPostResult(HttpStatus.requestEntityTooLarge);
    }
    if (_sessionId != null) {
      return const _WhipPostResult(HttpStatus.conflict);
    }
    final WhipServerSession session;
    try {
      session = await sessionFactory.create(body);
    } on WhipUnsupportedVideoCodecException {
      // H.264 / AV1 が無いオファー (OBS のエンコーダー設定ミス)。
      return const _WhipPostResult(HttpStatus.notAcceptable);
    } on FormatException {
      return const _WhipPostResult(HttpStatus.badRequest);
    }
    final id = _newSessionId();
    _sessionId = id;
    _session = session;
    unawaited(
      session.done.whenComplete(() {
        if (_sessionId == id) {
          _sessionId = null;
          _session = null;
          log('voice').fine('WHIP セッション $id が終了しました');
        }
      }),
    );
    return _WhipPostResult(
      HttpStatus.created,
      sessionId: id,
      answerSdp: session.answerSdp,
    );
  }

  Future<int> _handleDelete(HttpRequest request, String? sessionId) async {
    if (!_authorized(request)) {
      request.response.headers.set(
        HttpHeaders.wwwAuthenticateHeader,
        'Bearer error="invalid_token"',
      );
      return HttpStatus.unauthorized;
    }
    if (sessionId == null || sessionId != _sessionId) {
      return HttpStatus.notFound;
    }
    final session = _session;
    _sessionId = null;
    _session = null;
    if (session != null) {
      try {
        await session.close();
      } on Object catch (e) {
        log('voice').fine('WHIP セッション $sessionId のクローズに失敗しました', e);
      }
    }
    return HttpStatus.ok;
  }

  bool _authorized(HttpRequest request) {
    final header = request.headers.value(HttpHeaders.authorizationHeader);
    if (header == null) return false;
    const scheme = 'Bearer ';
    if (!header.startsWith(scheme)) return false;
    return _constantTimeEquals(
      utf8.encode(header.substring(scheme.length)),
      utf8.encode(config.token),
    );
  }

  /// ベアラートークンを定数時間で比較する。長さが違っても早期に戻らない。
  bool _constantTimeEquals(List<int> a, List<int> b) {
    var diff = a.length ^ b.length;
    final max = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < max; i++) {
      diff |= (i < a.length ? a[i] : 0) ^ (i < b.length ? b[i] : 0);
    }
    return diff == 0;
  }

  /// ボディを読む。上限を越えたら null を返す (残りは捨てつつ読み切る)。
  Future<String?> _readBody(HttpRequest request) async {
    final builder = BytesBuilder(copy: false);
    var exceeded = false;
    try {
      await for (final chunk in request) {
        if (exceeded) continue;
        builder.add(chunk);
        if (builder.length > kWhipMaxBodyBytes) {
          // 上限超過。これ以上保持せず、接続を保つため読みだけは切る。
          exceeded = true;
          builder.clear();
        }
      }
    } catch (e) {
      log('voice').fine('WHIP リクエストのボディ読み取りに失敗しました', e);
      return exceeded ? null : '';
    }
    if (exceeded) return null;
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  /// `/whip/<id>` なら id、それ以外は null。
  String? _sessionIdOf(String path) {
    if (!path.startsWith('/whip/')) return null;
    final id = path.substring('/whip/'.length);
    if (id.isEmpty || id.contains('/')) return null;
    return id;
  }

  String _newSessionId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// ポートが他のプロセスに使われているかどうか。
  ///
  /// Dart は shared=false のバインド失敗を独自メッセージで返すため、
  /// エラーコードと文言の両方を見る。
  bool _isAddressInUse(SocketException e) {
    final code = e.osError?.errorCode ?? 0;
    // Linux の EADDRINUSE と Windows の WSAEADDRINUSE。
    if (code == 98 || code == 10048) return true;
    final message = e.osError?.message ?? '';
    return message.contains('Address already in use') ||
        message.contains('shared flag');
  }
}

final math.Random _random = math.Random.secure();

/// POST の結果。セッションを作れたときだけ ID と SDP アンサーを添える。
class _WhipPostResult {
  const _WhipPostResult(this.status, {this.sessionId, this.answerSdp});

  final int status;
  final String? sessionId;
  final String? answerSdp;
}
