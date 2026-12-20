// デモデータで起動する（画面確認・スクリーンショット用）。
//   flutter build linux --debug -t integration_test/demo_main.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/core/logging.dart';
import 'package:sardry/platform/platform_init.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'support/demo_server.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupLogging();
  ffi.sqfliteFfiInit();
  sqflite.databaseFactory = ffi.databaseFactoryFfi;
  await ClientManager.initVodozemac();
  await initPlatformBeforeRun();
  final (client, _) = await createDemoClient();
  final container = ProviderContainer(
    overrides: [clientProvider.overrideWithValue(client)],
  );
  // 起動時の表示: スペース「開発チーム」の #一般
  container.read(navProvider.notifier)
    ..selectSpace(spaceId)
    ..openRoom(generalId);
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const PlatformIntegration(child: SardryApp()),
    ),
  );
}
