# F-Droid リポジトリの設定

このドキュメントは、Sardry Nightly の APK を自前の F-Droid リポジトリとして GitHub Pages に公開するための初回セットアップ手順をまとめたものです。リポジトリの署名鍵は GitHub Actions の Repository secrets に保管し、リポジトリにはコミットしません。

## 概要

`main` への push で Nightly のビルドと GitHub Releases の `nightly` 公開が成功したあと、`build-nightly.yaml` の `publish-fdroid` ジョブが自動で F-Droid リポジトリを更新します。`publish-fdroid` は `publish-nightly` が実際に `nightly` を公開した場合（`publish == true`）だけ実行されます。

- 公開先（GitHub Pages のプロジェクトサイト）: <https://sardry-dev.github.io/sardry/>
- リポジトリの `repo_url`: `https://sardry-dev.github.io/sardry/repo`
- F-Droid で配布する APK: `arm64-v8a` のみ
- それ以外の ABI（`x86_64`）の APK は従来どおり GitHub Releases の `nightly` に置かれます

`fdroidserver` は `repo_url` が `/repo` で終わることを要求するため、生成された `repo/` ディレクトリは Pages サイトの `/sardry/repo/` 以下にデプロイされます。

`publish-fdroid` ジョブは `build-android` がアップロードした artifact `sardry-nightly-android` から arm64-v8a の APK だけを取り出し、`fdroidserver` の `fdroid update` で署名済みのインデックスを生成して GitHub Pages にデプロイします。Releases の APK をダウンロードし直すことはありません。

Pages にデプロイする直前に `origin` の `nightly` タグを取得し、そのタグがビルドしたコミット（`$GITHUB_SHA`）より新しい子孫コミットを指している場合は、古いビルドで Pages を上書きしないようデプロイをスキップします。

このリポジトリは Sardry の開発元が GitHub Pages 上で運用する**自前の F-Droid リポジトリ**であり、公式の f-droid.org には登録されません。利用者は F-Droid アプリにリポジトリ URL を追加してインストールします。

## 署名用キーストアを一度だけ作成する

手元のマシンで `keytool`（JDK に同梱）を使い、PKCS12 形式のキーストアを作ります。キーストアはリポジトリの外（例: `$HOME/keys/`）に置いてください。

```sh
mkdir -p "$HOME/keys"
keytool -genkeypair -v \
  -keystore "$HOME/keys/fdroid.p12" \
  -storetype PKCS12 \
  -alias sardry-fdroid \
  -keyalg RSA \
  -keysize 4096 \
  -validity 10000 \
  -dname "CN=Sardry F-Droid, OU=fdroid, O=sardry-dev"
```

- `-alias sardry-fdroid` がそのまま `FDROID_KEY_ALIAS` になります。既存の鍵を使い続ける場合は、そのエイリアスを指定してください。
- `-validity 10000` は約 27 年です。配布を続ける期間より長く取ってください。
- PKCS12 ではキーストアのパスワードと鍵のパスワードが同じになります。`keytool` が聞いてくるパスワードは両方に使われます。
- `-dname` は `CN=Sardry F-Droid, OU=fdroid, O=sardry-dev` を指定します。`config.yml` の `keydname` と揃えてください。

### キーストアとパスワードをバックアップする

キーストアとパスワードを安全な場所にバックアップしてください。**この鍵を失うと、以後は別の鍵でインデックスに署名することになります。** F-Droid クライアントはリポジトリの署名が変わった更新を受け入れないため、利用者はリポジトリを一度削除して追加し直す必要があります。パスワードも同時に保管し、鍵とパスワードは別々の場所に置くのが望ましいです。

## base64 にエンコードする

CI に渡すため、キーストアを 1 行の base64 文字列にします。

Linux:

```sh
base64 -w0 "$HOME/keys/fdroid.p12" > "$HOME/keys/fdroid.p12.b64"
```

macOS:

```sh
base64 -i "$HOME/keys/fdroid.p12" | tr -d '\n' > "$HOME/keys/fdroid.p12.b64"
```

