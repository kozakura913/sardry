// WHIP 設定（ポートとベアラートークン）の永続化のテスト。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:sardry/features/voice/whip/whip_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('WhipSettingsStore', () {
    test('最初の読み込みでトークンを作り保存する', () async {
      final config = await const WhipSettingsStore().load();
      expect(config.port, kDefaultWhipPort);
      expect(config.token, isNotEmpty);
      // 32 バイトを base64url (パディングなし) にした長さ。
      expect(config.token.length, 43);
      expect(config.token, isNot(contains('=')));

      final again = await const WhipSettingsStore().load();
      expect(again.token, config.token);
      expect(again, config);
    });

    test('作り直すと別のトークンになり、保存される', () async {
      final first = await const WhipSettingsStore().load();
      final next = await const WhipSettingsStore().regenerateToken();
      expect(next.token, isNot(first.token));
      expect(next.port, first.port);

      final loaded = await const WhipSettingsStore().load();
      expect(loaded.token, next.token);
    });

    test('ポートを保存し、範囲外は丸める', () async {
      final store = const WhipSettingsStore();
      final saved = await store.savePort(16000);
      expect(saved.port, 16000);
      expect((await store.load()).port, 16000);

      expect((await store.savePort(1)).port, kMinWhipPort);
      expect((await store.load()).port, kMinWhipPort);
      expect((await store.savePort(99999)).port, kMaxWhipPort);
      expect((await store.load()).port, kMaxWhipPort);
    });

    test('他 PC からの接続は既定でオフで、保存すると再現する', () async {
      final store = const WhipSettingsStore();
      final first = await store.load();
      expect(first.allowRemote, kDefaultWhipAllowRemote);

      final saved = await store.saveAllowRemote(true);
      expect(saved.allowRemote, isTrue);
      // 他の設定はそのまま残す。
      expect(saved.port, first.port);
      expect(saved.token, first.token);

      final loaded = await store.load();
      expect(loaded.allowRemote, isTrue);
      expect((await store.saveAllowRemote(false)).allowRemote, isFalse);
      expect((await store.load()).allowRemote, isFalse);
    });

    test('プレビュー設定は既定 ON で、保存すると再現する', () async {
      final store = const WhipSettingsStore();
      expect(await store.loadPreviewEnabled(), kDefaultWhipPreviewEnabled);

      expect(await store.savePreviewEnabled(false), isFalse);
      expect(await store.loadPreviewEnabled(), isFalse);

      expect(await store.savePreviewEnabled(true), isTrue);
      expect(await store.loadPreviewEnabled(), isTrue);
    });

    test('壊れた JSON は既定値で読み直す', () async {
      SharedPreferences.setMockInitialValues({'voice_whip.v1': 'not json'});
      final config = await const WhipSettingsStore().load();
      expect(config.port, kDefaultWhipPort);
      expect(config.token, isNotEmpty);
    });

    test('型が合わないフィールドは既定値を使う', () async {
      SharedPreferences.setMockInitialValues({
        'voice_whip.v1': jsonEncode({'port': '15944', 'token': 42}),
      });
      final config = await const WhipSettingsStore().load();
      expect(config.port, kDefaultWhipPort);
      // 不正なトークンは作り直す。
      expect(config.token.length, 43);
    });

    test('allowRemote の型が不正なら既定値を使う', () async {
      SharedPreferences.setMockInitialValues({
        'voice_whip.v1': jsonEncode({
          'port': 16000,
          'token': 'saved-token',
          'allowRemote': 'yes',
        }),
      });
      final config = await const WhipSettingsStore().load();
      expect(config.port, 16000);
      expect(config.token, 'saved-token');
      expect(config.allowRemote, kDefaultWhipAllowRemote);
    });

    test('保存する JSON に allowRemote を含める', () async {
      final store = const WhipSettingsStore();
      final saved = await store.saveAllowRemote(true);
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(prefs.getString('voice_whip.v1')!) as Map;
      expect(raw['allowRemote'], isTrue);
      expect(raw['port'], saved.port);
      expect(raw['token'], saved.token);
    });
  });

  group('トークン生成', () {
    test('生成したトークンは重複しない', () {
      final tokens = {for (var i = 0; i < 32; i++) newWhipToken()};
      expect(tokens.length, 32);
    });
  });

  group('モデル', () {
    test('ポートの範囲丸め', () {
      expect(clampWhipPort(80), kMinWhipPort);
      expect(clampWhipPort(15944), 15944);
      expect(clampWhipPort(70000), kMaxWhipPort);
    });

    test('リレーのコーデック名から変換する', () {
      expect(WhipVideoCodec.fromName('h264'), WhipVideoCodec.h264);
      expect(WhipVideoCodec.fromName('AV1'), WhipVideoCodec.av1);
      expect(WhipVideoCodec.fromName('vp8'), isNull);
      expect(WhipVideoCodec.fromName(''), isNull);
    });

    test('toString はトークンを伏せる', () {
      final config = const WhipConfig(port: 15944, token: 'secret-token');
      expect(config.toString(), contains('15944'));
      expect(config.toString(), isNot(contains('secret-token')));
    });
  });
}
