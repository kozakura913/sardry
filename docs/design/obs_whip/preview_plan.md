# OBS WHIP プレビュー作業計画(flutter-webrtc 側)

本ドキュメントでは、flutter-webrtc のフォークとパッチ適用済みの libwebrtc ラッパーに必要な機能を列挙し、画面共有ピッカーと通話中(共有中)の両方で OBS WHIP 入力のプレビューを表示するための作業計画、テスト、リリース手順をまとめます。

- 対象: Linux x64 / Windows x64 デスクトップ、映像コーデック H.264 / AV1。
- 対象外: 音声のプレビューとモニタリング、トランスコード、サイマルキャストのパススルー、arm64。
- 基準: `kozakura913/flutter-webrtc` の `whip-relay-poc`、コミット `d0228028b86326ee2c8650f1c7ca2944f0557c7d`、libwebrtc アーティファクト `m150.7871.09-p11`。

## 1. 現在の動作と問題点

エンコード済みリレーは、受信側の `RTCRtpReceiver` にオブザーバーを設置します。オブザーバーが設置されている間、`EncodedFrameTransformer` はエンコード済みフレームをオブザーバーにだけ渡し、レシーバーのデコーダーへは渡さないため、リモート映像トラックからフレームが出ません。またリレーは、フレームがエンコード済みのカスタムビデオソースからローカルトラックを作りますが、`flutter_video_renderer.cc` はエンコード済みフレームを破棄するため、リレーのトラックもレンダリングできません。

オブザーバーが設置されていないときは、同じトランスフォーマーがレシーバー登録のコールバックを通じてフレームをデコーダーへ戻します。したがって、オブザーバー設置中も任意でフレームをデコーダーへ流せるようにすれば、2 つ目のデコーダーを作らず、パススルー経路も変えずに、既存のリモート映像トラックで OBS 入力をレンダリングできます。

## 2. flutter-webrtc リポジトリで必要な機能

### F1. libwebrtc ラッパー: リレー中のデコード(必須)

オブザーバーのコールバック後に、リレー経路を変えずに各エンコード済み映像フレームをレシーバーのデコーダーへ転送する、オプトインの切り替えを追加します。

- パッチ: `third_party/libwebrtc/patches/01-receiver-encoded-frames.patch`(`webrtc-sdk/libwebrtc-wrapper` の `030d6cb35cd9a90ed4309cd5da339922adcb6c4c` に適用)。
- `include/rtc_rtp_receiver.h`: `RTCRtpReceiver` に `virtual void SetEncodedVideoFrameDecodingEnabled(bool enabled) = 0;` を追加します。デコードは既定で無効で、フレームごとに CPU を消費し、オブザーバーへ渡すフレームには影響しないことをコメントに書きます。
- `src/rtc_rtp_receiver_impl.h` と `src/rtc_rtp_receiver_impl.cc`:
  - `EncodedFrameTransformer` に `bool decode_video_frames_ = false;` を追加し、既存のミューテックスで保護します。
  - `EncodedFrameTransformer` にセッターを追加します。
  - `Transform` で `video_observer_->OnEncodedVideoFrame(...)` を呼んだあと、`decode_video_frames_` が true かつ `video_callback_` が設定されていれば `video_callback_->OnTransformedFrame(std::move(frame));` を呼びます。
  - 既存のオブザーバーなし経路(常にデコーダーへ転送)と音声の経路は変えません。
  - `RTCRtpReceiverImpl` に `bool decode_video_frames_ = false;` を持たせ、トランスフォーマー作成前に呼ばれた設定も保存し、トランスフォーマー作成時に適用します(設定はプラットフォームスレッド、`Transform` はネットワークスレッドなので、実際の切り替えはトランスフォーマーのミューテックス内で行う)。
- パッチ 02、03、04 は変更しません。パッチ 01 が変わるため `VERSIONS` のパッチハッシュだけ更新します。
- `scripts/verify.py` の追加シンボル確認の一覧に `SetEncodedVideoFrameDecodingEnabled` を追加します。公開ヘッダーに足す型は `bool` だけで、`scripts/check_patch_api.py` の制約(標準ライブラリ型の持ち込み禁止)を満たします。

### F2. プラグイン: リレーのプレビュー切り替え(必須)

上記の切り替えをエンコード済みリレー API から使えるようにします。

