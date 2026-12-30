# OBS WHIP 入力: sardry の作業計画

関連ドキュメント: `libwebrtc_patch_plan.md` (パッチで運用する libwebrtc), `flutter_webrtc_fork_plan.md` (flutter_webrtc フォーク), `block_noise_plan.md` (パススルー配信のブロックノイズ対策)

flutter-webrtc 側の実装は別作業で完了しています (`https://github.com/kozakura913/flutter-webrtc/tree/whip-relay-poc`)。この計画では、その取り込みと sardry アプリ側の統合を扱います。

作業ブランチ: `feature/obs-whip-input`

## 1. 目的とスコープ

- 画面共有のソースとして「OBS (WHIP)」を選べるようにします。
- OBS はストリームを、アプリが localhost で立てる WHIP のエンドポイントに送ります。アプリは受け取った映像 (H.264 / AV1) と音声 (Opus) をデコードも再エンコードもせず、flutter-webrtc のエンコード済みリレーを使って画面共有 (映像と `screenShareAudio`) として LiveKit に配信します。
- PoC のスコープ: Linux x64 / Windows x64、映像 (H.264 / AV1)、音声 (Opus)、E2EE ルームでの利用。開発者向けの設定は設けず、対応環境では常に使えるようにします。
- flutter-webrtc の実装は本計画の対象外です。sardry はフォークが公開するリレー API を利用し、`pubspec.yaml` の override で固定します。
- libwebrtc の運用がフォークから「上流 + パッチ」に変わっても、アプリ側のコードは変わりません。

## 2. 背景

| 選択肢 | 結果 |
|---|---|
| OBS のプロジェクターをウィンドウキャプチャする | 今のままで動くが、ウィンドウを開いておく必要があり、再エンコードも入る |
| OBS の仮想カメラ | コストは低いが、音声がなく、Linux では v4l2loopback が要る |
| アプリで WHIP を受けてパススルーする | 採用。映像 (H.264 / AV1) と音声 (Opus) を再エンコードなしで中継でき、E2EE が効く |
| WHIP で LiveKit Ingress に送る | 不採用。メディアの E2EE がかからず、MatrixRTC の参加者にならず、クライアントからは Ingress を作れない |
| RTMP / SRT / NDI | 不採用。遅延が大きいか、コストが高い (フレームの注入とライセンス) |

## 3. 現状

- 画面共有の制御: `lib/features/voice/controller/voice_screen_share_controller.dart` (`desktopCapturer` でソースを列挙し、`createScreenShareTrack(WithAudio)` でトラックを作り、Wayland のポータル経由で事前に取得したトラックを扱い、`publishVideoTrack` で配信します。システム音声のトラックは `screenShareAudio` として `publishAudioTrack` で配信します)。
- UI: `lib/features/voice/ui/screen_share_picker_dialog.dart`, `lib/features/voice/ui/screen_share_settings_page.dart`。
- 設定: `lib/features/voice/screen_share_options.dart` (main が `broadcast_settings.dart` から分離した)。`buildScreenSharePublishOptions` は、サイマルキャストをオフにし、`maintainResolution`、最大ビットレート 500〜20000 kbps、5 / 30 / 60 fps を設定します。
- ソースのモデル: `lib/features/voice/voice_models.dart` の `VoiceScreenShareSource`。
- プラットフォームの判定: `lib/features/voice/voice_providers.dart`。
- 暗号化されたルームでは E2EE が有効になります (`VoiceController`)。
- flutter-webrtc は、`pubspec.yaml` の `dependency_overrides` でフォーク `kozakura913/flutter-webrtc` のコミット `e4ad6cf` (`whip-relay-poc`) に固定します。
- flutter-webrtc フォークには、エンコード済みの映像 (H.264 / AV1) と音声 (Opus) をデコードせずにローカルトラックへ転送するリレーが実装済みです。Linux 用の libwebrtc は `m150.7871.09-p6` の成果物を使います。

## 4. ユーザーの操作の流れ (PoC)

1. 対応環境では、通話中に画面共有ピッカーの「OBS (WHIP)」タブを開いている間だけ、WHIP サーバーが `127.0.0.1:15944` で待ち受けます。タブを離れるかダイアログを閉じると待受けを止めます (開発者向けの有効化操作はありません)。
2. 画面共有の設定ページに、WHIP の URL (`http://127.0.0.1:15944/whip`)、ベアラートークン (コピーと作り直しの操作付き)、ポート、OBS の推奨設定が表示されます。待機中でないときは、待ち受けていない旨も表示します。
3. OBS の「設定 > 配信」でサービスに「WHIP」を選び、URL とトークンを貼り付けます。エンコーダーは映像に H.264 (x264 かハードウェア) または AV1、音声に Opus を選びます。H.264 / AV1 とも CBR、キーフレーム間隔 1〜2 秒とし、ビットレートとフレームレートは OBS 側の設定に従います。
4. 画面共有のピッカーを開き、「OBS (WHIP)」タブを選びます。タブを開いた時点で待受けが始まります。状態として、OBS を待っている、接続済み (解像度、fps、映像コーデック、音声の有無)、エラーのいずれかが表示されます。
5. OBS で配信を始めます (タブを開く前でも後でもかまいません)。最初のキーフレームが届くと、「共有を開始」が押せるようになります。音声だけの配信では映像が届くまで待機し、開始できません。
6. 共有を始めると、映像が画面共有として、音声があれば `screenShareAudio` として配信されます。止めると配信が止まり、WHIP のセッションは OBS が配信をやめるまで残ります (再び共有を開始できます)。
7. OBS が止まると (DELETE リクエストか接続断)、画面共有が終わり、メッセージが表示されます。タブを閉じた場合も待受けとセッションが終わり、共有中なら共有も止まります。

