import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show Client;
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'app/app.dart';
import 'app/nav_restore.dart';
import 'app/navigation.dart';
import 'core/client_manager.dart';
import 'core/logging.dart';
import 'features/voice/whip/whip_webrtc_init.dart';
import 'platform/platform_init.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupLogging();

  // デスクトップでは sqflite の既定ファクトリを FFI にする
  // （画像キャッシュ flutter_cache_manager が sqflite を使うため）。
  if (!Platform.isAndroid) {
    ffi.sqfliteFfiInit();
    sqflite.databaseFactory = ffi.databaseFactoryFfi;
  }

  // LiveKit が flutter_webrtc を触る前にプラグインを初期化する。
  // field trial はプロセスグローバルで、最初の initialize() だけが
  // 効く (呼ばないと最初のメソッド呼び出しで既定オプションにより
  // 初期化されてしまう)。
  await initializeWebRtcForWhip();

  await initPlatformBeforeRun();
  final manager = await ClientManager.create();

  final container = ProviderContainer(
    overrides: [clientProvider.overrideWithValue(manager.client)],
  );

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const PlatformIntegration(child: MatrixVoiceApp()),
    ),
  );

  // 前回開いていた場所の復元は、初回フレームを妨げないよう非同期で行う。
  // ルーム一覧の読み込みが遅いアカウントでも、起動後に復元できる。
  unawaited(_restoreStartupNavLocation(container, manager.client));
}

Future<void> _restoreStartupNavLocation(
  ProviderContainer container,
  Client client,
) async {
  try {
    final startup = await loadStartupNavLocation(
      client,
      container.read(navLocationStoreProvider),
    );
    if (startup == null || !client.isLogged()) return;
    container.read(navProvider.notifier).restore(startup);
  } catch (e, s) {
    log('navigation').warning('起動時の前回の場所の復元に失敗しました', e, s);
  }
}
