# AGENT.md — 開発ルール

このリポジトリで作業するエージェント（人間を含む）向けの運用ルール。

## 基本

- 設計の原本は `docs/design/implementation_plan.md`、UI デザイン案は `docs/design/implementation_plan.svg`。
- **コミットメッセージは日本語**で書く。1 行目は要約（50 文字程度）、空行のあとに必要なら詳細を書く。
- **コミットする前に必ず `dart format` を実行する**。追跡対象の Dart ファイル全体を整形し（`git ls-files -z -- '*.dart' | xargs -0 -r dart format`）、整形差分も同じコミットに含める。FVM 環境では `dart` を `fvm dart` に読み替える。
- フェーズ（P0〜P6）の区切りごとにコミットする。
- push はリモートが指定された場合だけ行う。

## ビルド環境

- Flutter: `.fvmrc` で固定したバージョン（3.50.3）を使う。FVM があれば `fvm install`（SDK は FVM のキャッシュに入り、`.fvm/flutter_sdk` はそこへの symlink）、なければ `~/sdk/flutter` に同じバージョンを置く
- Rust: rustup（`flutter_vodozemac` のビルドに必要）
- Android SDK: `~/sdk/android`

```bash
# FVM を使わない環境（~/sdk/flutter）では先に PATH を通す
export PATH="$HOME/sdk/flutter/bin:$HOME/.cargo/bin:$PATH"
flutter analyze
flutter test -j "$(nproc)"
xvfb-run -a flutter test integration_test -d linux
flutter build linux --release
```

FVM を使う環境では、先に `fvm install` を実行し、`flutter` を `fvm flutter`（または `.fvm/flutter_sdk/bin/flutter`）に読み替える。

Linux のビルドが CMake のキャッシュ（`Permission denied: /usr/local/...` など）で失敗したら、`build/linux` を消してからビルドし直す。

## コードの配置

| ディレクトリ | 内容 |
|---|---|
| `lib/app/` | テーマ、ルーティング、レスポンシブシェル |
| `lib/core/` | `Client` の生成、保存領域、ログ |
| `lib/features/auth/` | ログイン（OAuth 2.0 / SSO / パスワード） |
| `lib/features/e2ee/` | クロス署名、リカバリーキー、デバイス検証 |
| `lib/features/spaces/` | スペース → カテゴリ → ルームへの変換 |
| `lib/features/shell/` | スペースレール、ルームサイドバー、メンバー一覧、通話ステータス |
| `lib/features/chat/` | タイムライン、コンポーザ、リアクション、スレッド |
| `lib/features/voice/rtc/` | MatrixRTC（Element Call 互換）の自前実装。Flutter に依存しない純粋な Dart にする |
| `lib/features/voice/` | 通話の制御、音声設定、VAD、PTT、通話画面 |
| `lib/platform/` | トレイ、通知、Android のフォアグラウンドサービス、ウィンドウ状態 |

## 実装上の約束

- 状態管理は Riverpod 3（`Notifier` / `Provider` / `StreamProvider`）。legacy の `StateProvider` は使わない。
- UI 文言・識別子・ファイル名・ドキュメントでは Matrix 標準の用語（**スペース** / **ルーム**）を使い、Discord 由来の「サーバー」「チャンネル」は使わない（Matrix の「ホームサーバー」を除く）。
- Material は Flutter 3.50 から `package:material_ui/material_ui.dart` を import する。
- 色・角丸・余白は `lib/app/theme.dart` の `MvColors` / `MvRadius` を使い、ハードコードしない。
- MatrixRTC 層は matrix SDK の VoIP モジュール（`com.famedly.call.member`）を**使わない**。
  Element Call と互換のある `org.matrix.msc3401.call.member` を使う。
- テストしやすいように、ロジック（ツリー変換、メッセージのグループ化、VAD、メンバーシップ解析）は純粋関数またはクラスに切り出す。
- スマートフォン（Android / iOS）以外では `connectivity_plus` の OS 実装（Linux の NetworkManager など）を使わない。デスクトップでは Wi-Fi / モバイルの区別が不要なため、`lib/platform/desktop_connectivity.dart` の固定実装（常に `other` を返し、変更ストリームは空）へ差し替える。

## クラス・ファイルの肥大化防止（God class 防止）