## 5. 設計

### 5.1 新規ファイル

- `lib/features/voice/whip/whip_server.dart`: `dart:io` の `HttpServer` を `127.0.0.1` だけで待ち受けさせます。ポートは設定で変えられ、既定は 15944 です。
  - `POST /whip`: `Authorization: Bearer <token>` を定数時間で比較して検証し、`Content-Type: application/sdp` を要求します。セッションは同時に 1 つだけ (使用中なら 409)。`WhipSessionFactory` でセッションを作り、SDP のアンサー、`Location: /whip/<sessionId>`、`Content-Type: application/sdp` を付けて 201 を返します。
  - `DELETE /whip/<sessionId>`: セッションを閉じて 200 を返します。
  - `PATCH`: 405 (トリクル ICE には対応しません)。`OPTIONS`: 許可するメソッドを付けて 204。
  - それ以外のリクエスト: 404 か 405。ボディのサイズは 64 KiB までにします。リクエストは fine レベルでログに残し、トークンは決して記録しません。
  - 待受けは、通話中にピッカーの WHIP タブを開いている間だけ行います。タブを離れる・ダイアログを閉じる・通話から抜けるときは、待受けを止めて接続中のセッションも閉じます (共有中なら共有も止めます)。
- `lib/features/voice/whip/whip_session.dart`: ICE サーバーなし、`max-bundle` の `RTCPeerConnection` を包みます。
  - オファーをリモートの description に設定し、映像は H.264 と AV1、音声は Opus を優先するよう `setCodecPreferences` をします。映像と音声のトランシーバーを有効にし、映像・音声の両方を受け取ります。
  - アンサーを作り、ICE の候補を集め終わるまで待って (タイムアウト 2 秒)、ローカルの description を返します。
  - 映像のトラックが届いたら、flutter-webrtc のエンコード済み映像リレーを作ります。音声のトラックが届いたら、エンコード済み音声リレーを作ります。ネゴシエーションの結果が対応コーデック外 (映像が H.264 / AV1 以外、音声が Opus 以外) になった場合はエラーにして止めます。
  - 映像が届くまでは、音声だけ届いても共有を開始できる状態にしません (音声のみの OBS 配信は映像を待機します)。映像のみの配信は許容し、音声なしで共有します。
  - リレーから映像・音声のローカルトラックを作れるようにし、トラック ID とリレーのイベント・統計を公開します。
  - 状態のストリームとして、接続中、接続済み、配信中 (幅、高さ、映像コーデック、音声の有無)、終了 (理由) を公開します。接続状態が failed か closed になったら、セッションを終えます。
- `lib/features/voice/whip/whip_models.dart`: 純粋な Dart のモデル (`WhipState`、`WhipConfig`、映像コーデック)。`WhipConfig` はポートとトークンを持ちます (有効化フラグは持ちません)。
- `lib/features/voice/whip/whip_settings.dart`: shared_preferences にポートとトークンを保存します。トークンは 32 バイトの乱数を base64url にしたもので、WHIP 設定を初めて使うときに作ります。作り直す操作も用意します。
- `lib/features/voice/whip/whip_providers.dart`: サーバーを制御する Riverpod の `Notifier`。対応環境では、通話中で、ピッカーの WHIP タブを開いているか、セッション・共有が生きている間サーバーを動かす (セッション中は待受けを維持する。詳細は進捗メモの S4 を参照)。
- `lib/features/voice/ui/screen_share_whip_tab.dart`: ピッカーのタブ。待機中、接続済み、エラーの状態と、統計から得た解像度・fps・映像コーデック・音声の有無・ビットレートを表示します。

### 5.2 既存ファイルの変更

- `voice_providers.dart`: `whipInputSupportedProvider` を足します。Linux で、flutter-webrtc のエンコード済みリレーが利用可能なときに true になります。開発者向け設定の有無では判定しません。
- `voice_models.dart`: 画面共有ソースの種類として WHIP を足します (モニター、ウィンドウ、WHIP)。WHIP の状態表示用のモデルもここに足します。
- `screen_share_options.dart` (main が `broadcast_settings.dart` から分離したファイルで、WHIP 用の追加もここに入れました):
  - `buildScreenShareCaptureOptions` は WHIP の映像ソース ID を受け付けます。カーソルと最大サイズ・フレームレートは付けず、`captureScreenAudio` は音声リレーが生きているときに true にします (修正: リレーの音声トラックは `deviceId: exact whip-relay:<id>` の `getDisplayMedia` の `audio: true` で届くため、キャプチャ側で音声要求が必要)。
  - `buildScreenSharePublishOptions(settings, {WhipVideoCodec? codec})`: パススルーのときは、ネゴシエーションされた映像コーデックに合わせて `videoCodec` を `h264` または `av1` にし、バックアップコーデックをオフにし、サイマルキャストはオフのまま `maintainResolution` にし、送信側がフレームを捨てないよう `maxBitrate` を設定のスライダー上限 (20000 kbps) にします。`maxFramerate` は API 上必須なので 120 にします (修正: 実質無制限。指定しないことはできない)。
  - 音声は既存の画面共有音声と同じ配信経路 (`screenShareAudio`) を使い、`AudioPublishOptions(red: false)` のままエンコード済み Opus をパススルーします。
