// Releases の `nightly` に、いま動いているものより新しいビルドがあるかを確かめる。
//
// main に push されるたびに CI（.github/workflows/build-nightly.yaml の publish-nightly）が
// プレリリース `nightly` を差し替え、成果物と一緒に nightly.json を置く。
//
//   {"version": "2026.12.17+1234", "build": 1234, "commit": "<sha>", "title": "<コミットの 1 行目>", "created_at": "..."}
//
// nightly.json はリリースの添付ファイルとして取るので、GitHub API の利用制限は受けない。

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import 'build_info.dart';

/// Nightly のリリースのタグ。
const kNightlyTag = 'nightly';

/// Nightly の情報を書いた添付ファイル。
const kNightlyManifest = 'nightly.json';

/// Nightly のリリースのページ（ダウンロード先）。
Uri nightlyReleasePage(String repository) =>
    Uri.https('github.com', '/$repository/releases/tag/$kNightlyTag');

/// nightly.json の URL。
Uri nightlyManifestUrl(String repository) => Uri.https(
  'github.com',
  '/$repository/releases/download/$kNightlyTag/$kNightlyManifest',
);

/// Nightly のビルド 1 件。
@immutable
class RemoteBuild {
  const RemoteBuild({
    this.version,
    required this.buildNumber,
    required this.commitSha,
    required this.pageUrl,
    this.title,
    this.createdAt,
  });

  /// バージョン名（`YYYY.MM.DD+<コミット数>`）。古い nightly.json には無いことがある。
  final String? version;

  /// ビルド番号（main のコミット数）。
  final int buildNumber;
  final String commitSha;

  /// リリースのページ（成果物のダウンロード先）。
  final Uri pageUrl;

  /// コミットメッセージの 1 行目。
  final String? title;
  final DateTime? createdAt;

  String get shortSha =>
      commitSha.length < 7 ? commitSha : commitSha.substring(0, 7);

  /// nightly.json から作る。必要な値が欠けていれば null。
  static RemoteBuild? fromManifest(
    Map<String, Object?> json, {
    required String repository,
  }) {
    final version = json['version'];
    final number = json['build'];
    final sha = json['commit'];
    if (number is! int || sha is! String || sha.isEmpty) return null;
    final title = json['title'];
    final created = json['created_at'];
    return RemoteBuild(
      version: version is String && version.isNotEmpty ? version : null,
      buildNumber: number,
      commitSha: sha,
      pageUrl: nightlyReleasePage(repository),
      title: title is String && title.isNotEmpty
          ? title.split('\n').first
          : null,
      createdAt: created is String ? DateTime.tryParse(created) : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RemoteBuild &&
      other.version == version &&
      other.buildNumber == buildNumber &&
      other.commitSha == commitSha &&
      other.pageUrl == pageUrl;

  @override
  int get hashCode => Object.hash(version, buildNumber, commitSha, pageUrl);
}

/// [latest] が [current] より新しいビルドか。
///
/// Nightly ビルドだけが更新を確認する。ビルド番号は main のコミット数なので
/// 増えていく。同じコミットなら新しくない。
bool isNewerBuild(BuildInfo current, RemoteBuild latest) {
  if (!current.isCiBuild) return false;
  final number = current.buildNumber;
  if (number == null) return false;
  if (latest.buildNumber <= number) return false;
  return latest.commitSha != current.commitSha;
}

/// 確認に失敗した理由（UI 側で文言に変換する）。
enum UpdateCheckErrorCode {
  rateLimited,
  httpError,
  invalidManifest,
  connectionFailed,
}

/// 確認に失敗したときの情報（ロケール非依存で状態に保持する）。
@immutable
class UpdateCheckFailure {
  const UpdateCheckFailure(this.code, {this.statusCode});

  final UpdateCheckErrorCode code;
  final int? statusCode;

  @override
  bool operator ==(Object other) =>
      other is UpdateCheckFailure &&
      other.code == code &&
      other.statusCode == statusCode;

  @override
  int get hashCode => Object.hash(code, statusCode);

  @override
  String toString() => statusCode == null
      ? 'UpdateCheckFailure(${code.name})'
      : 'UpdateCheckFailure(${code.name}, HTTP $statusCode)';
}

/// 確かめられなかったとき。
class UpdateCheckException implements Exception {
  const UpdateCheckException(this.code, {this.statusCode});

  final UpdateCheckErrorCode code;
  final int? statusCode;

  UpdateCheckFailure toFailure() =>
      UpdateCheckFailure(code, statusCode: statusCode);

  @override
  String toString() => statusCode == null
      ? 'UpdateCheckException(${code.name})'
      : 'UpdateCheckException(${code.name}, HTTP $statusCode)';
}

/// Nightly の最新のビルドを取る。まだ Nightly が無ければ null。
Future<RemoteBuild?> fetchLatestNightly(
  http.Client client,
  String repository, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final res = await client
      .get(
        nightlyManifestUrl(repository),
        headers: const {
          'Accept': 'application/json, application/octet-stream',
          'User-Agent': 'Sardry-UpdateCheck',
        },
      )
      .timeout(timeout);
  // Nightly をまだ出していない（差し替えの途中も一瞬無くなる）。
  if (res.statusCode == 404) return null;
  if (res.statusCode == 403 || res.statusCode == 429) {
    throw const UpdateCheckException(UpdateCheckErrorCode.rateLimited);
  }
  if (res.statusCode != 200) {
    throw UpdateCheckException(
      UpdateCheckErrorCode.httpError,
      statusCode: res.statusCode,
    );
  }
  final Object? body;
  try {
    body = jsonDecode(utf8.decode(res.bodyBytes));
  } on FormatException {
    throw const UpdateCheckException(UpdateCheckErrorCode.invalidManifest);
  }
  if (body is! Map) {
    throw const UpdateCheckException(UpdateCheckErrorCode.invalidManifest);
  }
  final build = RemoteBuild.fromManifest(
    body.cast<String, Object?>(),
    repository: repository,
  );
  if (build == null) {
    throw const UpdateCheckException(UpdateCheckErrorCode.invalidManifest);
  }
  return build;
}