- 1 ファイル内の各クラスは単一責務に保つ（複数の小さなモデル・状態型を 1 ファイルに置くこと自体は禁止しない）。
- 目安として 1 ファイル 500 行、1 クラス 400 行を超えたら責務が複数ないか確認し、切り出せるロジック・Widget・状態を別ファイル / 別クラスへ分割する。新設する手書きの Dart ファイルは原則 500 行以内、やむを得ない場合も 1,000 行を超えないようにする（`test/` の分割基準は後述の「テストの書き方・運用ルール」に従う）。既存の巨大ファイルは触るついでに分割する。`*.freezed.dart` と `lib/l10n/generated/` の Dart ファイルは行数制限の対象外（ただしコミット対象で、format / analyze の対象からは外さない）。
- UI: 新規・分割時は、複数の private Widget を 1 ファイルに詰め込まない。まとまった Widget は別ファイルに出し、外部参照が必要なら public クラスにする。既存の import パスを維持したい場合は barrel（`export`）を使ってよい。
- コントローラ / サービス: 状態・ライフサイクル・設定・参加者管理など責務が増えたら、既存の `VoiceCameraController` 等のように小さな協調クラスへコールバック注入で委譲する。既存の `VoiceController` は段階的な分割の途中であり、新規の責務は協調クラスへ委譲してこれ以上肥大化させない。
- 複雑なパース・変換・選択処理はモデルと分け、テストしやすい単位で切り出す（単純な `toJson` / `fromJson` はモデル内にあってよい）。`lib/features/voice/rtc/` は Widgets / Material に依存しない純 Dart を基本とする（例外: `matrix_key_provider.dart` はメディア E2EE の都合で `livekit_client` / `flutter_webrtc` に依存する）。

## freezed / コード生成

- 新規・移行する不変データモデルや状態スナップショットは freezed を使い、`copyWith` / `==` / `hashCode` / `toString` を手書きしない（例外: クランプ・正規化・独自等価性・デバッグ用の短い `toString` など特殊な意味論がある場合は `@Freezed(copyWith: false)` や独自メソッド・`==` を残す）。
- freezed の生成 `copyWith` を使う nullable フィールドのクリアは `clearXxx` フラグを追加せず、`copyWith(field: null)` で明示する。クランプ等で独自 `copyWith` を維持するクラスは例外。
- 画面ローカルの排他的 UI 状態（`AsyncValue` で表さない loading / ready / failed など）は freezed の `sealed` union で表現し、`Notifier` + `NotifierProvider`（必要に応じて `.autoDispose` / `.family`）で管理する。非同期状態は `AsyncNotifier` / `AsyncValue` を使ってよい。
- freezed の値等価で従来の通知挙動（常に再構築していた `setState` 等）が変わる場合は、`updateShouldNotify` をオーバーライドする（例: `!identical(previous, next)`）。
- freezed クラスは `part '<file>.freezed.dart';` を追加し、変更時は `dart run build_runner build --delete-conflicting-outputs` を実行する。生成された `*.freezed.dart` はコミットし、手編集しない（`lib/l10n/generated/` と同じ扱い）。生成後は `dart format` → `flutter analyze` → `flutter test` を通す（FVM では `fvm dart` / `fvm flutter`）。
- `autoDispose` でない、または `keepAlive` するなどログアウト後も状態が残り得るセッション依存 Provider を追加した場合は、`lib/app/session_reset.dart` の `resetSessionProviders` にも追加し、`test/app/session_reset_test.dart` を更新する（`navProvider` は `resetForLogout`、`navLocationStore` は `clear` を使う）。
- 既存の `voice_models.dart` / `navigation.dart` / `audio_settings.dart` は参考例（独自 `toString` や `@Freezed(copyWith: false)` の例外を含む）。

## 多言語化（l10n）

UI に表示する文言はハードコードせず、`flutter_localizations` + `gen-l10n`（ARB）で管理する。

- テンプレートは `lib/l10n/app_ja.arb`。生成コードは `lib/l10n/generated/` に出力し、**コミットする**。生成物は手編集しない。
  - 設定は `l10n.yaml`（`output-dir: lib/l10n/generated`、non-synthetic）。Flutter 3.50 では `synthetic-package` は使わない。
- Widget では `context.l10n.<key>`（`lib/app/l10n.dart` の拡張）を使う。
- 純粋関数・モデルは `AppLocalizations` を引数に取る。状態ホルダや OS 連携層（トレイ・通知・Android FGS）は `AppLocalizations Function()` を受け取り、MaterialApp の外からは `appLocalizationsProvider` を使う。
- キーは lowerCamelCase の `<domain><Component><Role>`（例: `commonCancel`, `settingsLanguageTitle`, `voiceStatusConnected`）。プレースホルダを持つキーには `@key` の `description` と `placeholders`（`type`）を必ず書く。
- 文言を追加・変更したら `flutter gen-l10n` を実行し、`lib/l10n/generated/` と `lib/l10n/untranslated.json` の差分もコミットする。
- デバッグログ（`log(...).info/warning/fine`）、コメント、開発者向けの診断用 `StateError` は翻訳しない。
- Matrix SDK のシステムイベント文言（`MatrixDefaultLocalizations`）は置き換えない。
- `lib/features/voice/rtc/` は Widgets / Material に依存しない純 Dart を基本とするため、ユーザー向け文言を直接持たせない（例外: `matrix_key_provider.dart`）。例外にエラーコードを持たせ、`formatVoiceError` など UI 側で `AppLocalizations` に変換する。
- 言語を追加するときは `lib/l10n/app_xx.arb` を追加して `flutter gen-l10n` する。設定画面の言語一覧は `AppLocalizations.supportedLocales` から自動で増える。
- Widget テストで l10n が必要な場合は、`MaterialApp` に `localizationsDelegates` / `supportedLocales` / `locale` を渡し、文言は `lookupAppLocalizations(const Locale('ja'))` で取得する。