- `voice_screen_share_controller.dart`: WHIP で共有する経路を足します。WHIP のソースでリレーから映像と音声のトラックを作り、パススルー用のオプションで `screenShareAudio` と一緒に配信します。停止時は publish だけを外してローカルトラックを破棄し、WHIP セッションとリレーは維持して再共有できるようにします。リレーが終わったら (OBS の停止・切断)、理由を付けて共有を止めます。Wayland のポータルの経路は WHIP では使いません。
- `screen_share_picker_dialog.dart`: 対応している環境では WHIP のタブを常に表示します (Wayland ネイティブポータル経由でも表示)。タブを開いている間サーバーを動かし、閉じるときは「共有を開始」でハンドオフしたか共有・セッションが生きているかで残すか決めます (セッション中は待受けを維持。キャンセルやタブ切り替えではセッションごと閉じる)。フレームがネイティブなので、ローカルプレビューの代わりに状態のカード (解像度、fps、映像コーデック、音声の有無、破棄フレーム) を表示します。最初のキーフレームが届くまで開始ボタンを押せなくします。
- `screen_share_settings_page.dart`: WHIP の項目を足します (URL、トークン、ポート、OBS の推奨設定、サーバーの起動エラー、待機中かどうかの表示)。有効化のトグルは置きません。
- `voice_error_format.dart`: WHIP のエラーメッセージ (ポートが使用中、OBS が切断した、対応していない映像コーデック、対応していない音声コーデック、音声リレーの失敗、publish 失敗) を足します。音声だけ失敗した場合は映像の共有を継続し、警告を出します。
- l10n: `lib/l10n/app_ja.arb` に新しいキーを足し、`lib/l10n/generated/` を生成し直します。
- `pubspec.yaml`: flutter-webrtc の override を `kozakura913/flutter-webrtc` の固定コミット `e4ad6cfb2accdd1a7f3add20c5668f21323ec298` (`whip-relay-poc` の音声・AV1 対応と libwebrtc `m150.7871.09-p6` の固定を含むもの) に向けます。ブランチ名ではなくコミット SHA で固定します。
- ドキュメント: `README.md` の機能の表とプラットフォームごとの制限を更新し、利用者向けの手順書 `docs/obs_whip.md` を書きます (音声と AV1 の設定を含めます)。

### 5.3 配信

- 映像は H.264 と AV1 を必須にします。ネゴシエーションの結果がどちらでもない場合は、エラーにして止めます。OBS が両方を提示した場合の優先順位は H.264 を先にします。
- 音声は Opus を必須にします。OBS から音声が届かない、または音声トラックがない場合は映像のみで共有を続けます。対応していない音声コーデックになった場合は警告を出し、音声だけを止めます。
- 音声だけの OBS 配信では映像を待機し、共有は開始しません (映像のみの配信は許容します)。
- AV1 を選んだ場合、視聴側のクライアントが AV1 を扱えないと再生できないため、必要なら OBS で H.264 を選ぶようエラーで案内します (再エンコードはしません)。
- E2EE はいつもどおり効きます。映像と音声の両方が FrameCryptor を通ることを、エンドツーエンドのテストで確かめます。
- PoC ではローカルプレビューを出しません。自分の画面共有のタイルにはプレースホルダーを表示します。
- `VideoEncoding.maxBitrate` には実質無制限のセンチネル値 (30 Mbps) を置き、アプリから OBS の出力を制限しません。未設定にすると libwebrtc が既定の 2500 kbps を適用します。livekit_client は画面共有の `x-google-start-bitrate` に maxBitrate の 90% を書き込むため、100 Mbps では 90,000 kbps になっていました。フレームが破棄されたら警告を出します。

### 5.4 ポートとセキュリティ

- `127.0.0.1` だけで待ち受けます。既定のポートは 15944 とし、設定で変えられるようにします。待ち受けに失敗したら、設定画面とピッカーにエラーを出します。
- ベアラートークンは必須で、トークンのないリクエストには 401 を返します。トークンはログに記録しません。
- セッションは 1 つだけ受け付けます (使用中は 409)。サーバーは通話中で、WHIP タブを開いているか、セッション・共有が生きている間だけ動かし、それ以外はリクエストを拒否します。
- 開発者向けの設定で機能を隠すことはしません。対応環境とリレーの利用可否だけで表示を決めます。

## 6. テスト

