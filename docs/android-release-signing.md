# Android リリース署名の設定

このドキュメントは、配布用 APK をリリース鍵で署名するための初回セットアップ手順をまとめたものです。鍵は GitHub Actions の Repository secrets に保管し、リポジトリにはコミットしません。

## なぜリリース署名が必要か

GitHub がホストするランナーは毎回まっさらな環境で、デバッグ鍵（`~/.android/debug.keystore`）もその場で生成されます。そのため、デバッグ鍵で署名した APK はビルドごとに証明書が変わり、端末側では「署名が違うアプリ」とみなされます。結果として、更新のたびに一度アンインストールしないとインストールできません。

リリース鍵を固定して CI で使い回すと、どのビルドも同じ証明書になり、上書き更新できます。

## キーストアを一度だけ作成する

手元のマシンで `keytool`（JDK に同梱）を使い、PKCS12 形式のキーストアを作ります。キーストアはリポジトリの外（例: `$HOME/keys/`）に置いてください。

```sh
mkdir -p "$HOME/keys"
keytool -genkeypair -v \
  -keystore "$HOME/keys/release.keystore" \
  -storetype PKCS12 \
  -alias sardry \
  -keyalg RSA \
  -keysize 4096 \
  -validity 10000 \
  -dname "CN=Sardry, OU=Mobile, O=Sardry, L=Tokyo, ST=Tokyo, C=JP"
```

- `-alias sardry` がそのまま `ANDROID_KEY_ALIAS` になります。既存の鍵を使い続ける場合は、そのエイリアスを指定してください。
- `-validity 10000` は約 27 年です。配布を続ける期間より長く取ってください。
- PKCS12 ではキーストアのパスワードと鍵のパスワードが同じになります。`keytool` が聞いてくるパスワードは両方に使われます。
- `-dname` は例です。組織名などは自分の環境に合わせて構いません。証明書の識別には主にフィンガープリントを使うため、配布後に変更しなければ問題ありません。

## キーストアとパスワードをバックアップする

キーストアとパスワードを安全な場所にバックアップしてください。**鍵を失うと、以後のビルドは別アプリ扱いになります。** 既存ユーザーはアンインストールが必要になり、ストアに公開している場合は新しいアプリとして扱われます。パスワードも同時に保管し、鍵とパスワードは別々の場所に置くのが望ましいです。

## base64 にエンコードする

CI に渡すため、キーストアを 1 行の base64 文字列にします。

Linux:

```sh
base64 -w0 "$HOME/keys/release.keystore" > "$HOME/keys/release.keystore.b64"
```

macOS:

```sh
base64 -i "$HOME/keys/release.keystore" | tr -d '\n' > "$HOME/keys/release.keystore.b64"
```

出力をそのまま `ANDROID_KEYSTORE_BASE64` に登録します。`-w0` か `tr -d '\n'` で 1 行にしておくのが安全です。CI 側でも空白・CR・改行を除去してから復号します。登録後は `.b64` ファイルを削除してください。

## Secrets を登録する

ワークフローを実行するリポジトリの **Settings > Secrets and variables > Actions** で、次の Repository secrets を登録します。