```bash
flutter gen-l10n
flutter analyze
flutter test -j "$(nproc)"
```

## テストの書き方・運用ルール

Flutter のテストは `*_test.dart` ごとにプロセス起動・ロードと初回 `testWidgets` のウォームアップ（計 3〜4 秒/ファイル）が発生するため、ファイル細分化・重いセットアップの重複・過剰なテストを避けつつ、重要領域は手厚く守る。

### ファイル構成（細切れ防止）
- 新機能・バグ修正のたびに数件だけの `*_test.dart` を新設しない。まず同一ドメインの既存 `*_test.dart` に `group(...)` として追記する。
- テストファイルの行数目安は `lib/` より緩く **1,000 行程度まで** 許容する。肥大化してきた場合はテストを細かく分割する前に、共通の Fake / Mock / `pump*` ヘルパーを `*_test_support.dart` / `*_test_helpers.dart` へ切り出す（ヘルパーは `*_test.dart` にしない）。
- 削除・移動済み UI の非存在確認（`findsNothing`）のためだけに独立したテストファイルを作らない。回帰ガードが必要な場合は、対象画面を既に描画している既存テストへ数行追記する。

### レイヤ分離と重複回避
- 純粋関数・パース・クランプ・設定モデル・Notifier の分岐網羅は高速な単体テスト（`test()`）で行い、Widget / 統合テスト（`testWidgets()`）は UI 操作・配線・状態反映・代表エラー導線に絞る。
- 同一ウィジェットを描画するだけの画面（例: `SettingsPage` の広幅・狭幅）で全項目ごとにレイアウト別の重複テストを書かない。レイアウト切替・遷移導線自体は代表テストで担保する。
- Widget テストでは、アプリ全体の配線検証が必要な場合を除き `SardryApp` や `SettingsPage` 全体を起動せず対象セクション / Widget を直接マウントする。

### 重点保護領域（手厚く維持する例外）
- **プライバシー・セキュリティに直結する処理**（画像添付時の EXIF/GPS 除去、HEIC 変換・確認ダイアログ、メタデータ除去失敗時の確認・除外、画像リサイズ・WebP 変換、ログアウト時のセッション・キャッシュ消去、E2EE 鍵管理・検証）は、下流パッケージ（`sardry_image_tools` 等）で単体テスト済みであっても、**アプリ側の各入力経路（選択・貼り付け・ドロップ・送信）からダイアログ・フォールバックまで結合 / Widget テストで手厚く維持する**。
- 重点保護領域のテストを高速化する場合は、テストケースを削減せず、フィクスチャ読み込みや画像生成のメモリキャッシュ（呼び出しごとに `Uint8List.fromList` でコピー返却）など **検証内容を落とさない最適化のみ** を行う。

### 実行コスト・フレーキー・偽陽性の防止
- DB や `handleSync` を実際に検証しないテストに `sqflite_common_ffi` / `MatrixSdkDatabase.init` を持ち込まない。軽量な `_FakeDb` + テスト用 `Client` またはモックを使う。
- 実時間の `Future.delayed` スリープやポーリングを避け、`fakeAsync`、`Completer` ベースの完了待機、テスト用の短いデバウンス時間注入を使う。強制フラッシュ用テストメソッドで本番のタイマー発火・再スケジュール経路をバイパスして検証を空洞化させない。
- `verify(...)` で操作後の呼び出しを検証する際は、初期 `build()` 等の既存呼び出しで偽陽性にならないよう操作直前に `clearInteractions(...)` を使う。また、画面内に常時存在するラベル（例: スライダー目盛りの `0%` / `100%`）と重なる検証では `findsWidgets` ではなく件数指定（`findsNWidgets(...)`）や旧表示の `findsNothing` を併用する。
- テスト実行は既定並列度（コア数半分）ではなく `flutter test -j "$(nproc)"` を使う。CI ワークフローで Native Assets（`.dart_tool/hooks_runner`）をキャッシュする場合は、PR 用（`build-pr.yaml`）と `main` 用（`build-nightly.yaml`）で同じ完全一致キーを揃え、新規 PR 初回でもキャッシュヒットするようにする。

### 書かない・脆くしないテスト
- 定数値・カラーコードの固定値写経、ARB の日本語文言リテラルの直接比較、Freezed 自動生成の `==` / `hashCode` / `copyWith` のみのテストは書かない（例外: テーマ編集の警告判定に直結する `contrastRequirement` や、WCAG コントラスト比のような品質不変条件の検証は維持する）。
- 過度なサブピクセル座標固定（`closeTo(..., 0.1)` 等）、デバッグログ文字列の完全一致、外部パッケージ内部の `Key` への依存を避け、振る舞い・状態・意味的な配置で検証する。