- `test/voice/whip_server_test.dart`: 認証、メソッド (POST は 201 と `Location`、DELETE は 200、PATCH は 405、不明なパスは 404)、Content-Type、ボディのサイズ制限、使用中の 409 を、ダミーの `WhipSessionFactory` で確かめます。トークンがログに出ないことも確かめます。既定のポートが 15944 であることと、停止中は接続を拒否することも確かめます。
- `test/voice/whip_session_test.dart`: ダミーのピア接続とリレーで、コーデックの指定 (H.264 / AV1 / Opus)、ICE の候補集めの待機、接続状態の対応付け、映像トラックと音声トラックが届いたときのリレー作成、対応外コーデックのエラーを確かめます。音声だけ届いた状態では共有可能にならず、映像が届いてから可能になることも確かめます。
- `test/voice/broadcast_settings_test.dart`: パススルー用の配信オプション (H.264 と AV1 で `videoCodec` が切り替わること、サイマルキャストのオフ、バックアップコーデックのオフ、設定のスライダー上限 (20000 kbps)、`maxFramerate` なし) を確かめます。
- `test/voice/voice_screen_share_controller_test.dart`: WHIP での共有の開始と停止、映像と `screenShareAudio` の publish、停止しても WHIP セッションが残って再共有できること、リレーが終わったときに共有が止まること、音声だけ失敗した場合に映像を続けることを確かめます。
- `test/voice/voice_screen_share_ui_test.dart`: WHIP のタブを出す条件 (開発者設定ではなく対応環境かで決まること)、タブを開くとサーバーが起動して閉じると停止しセッションも閉じること、状態の表示 (解像度、fps、コーデック、音声)、音声のみのときに開始できないこと、最初のキーフレームの後に開始ボタンが押せるようになること、設定画面のエラー表示を確かめます。
- 手動のエンドツーエンドの確認項目:
  - OBS で H.264 (x264)、1080p30、CBR 6000 kbps、キーフレーム間隔 1 秒、Opus 音声を、E2EE のルームにいる sardry (Linux) へ送る。
  - OBS で AV1 (SVT-AV1 かハードウェア) と Opus 音声を送り、同じく E2EE のルームで確認する。
  - Element Call (Chrome と Firefox) と Element X (Android) で映像と音声が再生される。
  - sardry の CPU 使用率が低いままで、getStats の `encoderImplementation` が `PassthroughH264` または `PassthroughAV1` になっている。音声も再エンコードされていないことをリレーの統計で確認する。
  - あとから参加した視聴者の待ち時間が、キーフレーム間隔を超えない。
  - OBS を止めると画面共有 (映像と音声) が終わる。共有の停止後も、OBS が配信中なら再共有できる。
  - ネットワークを絞った状態 (`tc`) でも、キーフレームのところで映像が復帰する。
  - ポートを既存のサービスが使っている状態で、設定画面とピッカーに分かりやすいエラーが出る。

## 7. タスクと完了条件

| # | 進捗 | タスク | 完了条件 |
|---|---|---|---|
| S0 | 完了 | 専用ブランチ `feature/obs-whip-input` を切り、`pubspec.yaml` の flutter_webrtc override を `kozakura913/flutter-webrtc` の固定コミット (音声・AV1 対応を含む) に更新する | Linux で通話と画面共有の回帰テストが通る |
| S1 | 完了 | `whip_server`、`whip_models`、`whip_settings` とテスト | サーバーと設定のテストが通る |
| S2 | 完了 | `whip_session` と、映像 (H.264 / AV1)・音声 (Opus) のリレーを繋ぐ | OBS が接続し、映像と音声のリレーの統計・イベントが得られる |
| S3 | コード完了 (確認待ち) | 画面共有の制御と配信オプション (映像と `screenShareAudio`) | Element Call に映像と音声が映り、E2EE で再生できる |
| S4 | コード完了 (確認待ち) | UI (タブ、設定、エラー) と l10n。タブの開閉でサーバーを起動・停止する | UI のテストが通る。開発者設定なしで対応環境に表示される |
| S5 | 未着手 | エンドツーエンドの確認項目とドキュメント | 確認項目をすべて終える |

### 進捗メモ

- S0: ブランチ `feature/obs-whip-input`、override を `e4ad6cf` (`whip-relay-poc`) に更新し、`pubspec.lock` を更新済み。`flutter analyze` はクリーン。画面共有の回帰テスト (`broadcast_settings`、`voice_screen_share_controller`、`voice_screen_share_ui` の計 99 件) はすべて通過。`flutter test` 全体は、WHIP と無関係な `voice_channel_preview_test.dart` / `join_channel_test.dart` の `tearDownAll` で停止するため未完 (開発環境側の要因として調査中)。
- S1: `lib/features/voice/whip/` に `whip_models.dart`、`whip_settings.dart`、`whip_server.dart` を追加。`test/voice/whip_server_test.dart` (21 件) と `test/voice/whip_settings_test.dart` (9 件) が通過し、`flutter analyze` はクリーン。
  - セッションの作成口は `WhipSessionFactory` / `WhipServerSession` (`answerSdp`、`done`、`close()`) とし、S2 の `whip_session` が実装する。
  - ポートが使用中の判定は `SocketException` のエラーコードと文言の両方で行う (Dart は `shared=false` のバインド失敗を独自文言で返す)。
  - `BytesBuilder` は `dart:io` の再エクスポートが非推奨のため `dart:typed_data` から使う。
  - 開発環境の注意: `flutter test` はネイティブアセットのビルドに GTK3 / X11 / Xi の開発パッケージと clang を必要にする。無い環境では `pkg-config` が失敗してビルド全体が止まる。