- `common/cpp/include/flutter_encoded_relay.h` と `common/cpp/src/flutter_encoded_relay.cc`:
  - `IsEncodedRelayMethodName` とメソッドの分岐に `encodedRelaySetPreviewEnabled` を追加します。
  - 引数は `relayId` と `enabled` とします。リレーが存在しないときはエラーを返します。
  - `RelayState` に `preview_enabled` を持たせます。リレー作成時は create リクエストの `previewEnabled` をレシーバーへ適用し、メソッド呼び出し時は `SetEncodedVideoFrameDecodingEnabled(enabled)` で更新します。
  - プレビューを有効にしたときは、デコーダーがキーフレームから始められるよう `receiver->RequestKeyFrame()` を 1 回呼びます。OBS は PLI を無視するため、これはベストエフォートとします。
  - リレーを破棄するときは、オブザーバーを外す前にデコードのフラグを false に戻し、既存のデタッチ動作は維持します。
  - スタブビルド(`FLUTTER_WEBRTC_ENCODED_RELAY` 未定義)では、ほかのメソッドと同じく `EncodedRelayUnsupported` を返します。
- `lib/src/native/encoded_relay_impl.dart`:
  - `EncodedRelay.create` に省略可能な名前付き引数 `bool previewEnabled = false` を追加し、`createEncodedRelay` へ `previewEnabled` を渡します。
  - `Future<void> setPreviewEnabled(bool enabled)` を追加し、`relayId` と `enabled` を付けて `encodedRelaySetPreviewEnabled` を呼び、他のメソッドと同じように `PlatformException` を読みやすいエラーに変換します。
  - 診断用に手元の状態を保持し、必要なら `bool get previewEnabled` を公開します。
- `lib/src/web/encoded_relay_impl.dart`: `create` のシグネチャを合わせ、`setPreviewEnabled` は `UnsupportedError` を投げます。

### F3. レンダラー: ストリームなしで映像トラックを描画する(条件付き)

今のレンダラーは、`MediaStream` の ID と任意のトラック ID からリモートトラックを探します。OBS のオファーに `msid` がなく、`onTrack` イベントの `streams` が空だと、プレビューがトラックを見つけられません。P0 でターゲットの OBS が実際に出す SDP を確認し、`streams` が空になり得る場合は `common/cpp/src/flutter_video_renderer.cc` の `VideoRendererSetSrcObject` を広げ、`stream_id` が空で `track_id` が空でないときに `FlutterWebRTCBase::MediaTrackForId(trackId)` でトラックを引けるようにします。あわせて Dart API の `setSrcObject(stream: null, trackId: id)` をドキュメントに書きます。

### F4. テストとサンプル(必須)

- `third_party/libwebrtc/tests/relay_preview_test.cc`: `relay_detach_contract_test.cc` と同じように、偽の `RtpReceiverInterface` で `RTCRtpReceiverImpl` を駆動するネイティブテストを追加します。
- `third_party/libwebrtc/scripts/relay_detach_test.py`: `TESTS` とコマンドラインの選択肢に新しいテストを追加します。
- `test/unit/encoded_relay_test.dart`: `create` の新しい引数、新しいメソッドの呼び出し、エラー処理、Web スタブをテストします。
- `example/lib/src/encoded_relay_loopback_sample.dart`: PC2 のリモートトラックを描画し、プレビューのオンとオフを切り替えて、sardry を使わずに手動で確認できるようにします。
- `third_party/libwebrtc/README.md`、`CHANGELOG.md`、API のコメントを更新します。

### F5. アーティファクトのビルドとピンの更新(必須)

- `third_party/libwebrtc/VERSIONS` の 01 のパッチハッシュを更新し、`artifact_tag` を次のタグ(例: `m150.7871.09-p12`)へ上げます。変わるのはラッパーのパッチだけなので、段階 A のバンドルは変わりません。
- `.github/workflows/libwebrtc-build.yml` を実行し、ビルド、`verify.py`、ネイティブテストを通して新しいアーティファクトを公開します。
- `third_party/libwebrtc_version.ini` の `binary_version_linux` と `sha256_linux`、および sardry の `pubspec.yaml` と `pubspec.lock` の依存関係のピンを更新します。

## 3. 作業計画

