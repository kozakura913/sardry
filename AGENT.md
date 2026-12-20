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
flutter test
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
| `lib/features/spaces/` | スペース → カテゴリ → チャンネルへの変換 |
| `lib/features/shell/` | サーバーレール、チャンネルサイドバー、メンバー一覧、通話ステータス |
| `lib/features/chat/` | タイムライン、コンポーザ、リアクション、スレッド |
| `lib/features/voice/rtc/` | MatrixRTC（Element Call 互換）の自前実装。Flutter に依存しない純粋な Dart にする |
| `lib/features/voice/` | 通話の制御、音声設定、VAD、PTT、通話画面 |
| `lib/platform/` | トレイ、通知、Android のフォアグラウンドサービス、ウィンドウ状態 |

## 実装上の約束

- 状態管理は Riverpod 3（`Notifier` / `Provider` / `StreamProvider`）。legacy の `StateProvider` は使わない。
- Material は Flutter 3.50 から `package:material_ui/material_ui.dart` を import する。
- 色・角丸・余白は `lib/app/theme.dart` の `MvColors` / `MvRadius` を使い、ハードコードしない。
- MatrixRTC 層は matrix SDK の VoIP モジュール（`com.famedly.call.member`）を**使わない**。
  Element Call と互換のある `org.matrix.msc3401.call.member` を使う。
- テストしやすいように、ロジック（ツリー変換、メッセージのグループ化、VAD、メンバーシップ解析）は純粋関数またはクラスに切り出す。
- スマートフォン（Android / iOS）以外では `connectivity_plus` の OS 実装（Linux の NetworkManager など）を使わない。デスクトップでは Wi-Fi / モバイルの区別が不要なため、`lib/platform/desktop_connectivity.dart` の固定実装（常に `other` を返し、変更ストリームは空）へ差し替える。

## クラス・ファイルの肥大化防止（God class 防止）

- 1 ファイル内の各クラスは単一責務に保つ（複数の小さなモデル・状態型を 1 ファイルに置くこと自体は禁止しない）。
- 目安として 1 ファイル 500 行、1 クラス 400 行を超えたら責務が複数ないか確認し、切り出せるロジック・Widget・状態を別ファイル / 別クラスへ分割する。新設する手書きの Dart ファイルは原則 500 行以内、やむを得ない場合も 1,000 行を超えないようにする。既存の巨大ファイルは触るついでに分割する。`*.freezed.dart` と `lib/l10n/generated/` の Dart ファイルは行数制限の対象外（ただしコミット対象で、format / analyze の対象からは外さない）。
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
flutter test
```