出力をそのまま `FDROID_KEYSTORE_BASE64` に登録します。`-w0` か `tr -d '\n'` で 1 行にしておくのが安全です。CI 側でも空白・CR・改行を除去してから復号します。登録後は `.b64` ファイルを削除してください。

## Secrets を登録する

ワークフローを実行するリポジトリの **Settings > Secrets and variables > Actions** で、次の Repository secrets を登録します。

| Secret 名 | 必須 | 内容 |
| --- | --- | --- |
| `FDROID_KEYSTORE_BASE64` | 必須 | 上の手順で作った base64 文字列 |
| `FDROID_KEYSTORE_PASSWORD` | 必須 | キーストアのパスワード |
| `FDROID_KEY_ALIAS` | 必須 | 鍵のエイリアス（例: `sardry-fdroid`） |
| `FDROID_KEY_PASSWORD` | 必須 | 鍵のパスワード（PKCS12 ではストアと同じ） |

補足:

- これらは F-Droid リポジトリのインデックス署名用の Secrets で、APK 本体の署名に使う `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`、`ANDROID_CERT_SHA256`（[Android リリース署名の設定](android-release-signing.md)）とは**別物**です。APK の署名鍵と F-Droid リポジトリの署名鍵は用途が異なるため、同じ鍵を使い回さず、それぞれ用意してください。
- 4 つの `FDROID_*` Secrets のどれかが未設定だと、`publish-fdroid` ジョブはエラーで失敗します。
- `FDROID_KEYSTORE_BASE64` を誤って別の鍵に差し替えると、利用者の F-Droid クライアントで更新できなくなります。登録前にバックアップと照合してください。

## GitHub Pages を一度だけ設定する

リポジトリの **Settings > Pages > Build and deployment > Source** で **GitHub Actions** を選択します。`publish-fdroid` ジョブは `actions/upload-pages-artifact` と `actions/deploy-pages` で生成した `repo/` を Pages の `/sardry/repo/` 以下に公開するため、ブランチからのデプロイ（Deploy from a branch）は使いません。

初回のデプロイ時に `github-pages` 環境が作られます。リポジトリの保護ルールで Environment の承認を要求している場合は、`github-pages` 環境の設定も確認してください。

## F-Droid アプリから追加する

F-Droid アプリの **設定 > リポジトリ > リポジトリを追加**（英語 UI では Settings > Repositories > Add Repository）で、次の URL を入力します。

```text
https://sardry-dev.github.io/sardry/repo
```

追加後に更新インデックスを取得すると、`Sardry Nightly`（アプリ ID `com.tomadoi.app.sardry.nightly`）が表示されます。この URL は `config.yml` の `repo_url` と同じです。

## 運用上の注意

- GitHub Pages には、公開サイトのサイズ 1 GB 以下、月間帯域 100 GB 程度といったソフトリミットがあります（正確な条件は GitHub のドキュメントを確認してください）。ナイトリービルドの arm64-v8a APK は毎回 1 つだけ公開され、古い APK は残りませんが、ビルドごとに Pages のデプロイとダウンロードが発生します。超過が見込まれる場合は公開方法を見直してください。
- `publish-fdroid` は `publish-nightly` が `nightly` を公開した場合だけ実行されます。さらに Pages デプロイ直前に `origin` の `nightly` タグを取得し、タグが `$GITHUB_SHA` より新しい子孫コミットを指している場合は、古いビルドで Pages を上書きしないようにデプロイをスキップします。
- GitHub Pages のデプロイは `concurrency.group: pages`（`cancel-in-progress: false`）で直列化しています。ただし、これだけで「後から始まった古いビルドが新しいビルドを上書きしない」ことまでは保証しないため、上記のタグの鮮度チェックで最新の `nightly` より古いビルドのデプロイを防いでいます。
- このリポジトリは自前運用のため、公式の f-droid.org のような審査や一覧掲載はありません。APK のビルド元は GitHub 上の Sardry リポジトリで、Nightly の APK は Android リリース鍵で署名されています。
- 配布対象は arm64-v8a のみです。x86_64（エミュレーターなど）向けの APK は GitHub Releases の `nightly` から入手してください。
