// 新しいビルドの確認（Releases の nightly の nightly.json）。

import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sardry/features/update/build_info.dart';
import 'package:sardry/features/update/update_checker.dart';
import 'package:sardry/features/update/update_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _repo = 'shiroha-a/niboshi';
const _current = BuildInfo(
  channel: BuildChannel.nightly,
  versionName: '2026.12.13+100',
  buildNumber: 100,
  commitSha: 'aaaaaaa1111',
  repository: _repo,
);

Map<String, Object?> _manifest({
  String version = '2026.12.13+120',
  int build = 120,
  String commit = 'bbbbbbb2222',
  String title = '新機能 (#80)',
}) => {
  'version': version,
  'build': build,
  'commit': commit,
  'title': title,
  'created_at': '2026-12-13T08:00:00Z',
};

http.Response _ok(Map<String, Object?> manifest) => http.Response.bytes(
  utf8.encode(jsonEncode(manifest)),
  200,
  headers: {'content-type': 'application/octet-stream'},
);

RemoteBuild _remote({int build = 120, String commit = 'bbbbbbb2222'}) =>
    RemoteBuild.fromManifest(
      _manifest(build: build, commit: commit),
      repository: _repo,
    )!;

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  group('BuildChannel', () {
    test('--dart-define の値を解釈し、未知の値は開発ビルド', () {
      expect(BuildChannel.parse('nightly'), BuildChannel.nightly);
      expect(BuildChannel.parse('debug'), BuildChannel.debug);
      expect(BuildChannel.parse('release'), BuildChannel.release);
      expect(BuildChannel.parse(' Nightly '), BuildChannel.nightly);
      expect(BuildChannel.parse('DEBUG'), BuildChannel.debug);
      expect(BuildChannel.parse(''), BuildChannel.dev);
      expect(BuildChannel.parse('unknown'), BuildChannel.dev);
    });
  });

  group('BuildInfo', () {
    test('Nightly のビルド番号とリポジトリがあれば CI のビルド', () {
      expect(_current.isNightly, isTrue);
      expect(_current.isCiBuild, isTrue);
      expect(_current.label(l10n), 'ビルド 100（aaaaaaa）');
      expect(const BuildInfo().isCiBuild, isFalse);
      expect(const BuildInfo().label(l10n), '開発ビルド');
      expect(const BuildInfo(buildNumber: 1).isCiBuild, isFalse);
      expect(const BuildInfo(buildNumber: 1).label(l10n), '開発ビルド');
    });

    test('デバッグ・リリースビルドは更新を確認しない', () {
      const debug = BuildInfo(
        channel: BuildChannel.debug,
        buildNumber: 100,
        commitSha: 'aaaaaaa1111',
        repository: _repo,
      );
      expect(debug.isNightly, isFalse);
      expect(debug.isCiBuild, isFalse);
      expect(debug.label(l10n), '開発ビルド');

      const debugWithVersion = BuildInfo(
        channel: BuildChannel.debug,
        versionName: '1.0.0+1',
      );
      expect(debugWithVersion.isCiBuild, isFalse);
      expect(debugWithVersion.label(l10n), '1.0.0+1');

      const release = BuildInfo(
        channel: BuildChannel.release,
        versionName: '1.0.0+1',
        buildNumber: 100,
        commitSha: 'aaaaaaa1111',
        repository: _repo,
      );
      expect(release.isCiBuild, isFalse);
    });
  });

  group('formatUpdateError', () {
    test('すべてのエラーコードをユーザー向け文言に変換する', () {
      expect(
        formatUpdateError(
          const UpdateCheckFailure(UpdateCheckErrorCode.rateLimited),
          l10n,
        ),
        l10n.updateErrorRateLimited,
      );
      expect(
        formatUpdateError(
          const UpdateCheckFailure(
            UpdateCheckErrorCode.httpError,
            statusCode: 502,
          ),
          l10n,
        ),
        l10n.updateErrorHttp(502),
      );
      expect(
        formatUpdateError(
          const UpdateCheckFailure(UpdateCheckErrorCode.invalidManifest),
          l10n,
        ),
        l10n.updateErrorInvalidManifest,
      );
      expect(
        formatUpdateError(
          const UpdateCheckFailure(UpdateCheckErrorCode.connectionFailed),
          l10n,
        ),
        l10n.updateErrorConnectionFailed,
      );
    });
  });

  group('RemoteBuild.fromManifest', () {
    test('必要な値を取り出し、ページはリリースの nightly', () {
      final b = _remote();
      expect(b.version, '2026.12.13+120');
      expect(b.buildNumber, 120);
      expect(b.shortSha, 'bbbbbbb');
      expect(b.title, '新機能 (#80)');
      expect(
        b.pageUrl.toString(),
        'https://github.com/shiroha-a/niboshi/releases/tag/nightly',
      );
      expect(b.createdAt, DateTime.utc(2026, 12, 13, 8));
    });

    test('version は任意で、欠けていても・不正でも無視する', () {
      final missing = RemoteBuild.fromManifest(
        {..._manifest()}..remove('version'),
        repository: _repo,
      );
      expect(missing, isNotNull);
      expect(missing!.version, isNull);
      expect(missing.buildNumber, 120);

      final invalidType = RemoteBuild.fromManifest({
        ..._manifest(),
        'version': 120,
      }, repository: _repo);
      expect(invalidType, isNotNull);
      expect(invalidType!.version, isNull);

      final empty = RemoteBuild.fromManifest({
        ..._manifest(),
        'version': '',
      }, repository: _repo);
      expect(empty, isNotNull);
      expect(empty!.version, isNull);
    });

    test('欠けた値・型の違う値は使わない', () {
      expect(
        RemoteBuild.fromManifest({
          ..._manifest(),
          'build': '120',
        }, repository: _repo),
        isNull,
      );
      expect(
        RemoteBuild.fromManifest(
          {..._manifest()}..remove('commit'),
          repository: _repo,
        ),
        isNull,
      );
      expect(
        RemoteBuild.fromManifest({
          ..._manifest(),
          'commit': '',
        }, repository: _repo),
        isNull,
      );
    });
  });

  group('isNewerBuild', () {
    test('ビルド番号が大きく、コミットが違えば新しい', () {
      expect(isNewerBuild(_current, _remote()), isTrue);
    });

    test('同じか古い番号は新しくない', () {
      expect(isNewerBuild(_current, _remote(build: 100)), isFalse);
      expect(isNewerBuild(_current, _remote(build: 99)), isFalse);
    });

    test('同じコミットは新しくない', () {
      expect(isNewerBuild(_current, _remote(commit: 'aaaaaaa1111')), isFalse);
    });

    test('開発ビルドには通知しない', () {
      expect(isNewerBuild(const BuildInfo(), _remote()), isFalse);
    });

    test('デバッグビルドには通知しない', () {
      const debug = BuildInfo(
        channel: BuildChannel.debug,
        buildNumber: 100,
        commitSha: 'aaaaaaa1111',
        repository: _repo,
      );
      expect(isNewerBuild(debug, _remote()), isFalse);
    });
  });

  group('fetchLatestNightly', () {
    test('リリースの nightly の nightly.json を取る', () async {
      late Uri asked;
      final client = MockClient((req) async {
        asked = req.url;
        expect(req.headers['User-Agent'], 'Sardry-UpdateCheck');
        return _ok(_manifest());
      });
      final b = await fetchLatestNightly(client, _repo);
      expect(b?.version, '2026.12.13+120');
      expect(b?.buildNumber, 120);
      expect(
        asked.toString(),
        'https://github.com/shiroha-a/niboshi/releases/download/nightly/nightly.json',
      );
    });

    test('Nightly がまだ無ければ（404）null', () async {
      final client = MockClient((_) async => http.Response('Not Found', 404));
      expect(await fetchLatestNightly(client, _repo), isNull);
    });

    test('利用制限・エラー・壊れた内容は UpdateCheckException', () async {
      for (final res in [
        http.Response('', 403),
        http.Response('', 500),
        http.Response('not json', 200),
        http.Response('[]', 200),
        http.Response('{"build": "x"}', 200),
      ]) {
        final client = MockClient((_) async => res);
        await expectLater(
          fetchLatestNightly(client, _repo),
          throwsA(isA<UpdateCheckException>()),
        );
      }
    });
  });

  group('availableUpdateProvider', () {
    late int calls;
    late int status;
    late Map<String, Object?> manifest;

    ProviderContainer make({BuildInfo info = _current}) =>
        ProviderContainer.test(
          overrides: [
            buildInfoProvider.overrideWithValue(info),
            updateHttpClientProvider.overrideWithValue(
              MockClient((_) async {
                calls++;
                return status == 200
                    ? _ok(manifest)
                    : http.Response('', status);
              }),
            ),
          ],
        );

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      calls = 0;
      status = 200;
      manifest = _manifest();
    });

    test('新しいビルドがあれば通知し、閉じたら同じビルドでは通知しない', () async {
      final c = make();
      await c.read(updateSettingsProvider.future);
      await c.read(updateCheckProvider.notifier).check();
      expect(c.read(availableUpdateProvider)?.buildNumber, 120);

      await c.read(updateSettingsProvider.notifier).dismiss(120);
      expect(c.read(availableUpdateProvider), isNull);

      // もっと新しいビルドが出たらまた通知する。
      manifest = _manifest(build: 121, commit: 'ccccccc3333');
      await c.read(updateCheckProvider.notifier).check();
      expect(c.read(availableUpdateProvider)?.buildNumber, 121);

      // 閉じたことは保存されている。
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('update_settings.v1'),
        contains('"dismissedBuild":120'),
      );
    });

    test('最新なら通知しない', () async {
      manifest = _manifest(build: 100, commit: 'aaaaaaa1111');
      final c = make();
      await c.read(updateSettingsProvider.future);
      await c.read(updateCheckProvider.notifier).check();
      expect(c.read(updateCheckProvider).checkedAt, isNotNull);
      expect(c.read(availableUpdateProvider), isNull);
    });

    test('設定で切ったら通知しない', () async {
      final c = make();
      await c.read(updateSettingsProvider.future);
      await c.read(updateCheckProvider.notifier).check();
      await c
          .read(updateSettingsProvider.notifier)
          .change((s) => s.copyWith(enabled: false));
      expect(c.read(availableUpdateProvider), isNull);
    });

    test('開発ビルドは問い合わせない', () async {
      final c = make(info: const BuildInfo());
      await c.read(updateSettingsProvider.future);
      await c.read(updateCheckProvider.notifier).check();
      expect(calls, 0);
      expect(c.read(availableUpdateProvider), isNull);
    });

    test('デバッグビルドは問い合わせない', () async {
      const debug = BuildInfo(
        channel: BuildChannel.debug,
        buildNumber: 100,
        commitSha: 'aaaaaaa1111',
        repository: _repo,
      );
      final c = make(info: debug);
      await c.read(updateSettingsProvider.future);
      await c.read(updateCheckProvider.notifier).check();
      expect(calls, 0);
      expect(c.read(availableUpdateProvider), isNull);
    });

    test('失敗したら理由を残し、前に見つけたビルドは消さない', () async {
      final c = make();
      await c.read(updateSettingsProvider.future);
      await c.read(updateCheckProvider.notifier).check();
      status = 500;
      await c.read(updateCheckProvider.notifier).check();
      final s = c.read(updateCheckProvider);
      expect(
        s.error,
        const UpdateCheckFailure(
          UpdateCheckErrorCode.httpError,
          statusCode: 500,
        ),
      );
      expect(formatUpdateError(s.error!, l10n), contains('HTTP 500'));
      expect(s.checking, isFalse);
      expect(c.read(availableUpdateProvider)?.buildNumber, 120);

      // 次に成功したら理由は消える。
      status = 200;
      await c.read(updateCheckProvider.notifier).check();
      expect(c.read(updateCheckProvider).error, isNull);
    });

    test('Nightly が一時的に無くても（404）、前に見つけたビルドは消さない', () async {
      final c = make();
      await c.read(updateSettingsProvider.future);
      await c.read(updateCheckProvider.notifier).check();
      status = 404;
      await c.read(updateCheckProvider.notifier).check();
      expect(c.read(updateCheckProvider).error, isNull);
      expect(c.read(availableUpdateProvider)?.buildNumber, 120);
    });
  });
}
