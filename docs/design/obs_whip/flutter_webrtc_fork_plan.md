# OBS WHIP 入力: flutter_webrtc フォークの作業計画

関連ドキュメント: `libwebrtc_patch_plan.md` (パッチで運用する libwebrtc), `sardry_plan.md` (sardry アプリ)

## 1. 目的とスコープ

- リレーの処理をプラグイン側に置き、libwebrtc のパッチを汎用の部品だけに保ちます。
- リレーを Dart に公開し、`getDisplayMedia` からリレーのトラックを作れるようにします。これで livekit_client を変えずに済みます。
- libwebrtc のパッチとそのビルドのしかけを、このフォークの中に置きます。追従するリポジトリを増やさないためです。
- PoC のスコープ: Linux x64 のみ。Windows x64 は後続の作業で追加済み。

## 2. 現状

- 上流のリポジトリは `4ster1sk/flutter-webrtc` (`74d6b14`) です。WHIP の作業は `kozakura913/flutter-webrtc` (上流のフォーク) の `whip-relay-poc` で行い、sardry は `e4ad6cf` に固定しています。Linux 用の libwebrtc は `m150.7871.09-p6` です。
- ネイティブのコード: `common/cpp` (共通)、`linux/`、`windows/`。メソッドの振り分けは `common/cpp/src/flutter_webrtc.cc` です。
- libwebrtc のダウンロード: `third_party/CMakeLists.txt` が `third_party/libwebrtc_version.ini` から `binary_version` と `download_url` を読み、`<download_url>/<binary_version>/libwebrtc-<os>-<arch>-release.zip` を組み立てます。Windows と Linux は同じ URL を使い、zip はファイル名だけでキャッシュされます。
- `getDisplayMedia`: `FlutterScreenCapture::GetDisplayMedia` が `video.deviceId.exact` を `source_id` として読みます。
- `GetRtpReceiverById` があり (FrameCryptor で使っています)、`receiverId` は `flutter_peerconnection.cc` が返します。
- このフォークには RNNoise、音声のループバック、Wayland の画面キャプチャのパッチがすでに入っていて、今回の作業とはぶつかりません。

## 3. ブランチ

- `kozakura913/flutter-webrtc` の `whip-relay-poc` (`74d6b14` から作成)。必要に応じて、フォークの main に rebase します。

## 4. 変更内容

### 4.1 OS ごと、リリースごとの libwebrtc

- `libwebrtc_version.ini`: 省略できるキー `binary_version_linux`、`download_url_linux`、`sha256_linux` を足します (`_windows` も同様)。ない場合は共通のキーを使います。
- Linux はこのフォークの Release を指します (例: `https://github.com/kozakura913/flutter-webrtc/releases/download`、バージョン `m150.7871.09-p6`)。Windows は上流のビルドのままです。
- キャッシュする zip と展開先のディレクトリ名にバージョンを含め、バージョンを変えたら再ダウンロードされるようにします。

### 4.2 ビルド時の機能フラグ

- CMake のオプションとコンパイル定義 `FLUTTER_WEBRTC_ENCODED_RELAY` を足します (PoC では Linux で ON)。`rtc_encoded_relay.h` とパッチで足した API を使うコードは、これが定義されたときだけコンパイルします。上流の libwebrtc に対する Windows のビルドには影響しません。
- 実行時の確認: 機能がコンパイルされていなければ、`encodedRelayIsSupported` は false を返します。

### 4.3 ネイティブのリレー (`common/cpp/src/flutter_encoded_relay.cc`)

リレーはプラグイン側で実装し、使うのはパッチが足した汎用の部品だけです:

| メソッド | 引数 | 戻り値 | 動作 |
|---|---|---|---|
| `encodedRelayIsSupported` | なし | `bool` | 機能がコンパイルされているか |
| `createEncodedRelay` | `peerConnectionId`, `receiverId` | `{relayId}` | レシーバーを探して映像であることを確かめ、`CreateCustomVideoSource` でカスタム映像ソースを作り、パッチ 01 のオブザーバーを設定して、リレーを保存する |
| `encodedRelayGetStats` | `relayId` | `{frames, keyFrames, dropped, width, height}` | 統計を返す |
| `encodedRelayRequestKeyFrame` | `relayId` | なし | `RequestKeyFrame` を呼ぶ (今の OBS は無視する) |
| `disposeEncodedRelay` | `relayId` | なし | オブザーバーを外し、このソースから作ったトラックを終了させる |

- `RelayObserver::OnEncodedVideoFrame`: H.264 以外はログに残して捨てます。最初のキーフレームが来るまではフレームを捨てます。幅か高さが 0 なら SPS を解析して解像度を得ます。`CreateEncoded` (パッチ 02) で `RTCVideoFrame` を作り、`source->OnCapturedFrame` で流します。
- 統計: 受け取ったフレーム数、キーフレーム数、捨てたフレーム数を数え、`resolutionChanged` 用に解像度を覚えておきます。
- イベント: リレーごとの EventChannel `FlutterWebRTC/encodedRelayEvent<relayId>` で、`firstKeyFrame`、`resolutionChanged {width, height}`、`ended` を送ります。ネイティブのコールバックは、いったんプラットフォームスレッドにポストしてから送ります。
- 後始末: 接続が閉じたとき、または破棄されたとき (`peerConnectionClose`、`peerConnectionDispose`) に、その接続に紐づくリレーを破棄します。