- S2: `lib/features/voice/whip/whip_session.dart` にセッションと flutter_webrtc のラッパを追加。`test/voice/whip_session_test.dart` (34 件) と `whip_server_test.dart` の 406 の追加 (計 65 件) が通過。
  - ピア接続 (`WhipPeer`) とエンコード済みリレー (`WhipRelayHandle` / `WhipRelayFactory`) をインターフェース化し、セッション本体は flutter_webrtc の型を direct import しない (webrtc_interface の型のみ)。テストは偽物で駆動する。
  - SDP は `parseWhipSdpMedia()` で読み、H.264 / AV1 の有無をセッション作成前に検査する。検査で弾いたオファーは 406、壊れた SDP は 400 を返す (`WhipUnsupportedVideoCodecException` は `FormatException` を継承)。
  - セッションは setRemote -> 受信側の `setCodecPreferences` (オファーのペイロードタイプと能力の積だけ使い、H.264 -> AV1、Opus の順。red / ulpfec は除く) -> アンサー (ICE 候補集め 2 秒待ち) の順でネゴシエーションする。
  - リレーは `onTrack` で映像トラックが届いた時点で作り、音声はリレー作成時に受信側を固定する仕様のため、音声トラックを 300 ms 待ってから音声付きで作る。音声付きで失敗した場合は警告して映像だけで作り直す。
  - 状態は接続中 -> 接続済み -> 配信中 (最初のキーフレームから。接続よりキーフレームが早い場合は接続完了でそのまま配信中へ進む)。failed / closed / リレー終了でセッションを終える。`stats()` と `requestKeyFrame()` を公開する。
  - 完了条件のうち「OBS が接続し、統計・イベントが得られる」の実機確認は、UI (S4) 実装後の S5 手動確認に回す。S2 では偽のリレーでのユニットテストと SDP 解析のテストで簡易確認とする。
  - `flutter test` 全体は、S0 と同じ `tearDownAll` で 128 件通過後に停止 (環境依存で停止)。停止までの 128 件と、停止箇所より後のファイル (voice_screen_share_* 105 件、whip_* 65 件、voice_join_mute 単独 11 件など) の個別実行はいずれも失敗 0 で通過。
- S3: 配信制御とパススルーオプション。`broadcast_settings.dart` に WHIP 定数とリレー用キャプチャオプション、`buildScreenSharePublishOptions(codec:)` のパススルー分岐を追加。`voice_screen_share_controller.dart` に `WhipScreenShareSource` と `startWhipScreenShare()` を追加。テストは `broadcast_settings_test.dart` (計 38 件) と `voice_screen_share_controller_test.dart` (計 46 件) で通過。
  - 設計の修正: リレーの音声トラックは `getDisplayMedia` の `audio: true` (`deviceId: exact 'whip-relay:<id>'`) で届くため、WHIP キャプチャの `captureScreenAudio` は音声リレー中に true (当初メモの false は誤り)。「システム音声を共有」トグルは WHIP では無視し、音声があるときは常に `screenShareAudio` として配信する。
  - `VideoEncoding.maxFramerate` は API 上必須。パススルーでフレームを落とさないよう 120 を指定する (当初の「指定しない」は不可)。
  - livekit_client 2.15.0 は AV1 画面共有で `scalabilityMode: L1T3` を強制し、サーバーの `enabledPublishCodecs` にないコーデックは黙って書き換える。フォークの `PassthroughAV1` は L1T1 以外を拒否するため、publish 直後に sender の `scalabilityMode` を L1T1 へ補正する (`fixWhipAv1ScalabilityMode`)。
  - コーデックの検証は事前の `enabledPublishCodecs` 照合ではなく、publish 後の `track.sender.parameters.codecs` で行う。書き換えられていたら unpublish して `codecUnsupported` エラー (`whipNegotiatedCodecMismatch`)。
  - WHIP 共有中は配信設定のスライダー変更 (`applyEncoding`) を無視する。共有を止めてもセッション (ソース) は残り、そのまま再共有できる。
- S4: UI とランタイム。`whip_providers.dart` に `whipInputSupportedProvider`、`WhipConfigNotifier`、`WhipRuntime` (サーバーとセッションのライフサイクル) を追加。セッションは `WhipObservableSession` (状態ストリーム・統計・ソース ID) として公開し、`whipSessionFactoryProvider` 経由で注入 (テストは偽セッションで駆動)。ピッカーに `screen_share_whip_tab.dart`、設定画面に WHIP 節、l10n に約 27 キー追加 (gen-l10n 再生成済み)。テストは `whip_providers_test.dart` (9 件) と `voice_screen_share_ui_test.dart` (計 35 件) で通過。
  - ライフサイクル方針 (確定): サーバーは「通話中で、タブが開いているか、セッション・共有・ハンドオフが生きている間」待受けする。セッション中はタブを閉じても待受けとセッションを残す (OBS の配信が続く限り再共有可能)。共有しないままタブを閉じる・キャンセルするとセッションごと閉じ、タブも閉じた状態でセッションが終われば待受けも止まる (以降の POST は 409)。通話から抜けるとすべて止まる。
  - OBS の配信終了 (セッション終了) では共有も止め、`endedSeq` の変化で通話画面が SnackBar に理由を出す。
  - ウィジェット実装で修正した実バグ 2 つ: WHIP タブのタップが `setState` なしで本文へ切り替わらない。Riverpod 3 は `dispose()` での `ref` 使用を禁止するため、ピッカーはランタイムの notifier を `late final` フィールドに確保して `closeTab()` を呼ぶ。
  - 実機確認 (Element Call への配信、E2EE、AV1 の L1T1 補正の実効性) は S5 の手動確認項目として実施。