| フェーズ | 作業内容 | 完了基準 |
|---|---|---|
| P0 | 要件と基準値の確認。OBS の SDP に `msid` があるか、H.264 / AV1 のデコーダーが使えるかを確認し、プレビュー無効時の CPU 使用率とレシーバーの `framesDecoded` を記録する。 | 確認した事実をこのドキュメントに記録し、F3 の要否を決める。 |
| P1 | パッチ 01 に F1 を実装し、F4 のネイティブテストを追加する。 | パッチ 01 が固定したラッパーに適用できる。ネイティブテストが通る。プレビュー無効時は `framesDecoded` が 0 のまま、有効時は増える。 |
| P2 | プラグインと Dart に F2 を実装し、Dart テスト、サンプル、ドキュメントを追加する。 | `flutter analyze` と Dart テストが通り、サンプルで PC2 のリモートトラックが表示される。 |
| P3 | P0 で必要と判断した場合は F3 を実装し、テストを追加する。 | `streams` が空でもトラックだけで描画できる。 |
| P4 | アーティファクトをビルドして公開し(F5)、バージョンのピンを更新する。 | 新しいタグが公開され、`verify.py` が通り、sha256 が一致し、sardry の Linux x64 ビルドが新しいアーティファクトを使う。 |
| P5 | sardry へ統合し、受け入れ確認を行う(取り決めは 8 節を参照)。 | 5 節の受け入れ項目がすべて通る。 |

## 4. API の取り決めと注意事項

- 既定ではプレビューは無効です。無効の間、レシーバーは従来どおりストリームをデコードしません。
- プレビューを有効にしても、リレーへ届くフレームとタイミングは変わりません。先にオブザーバーのコールバックを実行し、そのあと同じフレームをデコーダーへ渡します。
- プレビューはリレーごとに設定します。同じレシーバーに 2 つのリレーを作ると後からの設定が勝ちます。レシーバーあたり複数のリレーを作ることはサポートしないものとし、ドキュメントに書きます。
- プレビューのストリームは、レシーバーがもとから持つリモート映像トラックです。プレビュー用の新しいトラック、ソース、ストリームは作りません。
- アプリケーションは `RTCVideoRenderer` でリモートトラックを描画し、初期化と破棄を受け持ちます。リレー API が制御するのはデコードだけです。
- デコードは、プレビュー用のウィジェットが少なくとも 1 つ実際に表示されている間だけ有効にします。ピッカーのプレビューと自分のタイルが同時にマウントされ得るため、アプリケーション層で参照カウントを使います。
- プレビューを無効にするとデコードは止まりますが、デコーダーは破棄しません。再度有効にするとキーフレームを要求します。次のキーフレームまでのフレームは欠けたり乱れたりすることがあります。
- リレーの作成中や破棄中に呼ばれても、どのメソッドも安全でなければなりません。フラグはオブザーバーと同じミューテックスで保護し、オブザーバーを `nullptr` で外すことはありません。

## 5. 検証と受け入れ基準

- ネイティブのユニットテスト:
  - オブザーバーを設定しプレビューを無効にした状態で、オブザーバーはフレームを受け取り、デコーダーのコールバックは受け取らない。
  - オブザーバーを設定しプレビューを有効にした状態で、オブザーバーとデコーダーのコールバックの両方が各フレームをちょうど 1 回ずつ受け取る。
  - プレビューを無効にするとデコーダーのコールバックは止まり、オブザーバーはフレームを受け取り続ける。
  - トランスフォーマーができる前にフラグを設定しても、トランスフォーマー作成時に適用される。
  - 音声の経路とデタッチの経路は変わらない。
- Dart のユニットテスト: `create` の引数、メソッドチャネルの引数、エラーの変換、Web スタブ。
- OBS と sardry を使った手動確認:
  - 共有前の WHIP タブと、通話中の自分の画面共有タイルにプレビューが出る。
  - H.264 と AV1 の両方で映像が出て、E2EE のルームでも動作する。
  - 開始、停止、再共有、OBS の停止、セッションの終了、アプリの終了でクラッシュしない。
  - リレーの統計(フレーム数、キーフレーム数、破棄数、解像度)が、プレビューのオンとオフで変わらない。
  - レシーバーの `getStats` で、プレビュー無効時は `framesDecoded = 0`、有効時は増える。
  - プレビューのオンとオフで、H.264 と AV1 の 1080p30 / 1080p60 の CPU 使用率を測り、結果を記録する。
- 回帰: 既存のネイティブテスト(`relay_detach_contract_test`、`relay_detach_passthrough_test`、`passthrough_rate_test`、`av1_scalability_mode_test`)、`flutter test`、sardry の analyze と test がすべて通る。

## 6. リスクと対策

