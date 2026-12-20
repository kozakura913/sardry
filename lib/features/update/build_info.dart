// このアプリがどのビルドか（CI が --dart-define で埋め込む）。
//
// GitHub Actions のビルドでは .github/workflows/build-pr.yaml / build-nightly.yaml が次を渡す。
// - MV_BUILD_CHANNEL: ビルドチャンネル（nightly / debug / release。未指定は開発ビルド）
// - MV_APP_NAME: チャンネルごとの表示名（Sardry / Sardry Nightly / Sardry Debug）
// - MV_BUILD_VERSION_NAME: バージョン名（Nightly は YYYY.MM.DD+<コミット数>）
// - MV_BUILD_NUMBER: ビルド番号（Nightly のみ。main のコミット数）
// - MV_BUILD_SHA: ビルドしたコミット（github.sha）
// - MV_BUILD_REPO: リポジトリ（github.repository。フォークは自分のリポジトリを見る）
//
// 手元の `flutter build` / `flutter run` では何も渡らないので、開発ビルドとして扱う。
// 更新の確認は Nightly ビルドだけで行う（デバッグビルドは確認も通知もしない）。

import 'package:meta/meta.dart';

import '../../core/build_channel.dart';
import '../../l10n/generated/app_localizations.dart';

export '../../core/build_channel.dart';

@immutable
class BuildInfo {
  const BuildInfo({
    this.channel = BuildChannel.dev,
    this.versionName,
    this.buildNumber,
    this.commitSha,
    this.repository,
  });

  /// --dart-define で埋め込まれた値。
  factory BuildInfo.fromEnvironment() {
    const channel = String.fromEnvironment('MV_BUILD_CHANNEL');
    const version = String.fromEnvironment('MV_BUILD_VERSION_NAME');
    const number = String.fromEnvironment('MV_BUILD_NUMBER');
    const sha = String.fromEnvironment('MV_BUILD_SHA');
    const repo = String.fromEnvironment('MV_BUILD_REPO');
    return BuildInfo(
      channel: BuildChannel.parse(channel),
      versionName: version.isEmpty ? null : version,
      buildNumber: int.tryParse(number),
      commitSha: sha.isEmpty ? null : sha,
      repository: _validRepo(repo),
    );
  }

  final BuildChannel channel;

  /// バージョン名（`YYYY.MM.DD+<コミット数>` や pubspec のバージョン）。無ければ null。
  final String? versionName;

  /// ビルド番号（main のコミット数）。Nightly 以外では null。
  final int? buildNumber;
  final String? commitSha;

  /// `owner/name`。
  final String? repository;

  bool get isNightly => channel == BuildChannel.nightly;

  /// Nightly として CI でビルドされ、新しいビルドを確かめられるか。
  ///
  /// デバッグビルドやリリースビルド、手元のビルドは更新の確認をしない。
  bool get isCiBuild => isNightly && buildNumber != null && repository != null;

  String? get shortSha => commitSha == null || commitSha!.length < 7
      ? commitSha
      : commitSha!.substring(0, 7);

  /// 「ビルド 123（abc1234）」「開発ビルド」。
  String label(AppLocalizations l10n) {
    if (isNightly) {
      final number = buildNumber;
      if (number == null) return versionName ?? l10n.updateBuildDev;
      final sha = shortSha;
      return sha == null
          ? l10n.updateBuildNumber(number)
          : l10n.updateBuildNumberWithSha(number, sha);
    }
    final version = versionName;
    if (version != null) return version;
    return l10n.updateBuildDev;
  }

  static final _repoPattern = RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$');

  static String? _validRepo(String s) => _repoPattern.hasMatch(s) ? s : null;
}

/// 実行中のアプリのビルド情報。
final currentBuild = BuildInfo.fromEnvironment();