### S5 で判明した不具合 (2026-12-19)

- 「OBS から映像を受信中」なのに「n フレームが破棄されています」が増え続けた。原因はフォークのリレー (`flutter_encoded_relay.cc`)。H.264 のデルタフレームは RTP メタデータの解像度が 0 で届く (SPS はキーフレームの最初のパケットにしか伝播されない) のに、解像度を前フレームへ補う処理が AV1 分岐にしかなく、`RTCVideoFrame::CreateEncoded` が失敗してデルタフレームがすべて破棄されていた。キーフレームだけが転送されるので破棄カウンタは毎秒増え、視聴側は数秒に 1 枚のスライドショーになる。フォーク側で修正し、キーフレームを待つ判定は libwebrtc 非依存の `encoded_relay_policy.h` に分離して C++ のユニットテスト (`test/unit/cpp/`, build.yml の cpp-unit-tests ジョブ) を追加した。フォークの `whip-relay-poc` に push 済み (dcaa314 / 5611dab / db91f64) で、sardry のピンは db91f64 へ更新した。
- 「共有を開始」したあと共有を止めたときのコアダンプは、OBS が配信を終えたときのコアダンプと同じ原因で確定した (ダンプ `core.matrix_voice.1000.cc117e72...zst`)。障害スレッドは WebRTC のネットワークスレッドで、`RtpVideoStreamReceiverFrameTransformerDelegate::Init()+0x27`、`rbx = 0` で落ちている。デリゲートの `frame_transformer_` が null で、仮想呼び出し `mov (%rbx),%rax` がそれを参照解除している。経路は `DisposeRelay` -> `SetEncodedVideoFrameObserver(nullptr)` -> `RtpReceiverBase::SetFrameTransformer(nullptr)`。このマイルストーンでは `RtpReceiverBase::SetFrameTransformer()` は渡された値をそのままメディアチャネルへ渡し、固定リビジョン (bcc1cac) の `RtpVideoStreamReceiver2::SetDepacketizerToDecoderFrameTransformer()` は値を問わずデリゲートを作って `Init()` を呼ぶ。`Init()` はトランスフォーマーに sink コールバックを登録するので、null のトランスフォーマーは受け付けられない (アップストリームはのちに current master で null チェックを追加している)。
  - 共有を止める場合も OBS が配信を終える場合もリレーを終了させる (`DisposeRelay`) ため、両者は同じデタッチ経路を辿る。音声リレーがある場合は `SetEncodedAudioFrameObserver(nullptr)` も同じ経路。
  - 静的解析で分かった 2 つの欠陥 (破棄済みの ID が解決できてしまう / セッション終了処理が LiveKit の unpublish と競合する) は実在するが、この SIGSEGV の原因ではない。前者は db91f64、後者は f7cb91d で手をつけており、残る unpublish との競合 (破棄の並行性) は別の潜在問題として追い続ける。
  - 修正はラッパーのパッチ 01。フレームトランスフォーマーは一度インストールして以降は外さない。`EncodedFrameTransformer` はレシーバー自身のコールバック (映像は `RegisterTransformedFrameSinkCallback()`、音声は `RegisterTransformedFrameCallback()`) を保持し、オブザーバーが未設定のあいだはフレームをすべてそこから戻すので、フレームは破棄されずにデコーダへ戻る。オブザーバーの解除はポインタをクリアするだけ。
  - フォークにネイティブテストを追加した: `third_party/libwebrtc/tests/relay_detach_contract_test.cc` と `relay_detach_passthrough_test.cc`。stage A バンドルに対して `scripts/relay_detach_test.py` でビルド・実行する。擬似 `RtpReceiverInterface` 経由で `RTCRtpReceiverImpl` を駆動するので、ピア接続も音声デバイスも不要 (開発 VM には ALSA デバイスがなく、ピア接続工場は init で abort するため、実接続を使うテストはこの環境では組めない)。コントラクトテストは修正版で全 check 通過、修正前のパッチでは 3 check 失敗 (null をインストールする、トランスフォーマーが外れる) になることを確認した。オブザーバー解除後にフレームがレシーバーへ戻ることも修正版で全 check 通過。

## 8. リスク