| リスク | 対策 |
|---|---|
| デコードによる CPU 負荷(特に AV1 と高いフレームレート) | プレビューのウィジェットが表示されている間だけデコードを有効にし、通常の通話中は無効にする。計測してドキュメントに残し、低性能な環境ではアプリ側でプレビューを無効にできるようにする。 |
| 最初のプレビューフレームまでの遅延 | 有効化時にキーフレームを要求し、待機状態を表示する。OBS は PLI を無視し、1〜2 秒ごとにキーフレームを送ることをドキュメントに書く。 |
| 再有効化直後の乱れやフレームの欠落 | 次のキーフレームを待つ。それまではプレースホルダーを表示する。 |
| 切り替えや破棄のときのデッドロックと競合 | 既存のパススルー経路と同じミューテックスの使い方をする。切り替えと破棄のテストを行い、`SetFrameTransformer` に `nullptr` を渡さない。 |
| エンコード済みフレームによるレンダラーのクラッシュ | プレビューはデコード後のリモートトラックを描画するため、フレームは I420 になる。レンダラーにある既存のエンコード済みフレームのガードは残す。 |
| OBS が `msid` を省略したときの `streams` の空 | F3 を実装する。 |
| アーティファクトとの ABI やシンボルの不一致 | 段階 B でビルドし、`verify.py` を実行し、sha256 を固定する。 |
| パススルー経路の回帰 | パッチ 02〜04 には手を触れず、前後でリレーの統計とレシーバーの `framesDecoded` を比べる。 |

## 7. 変更するファイル(flutter-webrtc)

- `third_party/libwebrtc/patches/01-receiver-encoded-frames.patch`
- `third_party/libwebrtc/VERSIONS`
- `third_party/libwebrtc/README.md`
- `third_party/libwebrtc/scripts/verify.py`
- `third_party/libwebrtc/tests/relay_preview_test.cc`(新規)
- `third_party/libwebrtc/scripts/relay_detach_test.py`
- `common/cpp/include/flutter_encoded_relay.h`
- `common/cpp/src/flutter_encoded_relay.cc`
- `common/cpp/src/flutter_video_renderer.cc`(F3 が必要な場合だけ)
- `lib/src/native/encoded_relay_impl.dart`
- `lib/src/web/encoded_relay_impl.dart`
- `test/unit/encoded_relay_test.dart`
- `example/lib/src/encoded_relay_loopback_sample.dart`
- `third_party/libwebrtc_version.ini`(アーティファクトの公開後)
- `CHANGELOG.md` と API のコメント

## 8. sardry 側の取り決め(参考)

- 新しい flutter-webrtc のコミットと libwebrtc のアーティファクトを固定する。
- セッションの `onTrack` イベントから、リモートの映像トラックを `previewSource` (stream と trackId) として公開し、変化を `previewSourceChanges` で通知する。
- プレビュー設定は `whipPreviewEnabledProvider` で持つ。既定はオンで、キー `voice_whip.preview.v1` に保存する。サーバー設定 (ポートとトークン) とは別に持つことで、切り替えても待受けサーバーやセッションを再起動しない。
- オン/オフの切り替え UI は画面共有設定ページの WHIP 節にだけ置く。設定がオフのとき、WHIP タブと通話中の自分の共有タイルはプレビューの代わりにプレースホルダーを表示する。
- ランタイムは `acquirePreview` と `releasePreview` で参照カウントを持つ。デコードは設定がオンの間だけ要求され、リレーやセッションが後から作られた場合も含めて現在のセッションへ反映する。
- プレビューのウィジェット `WhipPreviewView` は WHIP タブと通話中の自分の WHIP 共有タイルで共用し、配信しているエンコード済みのトラックではなく、受信側のリモートトラックを描画する。設定の読み込み中はデコードを開始しない。
- テストでは、`screenShareNativePreviewBuilderProvider` と同じように `whipPreviewBuilderProvider` でネイティブのレンダラーを差し替えるビルダーを注入する。
- 偽のセッション、偽のリレー、ユニットテスト、ウィジェットテストを更新する。

## 付録: コマンド

段階 A のバンドルに対してネイティブテストを実行します:

```bash
python3 third_party/libwebrtc/scripts/relay_detach_test.py --test preview
```

Dart テストと静的解析を実行します:

```bash
flutter analyze
flutter test test/unit/encoded_relay_test.dart
```

アーティファクトの公開後、sardry のバージョンファイルとピンを更新します。
