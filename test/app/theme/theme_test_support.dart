// テーマ関連 Widget / UI テスト用の共通ヘルパー。

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class FailingPreferencesStore extends InMemorySharedPreferencesStore {
  FailingPreferencesStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      false;
}

class RejectingPreferencesStore extends InMemorySharedPreferencesStore {
  RejectingPreferencesStore(
    this.rejectSubstring, {
    Map<String, Object> data = const {},
  }) : super.withData(data);

  final String rejectSubstring;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (value.toString().contains(rejectSubstring)) return false;
    return super.setValue(valueType, key, value);
  }
}

class BlockingPreferencesStore extends InMemorySharedPreferencesStore {
  BlockingPreferencesStore() : super.empty();

  Completer<void>? gate;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final currentGate = gate;
    if (currentGate != null) await currentGate.future;
    return super.setValue(valueType, key, value);
  }
}

class FakeThemeFilePicker implements ThemeFilePicker {
  ThemePickedFile? pickResult;
  Object? pickError;
  bool saveResult = true;
  Object? saveError;

  int pickCalls = 0;
  int saveCalls = 0;
  String? dialogTitle;
  String? fileName;
  String? mimeType;
  Uint8List? bytes;

  @override
  Future<ThemePickedFile?> pickFile({String? dialogTitle}) async {
    pickCalls++;
    this.dialogTitle = dialogTitle;
    if (pickError != null) throw pickError!;
    return pickResult;
  }

  @override
  Future<bool> saveFile({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    saveCalls++;
    this.dialogTitle = dialogTitle;
    this.fileName = fileName;
    this.mimeType = mimeType;
    this.bytes = bytes;
    if (saveError != null) throw saveError!;
    return saveResult;
  }
}

class ThemeTestMockClient extends Mock implements Client {}

ThemeTestMockClient createThemeTestMockClient() {
  final client = ThemeTestMockClient();
  when(() => client.userID).thenReturn(const UserId('@me:example.org'));
  when(() => client.deviceName).thenReturn('device');
  when(() => client.deviceID).thenReturn(const DeviceId('DEV1'));
  when(() => client.fetchOwnProfile()).thenAnswer(
    (_) async =>
        Profile(userId: const UserId('@me:example.org'), displayName: 'Me'),
  );
  return client;
}

Future<ProviderContainer> pumpThemeEditor(
  WidgetTester tester, {
  AppThemeDefinition? initial,
  Map<String, Object> prefs = const {},
  Size size = const Size(1200, 900),
  bool failWrites = false,
  SharedPreferencesStorePlatform? store,
  ThemeFilePicker? picker,
}) async {
  if (store != null) {
    final original = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      SharedPreferencesStorePlatform.instance = original;
      SharedPreferences.resetStatic();
    });
  } else if (failWrites) {
    final original = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = FailingPreferencesStore();
    SharedPreferences.resetStatic();
    addTearDown(() {
      SharedPreferencesStorePlatform.instance = original;
      SharedPreferences.resetStatic();
    });
  } else {
    SharedPreferences.setMockInitialValues(prefs);
  }
  final container = ProviderContainer(
    overrides: [
      if (picker != null)
        themeFileServiceProvider.overrideWithValue(
          ThemeFileService(picker: picker),
        ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(themeSettingsProvider.future);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('openEditor'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ThemeEditorPage(initial: initial),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('openEditor')));
  await tester.pumpAndSettle();
  return container;
}

Future<void> enterThemeName(WidgetTester tester, String name) async {
  await tester.enterText(find.byKey(const Key('themeEditor.name')), name);
  await tester.pump();
}

AppPalette previewPalette(WidgetTester tester) {
  final theme = tester.widget<Theme>(
    find
        .ancestor(
          of: find.byKey(const Key('themeEditor.preview')),
          matching: find.byType(Theme),
        )
        .first,
  );
  return theme.data.extension<AppThemeData>()!.palette;
}

Future<ProviderContainer> pumpSettings(
  WidgetTester tester, {
  required ThemeTestMockClient client,
  List<AppThemeDefinition> custom = const [],
  String colorThemeId = AppBuiltinThemes.greenId,
  Size size = const Size(1000, 1000),
  String? rejectWriteContaining,
  ThemeFilePicker? picker,
}) async {
  final settings = ThemeSettings(
    colorThemeId: colorThemeId,
    customThemes: custom,
  );
  final rawSettings = jsonEncode(settings.toJson());
  if (rejectWriteContaining != null) {
    final original = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = RejectingPreferencesStore(
      rejectWriteContaining,
      data: {'flutter.theme_settings.v1': rawSettings},
    );
    SharedPreferences.resetStatic();
    addTearDown(() {
      SharedPreferencesStorePlatform.instance = original;
      SharedPreferences.resetStatic();
    });
  } else {
    SharedPreferences.setMockInitialValues({'theme_settings.v1': rawSettings});
  }
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      voiceCameraUiSupportedProvider.overrideWithValue(false),
      voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      if (picker != null)
        themeFileServiceProvider.overrideWithValue(
          ThemeFileService(picker: picker),
        ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(themeSettingsProvider.future);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final l10n = lookupAppLocalizations(const Locale('ja'));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SettingsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(l10n.settingsSectionTheme));
  await tester.pumpAndSettle();
  return container;
}

Future<void> openCustomThemeMenu(WidgetTester tester, String id) async {
  final menu = find.byKey(Key('settings.themeCustom.menu.$id'));
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
}
