// 新しいビルドのバナーと、定期的な確認。

import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/features/update/build_info.dart';
import 'package:sardry/features/update/update_banner.dart';
import 'package:sardry/features/update/update_checker.dart';
import 'package:sardry/features/update/update_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _current = BuildInfo(
  channel: BuildChannel.nightly,
  versionName: '2026.12.13+100',
  buildNumber: 100,
  commitSha: 'aaaaaaa',
  repository: 'o/r',
);

final _remote = RemoteBuild(
  version: '2026.12.13+120',
  buildNumber: 120,
  commitSha: 'bbbbbbbcccc',
  pageUrl: Uri.parse('https://github.com/o/r/releases/tag/nightly'),
  title: '新しい機能',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('新しいビルドがあればバナーを出し、閉じると消える', (tester) async {
    final container = ProviderContainer.test(
      overrides: [
        buildInfoProvider.overrideWithValue(_current),
        updateHttpClientProvider.overrideWithValue(
          MockClient((_) async => http.Response('', 500)),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: UpdateBannerHost(child: Scaffold(body: Text('本体'))),
        ),
      ),
    );
    await tester.runAsync(() => container.read(updateSettingsProvider.future));
    await tester.pump();
    expect(find.textContaining('新しい Nightly ビルドがあります'), findsNothing);
    expect(find.text('本体'), findsOneWidget);

    // 確認の結果を直接入れる。
    container.read(updateCheckProvider.notifier).state = UpdateStatus(
      latest: _remote,
    );
    await tester.pump();
    expect(find.textContaining('新しい Nightly ビルドがあります: 120'), findsOneWidget);
    expect(find.text('本体'), findsOneWidget);

    await tester.tap(find.byTooltip('このビルドの通知を閉じる'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    expect(find.textContaining('新しい Nightly ビルドがあります'), findsNothing);
  });

  test('起動してしばらくしたら確かめ、そのあとも一定間隔で確かめる', () {
    fakeAsync((async) {
      var calls = 0;
      final container = ProviderContainer.test(
        overrides: [
          buildInfoProvider.overrideWithValue(_current),
          updateSettingsProvider.overrideWithBuild(
            (ref, notifier) async => const UpdateSettings(),
          ),
          updateHttpClientProvider.overrideWithValue(
            MockClient((_) async {
              calls++;
              return http.Response(
                jsonEncode({'build': 1, 'commit': 'x'}),
                200,
              );
            }),
          ),
        ],
      );
      container.listen(updateCheckProvider, (_, _) {});
      async.flushMicrotasks();
      expect(calls, 0);

      async.elapse(kUpdateCheckInitialDelay);
      expect(calls, 1);

      async.elapse(kUpdateCheckInterval - const Duration(minutes: 1));
      expect(calls, 1);
      async.elapse(const Duration(minutes: 1));
      expect(calls, 2);

      container.dispose();
      async.elapse(kUpdateCheckInterval * 2);
      expect(calls, 2);
    });
  });
}