| リスク | 対策 |
|---|---|
| livekit_client がトラックごとの H.264 / AV1 の指定やバックアップコーデックを許さない | `VideoPublishOptions.videoCodec` と `backupVideoCodec` の挙動を確認する |
| Element Call や Element X が、ネゴシエーションされたプロファイルや AV1 をデコードできない | エンドツーエンドのテストで確かめ、必要なら OBS で H.264 (baseline か main) を使うよう案内する |
| 音声のパススルーや E2EE の音声経路が想定と違う | ダミーと実機で音声リレーを確かめ、問題があれば音声だけ止めて映像を継続できるようにする |
| OBS が PLI を無視するため、あとから参加した視聴者が待たされる | 許容する。キーフレーム間隔 1〜2 秒を推奨する |
| アプリが OBS のビットレートを制御しないため、回線が混むとパケット損失になる | OBS 側で回線に合ったビットレートを設定するよう案内する |
| ポートの競合 | ポートを設定で変えられるようにし、分かりやすいエラーを出す |
| フォークの API や能力判定が取り込むコミットとずれる | コミット SHA で固定し、起動時にリレーの対応状況を確認する。対応外なら WHIP のタブを出さない |

## 9. スコープ外とあとの作業

- HEVC のパススルー。
- サイマルキャストのパススルー (OBS の rid レイヤー)。
- デコードや再エンコードによるフォールバック (AV1 非対応クライアント向けのトランスコードなど)。
- WHIP のトリクル ICE (`PATCH`) 対応。
- flutter-webrtc フォーク本体の実装 (別作業で完了済み。sardry では固定コミットの取り込みと検証だけを行う)。

## 10. 決定済みと未決事項

決定済み:

- 作業するフォークは `kozakura913/flutter-webrtc` (`whip-relay-poc`)。
- 既定のポートは 15944。
- サーバーは通話中で、WHIP タブを開いているかセッション・共有が生きている間動かす (セッション中は待受けを維持)。タブを離れる・ダイアログを閉じる・切断で、セッションが残っている場合はそのまま維持し、残っていなければ停止する。
- 映像のみの OBS 配信は許容する。音声のみの配信は映像を待機し、共有を開始しない。
- 取り込む flutter-webrtc のコミットは `db91f64b665fb8259ec94c5aa09700e9b4f70ce0` (`whip-relay-poc` 先端)、libwebrtc は `m150.7871.09-p6`。フォーク側を変えるたびにピンを追い、`pubspec.yaml` と `pubspec.lock` の SHA をそろえる。リレー解除のクラッシュ修正で `whip-relay-poc` の先端は `cafb427`、Linux アーティファクトは `m150.7871.09-p7` まで進んだ (どちらも公開済み)。ピンは現在 `b8277e7351f68604b2730e800869d4e8b295b9dc` となり、libwebrtc は `m150.7871.09-p8` です。p8 はパススルーエンコーダのビットレート制御を無効にします (`block_noise_plan.md` の F3)。

未決事項:

- 2 つ目のセッションの扱い (設計は 409 で拒否。PoC もこのままでよいか)。
- 共有を止めたときのコアダンプ: 原因は特定済みで、フォークのパッチ 01 で修正し、Sardry へ取り込み済み。`whip-relay-poc` の先端は `5fd5d2b` (修正 `2e8f2ac`、ネイティブテスト `cafb427`、`libwebrtc_version.ini` を `m150.7871.09-p7` へ更新) で、いずれもリモートへ push 済み。同じ変更がリモートに入ったので、リポジトリルートに置いてあった受け渡し用パッチファイルは削除した。`pubspec.yaml` / `pubspec.lock` のピンを `5fd5d2b` へ更新し、`flutter pub get` と `flutter build linux --debug` は成功。デバッグバンドルの `libwebrtc.so` は公開済み `m150.7871.09-p7` アーティファクト (sha256 `7b0e7f2e...`) とバイト単位で同一で、アプリはクラッシュ修正入りのビルドになった。残るは実機での再発確認 (OBS 配信 -> 共有停止 -> 通話切断、および OBS 側の配信終了)。
- リレーとピア接続の破棄が LiveKit の unpublish と競合する件。今回のクラッシュの主因ではないが、破棄の並行性は切り離して確かめる。

## 11. main とのコンフリクト解消で入れた変更 (2026-12-20)

main が画面共有まわりを大きく分割したため、WHIP 側をその構造に合わせて載せ直しました。

- main では、画面共有オプションのビルダーを `screen_share_options.dart` に、ピッカーを `screen_share_picker_controller.dart` / `screen_share_picker_state.dart` / `screen_share_picker_sections.dart` に、通話コントロールを `voice_channel_controls.dart` と `voice_stream_feedback.dart` に分割しています。WHIP 側の追加もそれらに合わせて移しました。
- WHIP タブを選択中かのフラグ (`whipTab`) は `screen_share_picker_state.dart` の freezed 状態に入れ、開閉は `screen_share_picker_controller.dart` が WHIP ランタイムへ伝えます。ピッカーコントローラは autoDispose なので、コントローラが破棄されるとき (ダイアログを閉じたとき) にここで WHIP タブも閉じます。
- 設定画面の WHIP 節は、ポート入力欄の `TextEditingController` を持つため、独立した ConsumerStatefulWidget (`_WhipSettingsSection`) にしました。
- WHIP の共有開始のフィードバック (`startWhipScreenShareWithFeedback`) と、共有中のセッション終了を伝える SnackBar は `voice_stream_feedback.dart` と `voice_channel_controls.dart` に入れました。
- main が画面共有のスライダー上限を 20000 kbps に上げたので、`kWhipPassthroughMaxBitrate` も 20000 kbps になりました。テストの期待値は定数参照にしています。
- flutter-webrtc の override は `kozakura913/flutter-webrtc` の `7127e775b291d4bc3b51b17aba7aa15c052c44a9` を維持しました。main が向けた `sardry-dev/flutter-webrtc` の `74d6b1403361d36a34da5f9d2e88a08baa351e00` は、このフォークの `whip-relay-poc` の基点と同じコミットで、`7127e77` はその子孫です (main 側の修正も含みます)。
- Dart パッケージ名が `matrix_voice` から `sardry` になったため、WHIP 用のテストの import も追従しました。

