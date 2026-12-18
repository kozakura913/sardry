// WHIP の設定のモデルと永続化。
//
// ポートとベアラートークンを shared_preferences に保存する。機能の有効化は
// 保存せず、対応環境では常に使えるようにする。

import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging.dart';
import 'whip_models.dart';

/// WHIP の設定を shared_preferences に保存する。
///
/// 読み書きに失敗しても例外は投げない (通話や UI を止めないためログだけ残す)。
class WhipSettingsStore {
  const WhipSettingsStore();

  static const _key = 'voice_whip.v1';

  /// 保存された設定を読む。トークンがまだ無い場合は作って保存する。
  Future<WhipConfig> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      var port = kDefaultWhipPort;
      var token = '';
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final rawPort = decoded['port'];
          if (rawPort is num) {
            port = clampWhipPort(rawPort.toInt());
          } else if (rawPort != null) {
            log('voice')
                .fine('WHIP 設定の port の型が不正なため既定値を使います: ${rawPort.runtimeType}');
          }
          final rawToken = decoded['token'];
          if (rawToken is String) {
            token = rawToken;
          } else if (rawToken != null) {
            log('voice').fine('WHIP 設定の token の型が不正なため作り直します');
          }
        } else {
          log('voice').warning('保存された WHIP 設定が JSON オブジェクトではないため無視します');
        }
      }
      if (token.isEmpty) {
        token = newWhipToken();
        await _write(prefs, port: port, token: token);
      }
      return WhipConfig(port: port, token: token);
    } on Object catch (e) {
      log('voice').warning('保存された WHIP 設定の読み込みに失敗しました', e);
      return WhipConfig(port: kDefaultWhipPort, token: newWhipToken());
    }
  }

  /// ポートを保存する。範囲外の値は丸める。
  Future<WhipConfig> savePort(int port) =>
      _saveField(port: clampWhipPort(port));

  /// ベアラートークンを作り直す (OBS 側でも貼り直しが必要)。
  Future<WhipConfig> regenerateToken() => _saveField(token: newWhipToken());

  Future<WhipConfig> _saveField({int? port, String? token}) async {
    final current = await load();
    final next = current.copyWith(
      port: port ?? current.port,
      token: token ?? current.token,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await _write(prefs, port: next.port, token: next.token);
    } on Object catch (e) {
      log('voice').warning('WHIP 設定の保存に失敗しました', e);
    }
    return next;
  }

  Future<void> _write(
    SharedPreferences prefs, {
    required int port,
    required String token,
  }) => prefs.setString(_key, jsonEncode({'port': port, 'token': token}));
}

/// 32 バイトの乱数を base64url (パディングなし) にしたトークンを作る。
///
/// トークンそのものは返すが、ログへは決して出さない。
String newWhipToken() {
  final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

final math.Random _random = math.Random.secure();
