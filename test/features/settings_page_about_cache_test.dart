// 設定画面のこのアプリについて節（キャッシュ使用量とクリア）の Widget テスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/app_cache.dart';
import 'package:sardry/features/settings/settings_about_section.dart';
import 'package:sardry/features/update/build_info.dart';
import 'package:sardry/features/update/update_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockAppCache extends Mock implements AppCache {}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  Future<void> pumpAbout(WidgetTester tester, AppCache cache) async {
    final container = ProviderContainer(
      overrides: [
        appCacheProvider.overrideWithValue(cache),
        buildInfoProvider.overrideWithValue(const BuildInfo()),
        updateSettingsProvider.overrideWithBuild(
          (ref, notifier) async => const UpdateSettings(),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SettingsAboutSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('画面を開いただけでは使用量を計算しない', (tester) async {
    final cache = _MockAppCache();
    await pumpAbout(tester, cache);

    expect(find.text(l10n.settingsAboutCacheTitle), findsOneWidget);
    expect(find.text(l10n.settingsAboutCacheUsageUncalculated), findsOneWidget);
    expect(find.byKey(const Key('settings.cache.calculate')), findsOneWidget);
    expect(find.byKey(const Key('settings.cache.clear')), findsOneWidget);
    verifyNever(() => cache.usageBytes());
  });

  testWidgets('「使用量を計算」を押すと計算中表示になり、結果を表示する', (tester) async {
    final cache = _MockAppCache();
    final completer = Completer<int>();
    when(() => cache.usageBytes()).thenAnswer((_) => completer.future);
    await pumpAbout(tester, cache);

    await tester.tap(find.byKey(const Key('settings.cache.calculate')));
    await tester.pump();

    expect(find.text(l10n.settingsAboutCacheUsageCalculating), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('settings.cache.calculate')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('settings.cache.clear')))
          .onPressed,
      isNull,
    );

    completer.complete(12 * 1024 * 1024 + 300 * 1024);
    await tester.pumpAndSettle();

    expect(find.text('12.3 MB'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('settings.cache.calculate')),
          )
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('settings.cache.clear')))
          .onPressed,
      isNotNull,
    );
    verify(() => cache.usageBytes()).called(1);
  });

  testWidgets('「キャッシュをクリア」で clear を呼び、0 B と完了通知を表示する', (tester) async {
    final cache = _MockAppCache();
    final completer = Completer<void>();
    when(() => cache.usageBytes()).thenAnswer((_) async => 5 * 1024 * 1024);
    when(() => cache.clear()).thenAnswer((_) => completer.future);
    await pumpAbout(tester, cache);

    await tester.tap(find.byKey(const Key('settings.cache.calculate')));
    await tester.pumpAndSettle();
    expect(find.text('5.0 MB'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings.cache.clear')));
    await tester.pump();

    expect(find.text(l10n.settingsAboutCacheClearing), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('settings.cache.calculate')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('settings.cache.clear')))
          .onPressed,
      isNull,
    );

    completer.complete();
    await tester.pumpAndSettle();

    verify(() => cache.clear()).called(1);
    expect(find.text('0 B'), findsOneWidget);
    expect(find.text(l10n.settingsAboutCacheCleared), findsOneWidget);
  });

  testWidgets('キャッシュのクリアに失敗するとエラーを表示し未計算に戻す', (tester) async {
    final cache = _MockAppCache();
    when(() => cache.usageBytes()).thenAnswer((_) async => 5 * 1024 * 1024);
    when(() => cache.clear()).thenAnswer((_) async => throw StateError('boom'));
    await pumpAbout(tester, cache);

    await tester.tap(find.byKey(const Key('settings.cache.calculate')));
    await tester.pumpAndSettle();
    expect(find.text('5.0 MB'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings.cache.clear')));
    await tester.pumpAndSettle();

    expect(
      find.text(l10n.settingsAboutCacheFailed('Bad state: boom')),
      findsOneWidget,
    );
    expect(find.text(l10n.settingsAboutCacheUsageUncalculated), findsOneWidget);
    expect(find.text('5.0 MB'), findsNothing);
    expect(find.text('0 B'), findsNothing);
  });

  testWidgets('使用量の計算に失敗するとエラーを表示し未計算のままにする', (tester) async {
    final cache = _MockAppCache();
    when(() => cache.usageBytes())
        .thenAnswer((_) async => throw StateError('ng'));
    await pumpAbout(tester, cache);

    await tester.tap(find.byKey(const Key('settings.cache.calculate')));
    await tester.pumpAndSettle();

    expect(
      find.text(l10n.settingsAboutCacheCalculateFailed('Bad state: ng')),
      findsOneWidget,
    );
    expect(find.text(l10n.settingsAboutCacheUsageUncalculated), findsOneWidget);
  });
}