## 12. F3: パススルー配信のビットレート制御を無効化 (2026-12-20)

`m150.7871.09-p8` はパススルーエンコーダーのビットレート制御を無効化し、OBS の設定がストリームを制御するようにします。本アプリでは、実効的に無制限のセンチネル値として 30 Mbps、フレームレートの上限として 240 fps を使用しています。30 Mbps は libwebrtc の既定 2500 kbps を避けつつ、livekit_client が画面共有の `x-google-start-bitrate` に maxBitrate の 90% を書き込む副作用 (100 Mbps では 90,000 kbps) を抑える値です。

- パッチ 03 から、目標ビットレート 0 での全フレーム破棄と、1.5 倍超過が 30 フレーム続いたときのキーフレーム待ちを削除しました。
- ネイティブテスト `third_party/libwebrtc/tests/passthrough_rate_test.cc` を追加し、目標 0 と超過時に全フレームが転送されることを確認しています。
- `libwebrtc_version.ini` は `m150.7871.09-p8` (sha256 `3bac3069...`) を指します。Linux デバッグバンドルの `libwebrtc.so` は p8 アーカイブとバイト単位で一致します。

## 13. Windows x64 対応 (2026-12-27)

- Windows x64 対応は後から追加した。ピン留め済みの flutter-webrtc は `kozakura913/libwebrtc-wrapper` が `m150.7871.09-p18` で公開したパッチ適用済み Windows x64 アーカイブを使い、Windows x64 ではエンコード済みリレーを既定で有効にする。Windows arm64 は上流アーカイブを使い、リレーはスタブとしてビルドする。
- sardry 側は `whipInputSupportedProvider` の OS 判定を Linux / Windows に広げた。x64 / arm64 の判定はアプリでは持たず、ネイティブの `encodedRelayIsSupported` の結果で WHIP タブの表示可否を決める。
- Windows x64 の受け入れ確認は未実施。PR の Windows ビルドでピン留め済みアーカイブを取得し、`libwebrtc.dll` が同梱されることを確認したあと、OBS の H.264 / AV1 + Opus、E2EE、プレビュー、共有停止・再共有、OBS の配信終了を確認する。

### Windows の AV1 未送信フレーム (2026-12-27)

- Windows の AV1 のみ、共有は開始されるが全フレームが未送信のまま (0 fps)。
  H.264 は動作する。
- 根本原因: livekit_client は画面共有で常に L1T3 を要求する。Windows の
  libwebrtc アーカイブは libaom AV1 を含むため、Linux が依存する L1T3 → L1T1
  の自動補正 (`QueryCodecSupport` 経由) が実行されず、フォークの
  `PassthroughVideoEncoder::InitEncode` が L1T3 設定を拒否して送信側に
  エンコーダーが居ない状態になっていた。
- ラッパー側でモードを受け付けて L1T1 としてリレーするよう修正した
  (アーティファクト m150.7871.09-p19)。Linux の挙動は不変。sardry は
  flutter-webrtc `0acb084` (両アーカイブを p19 に再ピン) に更新済みで、
  手順は `obs_whip_win_av1_svc_patches/` に保存した。
- プレビュー有効時の切断は切り分け中。プレビュー無効では切断せず 0 fps のみ。
  p19 で送信が復活した後に改めて再現を確認する。

## 14. WHIP ピアが LiveKit の STUN/TURN を継承していた問題 (2026-12-29)

- flutter-webrtc の `FlutterWebRTCBase` は `configuration_` をメンバーとして持ち、
  ピア接続ごとに使い回していた。`iceServers: []` で WHIP ピアを作っても、先に
  作成した LiveKit のピア接続で解析された STUN/TURN が共有設定に残ったまま
  使われていた。
- フォーク側は設定をピア接続ごとに組み立て、解析のたびに初期化し、
  `CreateIceServers` の範囲外書き込みを直し、`urls` の複数エントリを個別の
  IceServer スロットへ展開するよう修正した (flutter-webrtc `19effbc`)。
- libwebrtc アーティファクトは m150.7871.09-p19 のまま。C++ のみの変更で
  アーティファクトの再ビルドは不要。sardry のピンを `19effbc` へ更新し、
  `flutter analyze` と `flutter test -j "$(nproc)"` (1547 件) を通した。
  Linux デバッグビルドでも p19 ヘッダーに対してプラグインが再ビルドされる。