### 4.4 リレーからの getDisplayMedia

- `source_id` が `whip-relay:` で始まる場合、`factory->CreateVideoTrack(relay->source(), uuid)` で映像トラックを作ってローカルトラックとして登録します。戻り値は通常の `getDisplayMedia` と同じ形にします。
- `cursor`、`maxWidth`、`maxHeight` は無視し (パススルーでは縮小できない)、指定されたらログに残します。音声も無視してログに残します。
- リレーが終わったら、既存の画面共有の終了通知 (`f00e54f` で追加) でトラックの終了を伝えます。
- レンダラー: リレーのフレームはネイティブで符号化済みで、`ToI420()` は nullptr を返します。`FlutterVideoRenderer` はクラッシュせずにこうしたフレームを読み飛ばす必要があります。

### 4.5 Dart の API

新規ファイル `lib/src/native/encoded_relay_impl.dart` を作り、`lib/flutter_webrtc.dart` から export します:

```dart
class EncodedRelay {
  static Future<bool> isSupported();
  static Future<EncodedRelay> create(RTCPeerConnection pc, RTCRtpReceiver receiver);
  String get id;
  // livekit_client に画面共有のソース ID として渡す
  String get displaySourceId => 'whip-relay:$id';
  Stream<EncodedRelayEvent> get events;
  Future<EncodedRelayStats> getStats();
  Future<void> requestKeyFrame();
  Future<void> dispose();
}

sealed class EncodedRelayEvent {}
class EncodedRelayFirstKeyFrame extends EncodedRelayEvent {}
class EncodedRelayResolutionChanged extends EncodedRelayEvent { final int width, height; }
class EncodedRelayEnded extends EncodedRelayEvent {}
```

- `peerConnectionId` と `receiverId` は、ネイティブ実装のクラスから取ります。
- Linux 以外では、`isSupported()` は false を返し、`create` は `UnsupportedError` を投げます。

### 4.6 このリポジトリに置くパッチとビルドのしかけ

- `third_party/libwebrtc/VERSIONS`、`third_party/libwebrtc/patches/` (01〜03 と `core/`)、`third_party/libwebrtc/scripts/` (段階 A、段階 B、verify) を置きます。中身は `libwebrtc_patch_plan.md` に書いています。
- このリポジトリの 2 つのワークフロー `libwebrtc-bundle.yml` と `libwebrtc-build.yml` で、バンドルと Release 用の zip を作ります。
- `libwebrtc_version.ini` には、プラグインと Release を一緒に上げる必要があることを書いておきます。

## 5. テスト

- `EncodedRelay` の Dart の単体テスト: メソッドチャネルをモックし、メソッド名、引数名、エラーの対応付け、イベントの解析を確認します。
- example アプリの手動テスト用ページ: 1 つのプロセス内でのループバック。PC1 が画面キャプチャから H.264 (OpenH264) を送り、PC2 のレシーバーで `EncodedRelay` を作り、`getDisplayMedia(whip-relay:...)` でリレーのトラックを作って PC3 から PC4 へ送り、描画します。sardry と OBS なしで試せます。
- 可能なら、Linux の xvfb 上でこのループバックを integration test として動かします。
- ネイティブの処理とパッチの動作は、`libwebrtc_patch_plan.md` のラッパーのスモークテストで確かめます。

## 6. タスクと完了条件

| # | 進捗 | タスク | 完了条件 |
|---|---|---|---|
| F1 | 完了 | OS ごと、リリースごとの libwebrtc のダウンロードと、バージョン付きのキャッシュ | Linux はこのフォークの zip を落とし、Windows は変わらない |
| F2 | 完了 | リレー、`getDisplayMedia` の分岐、Dart の API | example のループバックのページでリレーのストリームを送れる |
| F3 | 完了 | イベント、dispose、終了通知 | リレーが終わるとトラックも終わる |
| F4 | 完了 | 単体テスト | テストが通る |
| F5 | 完了 | sardry を新しい ref に固定 | sardry がこのフォークでビルドできる |

`sardry_plan.md` の S0 で `e4ad6cf` に固定済み。Linux の libwebrtc は `m150.7871.09-p6` (AV1 と Opus のパススルーを含む)。上記の 4.3 と 4.5 は H.264 のみの記述のままなので、実装に合わせて更新が必要。

## 7. リスク

| リスク | 対策 |
|---|---|
| livekit_client がソース ID を別の形で渡すかもしれない | デスクトップで `ScreenShareCaptureOptions` が制約 (`deviceId.exact`) に変換される形を確認する |
| Windows のビルドが壊れる | 機能フラグで分ける。CI で Windows もビルドし続ける |
| ネイティブのフレームでレンダラーがクラッシュする | `ToI420()` が nullptr を返すフレームは読み飛ばす。sardry では WHIP のローカルプレビューを出さない |
| プラグインと libwebrtc の組み合わせがずれる | バージョン付きの ini のエントリと、起動時の libwebrtc のバージョンのログ |

## 8. 未決事項

- イベントを、リレーごとの EventChannel にするか、既存の共通のイベントチャネルにするか。
- PoC のコードを、上流の flutter-webrtc に提案できる形に保つかどうか。