| Secret 名 | 必須 | 内容 |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64` | 必須 | 上の手順で作った base64 文字列 |
| `ANDROID_KEYSTORE_PASSWORD` | 必須 | キーストアのパスワード |
| `ANDROID_KEY_ALIAS` | 必須 | 鍵のエイリアス（例: `sardry`） |
| `ANDROID_KEY_PASSWORD` | 必須 | 鍵のパスワード（PKCS12 ではストアと同じ） |
| `ANDROID_CERT_SHA256` | 任意（強く推奨） | 証明書の SHA-256 フィンガープリント。設定すると CI がビルド後に照合します |

補足:

- アプリ ID はチャンネルごとに分かれています。リリースは `com.tomadoi.app.sardry`、Nightly は `com.tomadoi.app.sardry.nightly`、デバッグは `com.tomadoi.app.sardry.debug` です。Nightly のリリースビルドも同じリリース鍵で署名します。
- PR ビルド（`build-pr.yaml`）は `pr` フレーバーのリリースビルドをデバッグ鍵で署名します。リリース鍵は使いません。
- `build-nightly.yaml` の `main` への push と手動実行（`workflow_dispatch`）ではリリース鍵が必須です。`ANDROID_KEYSTORE_BASE64` が無いとワークフローは失敗します。`build-nightly.yaml` にはデバッグ鍵へのフォールバックはありません。
- Repository secrets は `build-nightly.yaml` でのみ使います。`build-pr.yaml` は `SARDRY_CHANNEL=debug` で常にデバッグ鍵を使い、Secrets を参照しません。鍵を承認制にしたい場合は、Repository secrets ではなく保護ルール付きの Environment secrets に移してください。
- `ANDROID_CERT_SHA256` は、別のキーストアを登録してしまった場合や、鍵をローテーションした場合の取り違えを検出できます。Nightly やリリースビルドを出す前に設定しておくことを強く推奨します。

## SHA-256 フィンガープリントを取得する

`ANDROID_CERT_SHA256` を設定する場合、次のどちらかで取得できます。

キーストアから:

```sh
keytool -list -v -keystore "$HOME/keys/release.keystore" -alias sardry
```

出力の `SHA256:` の行をコピーします。

署名済み APK から:

```sh
# ANDROID_HOME が未設定なら、flutter doctor -v に表示される Android SDK のパスを指定する
APKSIGNER="$(find "${ANDROID_HOME:-$HOME/Android/Sdk}/build-tools" \
  -type f -name apksigner | grep -v -- '-rc' | sort -V | tail -n1)"
for apk in build/app/outputs/flutter-apk/*.apk; do
  "$APKSIGNER" verify --print-certs "$apk"
done
```

出力の `Signer #1 certificate SHA-256 digest:` の値をコピーします。

どちらの形式でも大文字・小文字、`:`、空白、`SHA256:` の接頭辞の有無は問いません。CI 側でこれらを正規化してから比較します。

## ローカル開発で使う

CI を使わずローカルでリリースビルドする場合は、`android/key.properties` を作ります。このファイルは `.gitignore` で除外されており、コミットされません。キーストア自体はリポジトリの外に置いてください。

```properties
storeFile=/absolute/path/to/release.keystore
storePassword=********
keyAlias=sardry
keyPassword=********
```

`storeFile` は絶対パスで指定してください。Windows では `C:/keys/release.keystore` のように `/` を使ってください。`java.util.Properties` は `\` をエスケープとして扱うため、`C:\keys\...` は正しく解釈されません。

`key.properties` が無い場合はデバッグ鍵で署名し、Gradle が警告を出します。4 項目のうち 1 つでも設定されている場合は、残りの不足項目をエラーにしてビルドを失敗させます（`storeFile` だけ、パスワードだけ、といった半端な設定を防ぐため）。

環境変数（`ANDROID_KEYSTORE_PATH`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`）が設定されている場合は、`key.properties` より優先されます。

## 初回切り替え時のアンインストール

デバッグ鍵で署名したビルドが入っている端末では、リリース鍵のビルドに切り替える際に一度だけアンインストールが必要です。署名が変わると上書きできないためです。切り替え後のビルドは、同じリリース鍵で署名されていれば上書きで更新できます。

以前の `dev.ast.matrixvoice` とはアプリ ID が異なるため、Sardry は別アプリとしてインストールされます。旧アプリのデータは引き継がれません。

## ビルドした APK を検証する

手元で署名を確認するには、`apksigner` を使います。`--split-per-abi` では APK が ABI ごとに分かれるため、生成された APK をすべて確認します。

```sh
# ANDROID_HOME が未設定なら、flutter doctor -v に表示される Android SDK のパスを指定する
APKSIGNER="$(find "${ANDROID_HOME:-$HOME/Android/Sdk}/build-tools" \
  -type f -name apksigner | grep -v -- '-rc' | sort -V | tail -n1)"
for apk in build/app/outputs/flutter-apk/*.apk; do
  "$APKSIGNER" verify --print-certs "$apk"
done
```

`Signer #1 certificate SHA-256 digest:` が、キーストアから取得した値や `ANDROID_CERT_SHA256` と一致していれば正しく署名されています。