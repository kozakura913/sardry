# OBS WHIP 入力: パススルー配信のブロックノイズ対策計画

関連ドキュメント: `sardry_plan.md` (sardry アプリ)、`flutter_webrtc_fork_plan.md` (flutter_webrtc フォーク)、`libwebrtc_patch_plan.md` (パッチで運用する libwebrtc)

作業ブランチ: `feature/obs-whip-input` (フォークは `whip-relay-poc`)

## 1. 症状と判定

- OBS のビットレートが十分に高いにもかかわらず、WHIP 配信で視聴側にブロックノイズが出る。症状は次のキーフレームが到着するまで続く。
- 検証した構成は同一 LAN 上の 2 つの sardry とローカル SFU で、受信側の経路損失は小さい。したがってフレームの消失は自前のリレー (送信) 側で起きている。

症状の読み解き: OBS が作る GOP は組み直さない。リレー経路で 1 枚でも欠落すると、後続の P フレームが参照写真を失い、視聴側は次の IDR までブロックノイズを出す。OBS は PLI と FIR を無視するので、回復は OBS 側の GOP 境界待ちになる (`lib/features/voice/whip/whip_session.dart:297` の注記)。

リレー自身が作る破棄 (対応外コーデック、最初のキーフレーム前、ストリームパラメータ変更、`CreateEncoded` の失敗) は `ShouldWaitForKeyFrame` が処理するため、次のキーフレームまで転送が止まり、ノイズではなくフリーズとして現れる (`common/cpp/include/encoded_relay_policy.h:29-43`、`common/cpp/src/flutter_encoded_relay.cc:489-494,529-566`)。**本計画の対象は、キーフレーム待ちに入らずにフレームを喪失する経路**である。

現状、`VideoStreamEncoder` とエンコーダ内の破棄は検知できない。WHIP タブのカウンターはローカルソースへ渡す前にリレーが破棄した分だけを数えている (`WhipRelayStats.dropped`、`whip_models.dart:215`、`screen_share_whip_tab.dart:223-227`)。

参照したコード:

| 場所 | 内容 |
|---|---|
| `kozakura913/flutter-webrtc` `whip-relay-poc` @ `7127e77` (sardry のピン; 調査は `5fd5d2b` で実施) | リレーとプラグイン |
| libwebrtc `bcc1cac` (m150.7871.09、パッチ適用前のベース) | `video/video_stream_encoder.cc` などの送信側 |
| libwebrtc-wrapper @ `030d6cb` | `src/rtc_video_source_impl.cc:32-52` (`OnCapturedFrame` が注入時刻を付ける) |

## 2. 候補 (キーフレーム待ちに入らずに落とす経路)

| # | 経路 | 根拠 | 手がかり |
|---|---|---|---|
| C1 | 輻輳ウィンドウプッシュバックによる間引き | `video/video_stream_encoder.cc:1667-1676` (N 本に 1 本破棄)、条件は `:2457-2482`。既定は `rtc_base/experiments/rate_control_settings.cc:32-33` の `QueueSize:350,MinBitrate:30000,DropFrame:true`。判定元は `goog_cc_network_control.cc:594-628` | ローカル SFU は RTT が極小なので 6 Mbps CBR で in-flight がウィンドウを超えやすく、`cwnd_reduce_ratio` が 1% を超えたままになる。**GOP を無視して周期的に穴があく**。ビットレートが十分高いことと矛盾しない |
| C2 | タイムスタンプ重複による破棄 | リレーが OBS の RTP タイムスタンプを捨てている (`flutter_encoded_relay.cc:464` の `(void)rtp_timestamp;`)。`CreateEncoded` も時刻を持たず (patch 02)、wrapper が `TimeMicros()` を補うが、m150 の VSE は ntp が入っていないフレームの時刻を post_time (エンコーダキュー到着時刻) から作る。ms に丸めて厳密に新しくないと破棄し、送出の RTP タイムスタンプも `90 * ntp_ms` で作り直す (`video_stream_encoder.cc:1608-1653`、2026-12-20 確認) | エンコーダキューに同一 ms で 2 枚到着すると 2 枚目が失われる。ジッタバッファのフラッシュ時、つまり配信開始直後と乱れ後に多く発生する。送出 RTP がローカル時刻になるため音声 (patch 04 は OBS の RTP を運ぶ) と映像のクロックがずれる |
| C3 | エンコーダの一時停止と再開 | 割当 0 で停止し、kNative (エンコード済み) フレームは `pending_frame_` に保持できず破棄 (`video_stream_encoder.cc:2000-2016`)。再開時は `RequestRefreshFrame()` のみ (`:2540-2558`) | OBS が要求を無視するので、再開後の先頭フレームは穴あきのデルタフレームになる |
| C4 | パススルーエンコーダ内の独自ゲート | patch 03 `EncodePassthrough()` が `target_bitrate_bps_ == 0` で毎フレーム破棄 (キーフレーム待ちに入らないので再開時に穴)。`SetRates` は割当 0 のとき呼ばれない (`video_stream_encoder.cc:1818-1825`) ので `target_bitrate_bps_` は帯域推定のまま。1.5 倍 30 フレームの超過判定はキーフレームで再アームするが 1 GOP のフリーズを招く | これらの破棄はどこにもカウントされない。UI の破棄カウンターと実態がズレる |
| C5 | sardry から SFU への区間の実損失 (NACK / RTX の復旧範囲外) | 送信側の RTX 前提 | 検証環境では重みは小さいが、現場では候補として残す |

`frame_dropper_` は patch 03 の `has_trusted_rate_controller = true` で無効 (`video_stream_encoder.cc:2021-2035`)。ここは原因ではない (判定根拠として記録)。

## 3. ステージ 0: 損失を可視化する (ネイティブ再ビルド不要)

- デバッグビルドの libwebrtc ログを見る。
  - `Same/old NTP timestamp ( ... ) for incoming frame. Dropping.` → C2
  - `Video suspend state changed to: suspended` → C3
  - `Incoming frame dropped due to that the encoder is blocked.` → エンコードキュー詰まり
  - `PassthroughH264 key frame request #N` (patch 03) → 穴あきの発生頻度そのもの
- リレーが転送したフレーム数 (`stats.frames`) と LiveKit 送信側の `framesEncoded` / `framesSent` を比較する。差が `VideoStreamEncoder` とエンコーダ内部の損失。
- 視聴側の sardry で inbound の `nackCount`、`packetsRetransmitted`、`framesDropped` を確認し、ネットワーク損失が原因でないことを確かめる。
- OBS のキーフレーム間隔を 1 秒と 4 秒に切り、ノイズの継続時間が GOP に比例して変わることを測る (機構の確定)。

## 4. ステージ 1: フォークのプラグイン側だけの変更

- `flutter_webrtc_base.cc:67-86` は既に `InitializeWithFieldTrials` に渡すリストを組み立てている。`initialize(options:)` に追加の field trial を渡す口を足す。
- sardry は `main()` の先頭で `WebRTC-CongestionWindow/QueueSize:350,MinBitrate:30000,DropFrame:false/` を渡す。注意: `lib/src/native/utils.dart:27-35` の `invokeMethod` が最初の呼び出しで既定オプションによる初期化を済ませるため、LiveKit より先にアプリが `initialize` を呼ぶ必要がある (`initialized` フラグは Dart の静的状態、`utils.dart:39,91-97`)。
- これで C1 が原因かを測定できる。トレードオフは間引きが消えて pacer キューが伸び、遅延または実損失に置き換わる方向になること。

実装・公開済み (2026-12-20)。フォークは `initialize()` の options から生の trial 文字列の `fieldTrials` リストを読む (`whip-relay-poc` の `7127e77` として push 済み。sardry のピンもこれへ進めた)。sardry は `lib/features/voice/whip/whip_webrtc_init.dart` を追加し、`main()` で LiveKit より先に trial 文字列を渡す。テストはフォークの `test/unit/webrtc_initialize_field_trials_test.dart` と sardry の `test/voice/whip_webrtc_init_test.dart` (trial 文字列と LiveKit より先に initialize する順序を固定)。m150 のソースで機構を確認済み: 既定は `QueueSize:350,MinBitrate:30000,DropFrame:true` で、`RateControlSettings` は trial が空のときだけ既定値を使い、非空なら指定したキーだけを設定する。当初の `WebRTC-CongestionWindow/DropFrame:false/` だけでは `QueueSize` / `MinBitrate` が未指定 (nullopt) のままになり、`UseCongestionWindow()` と `UseCongestionWindowPushback()` が false になって輻輳ウィンドウのプッシュバック自体が無効になっていた。現在のアーティファクトの trial 文字列は `WebRTC-CongestionWindow/QueueSize:350,MinBitrate:30000,DropFrame:false/` に修正し、既定と同じ `QueueSize` / `MinBitrate` を明示して `DropFrame` だけを反転している (間引きは止まり、プッシュバックはビットレート側へ移る)。`DropFrame:false` にすると `GoogCcNetworkController` は `cwnd_reduce_ratio` を 0 と報告し、`VideoStreamEncoder` の `cwnd_frame_drop_interval_` は立たない。パススルーは `SetRates` でビットレートを下げられないため、混雑時は pacer キューが伸びる (遅延または実損失) 方向になる点を実測で確認する。残るはステージ 0 の実測 (間引きあり / なしの比較)。

## 5. ステージ 2: libwebrtc パッチ (F3 で p8、残りは p9 にまとめる)

- **F1 穴のあとのデルタフレームを転送しない**: 送信せずに return するすべての経路 (割当 0 ゲート、停止・再開を含む) でキーフレーム待ち状態を立てる。判定は `encoded_relay_policy.h` の隣に移し、libwebrtc なしで単体テストできるようにする。効果はブロックノイズがクリーンなフリーズに変わり、OBS の協力を必要としないこと。**F1 を先に適用する**。注 (2026-12-20、m150 のソース確認): この手段がカバーできるのはエンコーダ自身が送らなかった分だけ。`VideoStreamEncoder` の上流で失われるフレーム (C1・C2・C3) は `Encode()` に届かないので、エンコーダ側の待ち状態では見えない。C2 は F2 で消え、C1 はステージ 1 の対象で、C3 は実測まで GOP 依存のまま。F3 でパッチ 03 のビットレート由来のゲートと `drop_until_key_frame_` を削除したため、F1 は「送らなかった全経路で待ち状態を立てる」拡張として入れ直す。
- **F2 タイムスタンプを正す**: OBS フレームの RTP タイムスタンプを捨てるのをやめ、`CreateEncoded` とフレームへ引き継ぐ。公開の `RTCVideoFrame` API には時刻のアクセス口が無い (p7 バンドルの `include/rtc_video_frame.h` で確認済み) ので、patch 02 でシグネチャを拡張する。ms 単位で厳密に増加する ntp 時間を返し、増加しない場合は 1 ms ずらして VSE の重複チェックを発火させない。音声側 (patch 04) と同じ時計に揃える。重複破棄が解消し、OBS のメディアクロックが送出側に載るので音声と映像の同期にも効く。
- **F3 ゲートを無害化する**: 目標ビットレート 0 は不明として扱い、すべてのフレームを転送する。1.5 倍超過の独自判定とアプリ側の上限を削除し、OBS の設定でビットレートを決める。30 Mbps は libwebrtc の既定 2500 kbps を避けつつ、livekit_client が画面共有の `x-google-start-bitrate` に maxBitrate の 90% を書き込む副作用を抑えるためのセンチネル値 (100 Mbps では 90,000 kbps になっていた)。
- **F4 キーフレーム要求を実際に配線する**: `Encode()` がキーフレームを要求されたら、WHIP 側の `receiver->RequestKeyFrame()` に PLI / FIR として約 1 秒間隔で流し、統計にカウントする。エンコーダはファクトリで生成されるため、正しいリレーへ到達する口を設計する (トラック ID か SSRC をキーにしたレジストリ案)。**前提として OBS の WHIP 出力が PLI / FIR を効かせるかを実測**する。効けば回復が GOP 非依存になる。
- **F5 アーティファクトの更新**: F3 で p8 を公開する。残りのパッチは p9 にまとめ、libwebrtc のリリースを上げ、`libwebrtc_version.ini` と `pubspec.yaml` / `pubspec.lock` の SHA をそろえ、Linux デバッグバンドルを再ビルドして `libwebrtc.so` の sha256 を公開アーティファクトと照合する (クラッシュ修正投入時と同じ手順)。

## 6. ステージ 3: sardry 側

- WHIP タブの警告を内訳つきに拡張する (リレーが破棄した分 / 中継経路の推定 / 送出側の損失) に分け、`requestKeyFrame()` を呼ぶ回復ボタンを加える。
- `docs/design/obs_whip/sardry_plan.md` の手動のエンドツーエンドの確認項目に次を追加する。
  - ログに重複タイムスタンプによる破棄が出ない
  - 5 分間、リレーの転送フレーム数と `framesEncoded` の差が 0
  - ノイズの継続時間 = OBS の GOP 間隔
  - 間引きの有無の比較 (ステージ 1 の field trial)
- 推奨する OBS 設定 (キーフレーム 1 秒) の根拠を更新する。

## 7. テスト

- C++ 単体テスト (既存の `test/unit/cpp/` と cpp-unit-tests ジョブに追加): 穴のあとのデルタフレームは転送しない、目標ビットレート 0 では何も破棄しない、導出される ntp 時間 (ms) が厳密に増加する。
- リレー解除のコントラクトテスト (`third_party/libwebrtc/tests/relay_detach_*.cc`) と同じ流儀で GOP 連続性のテストを追加する: 偽のコールバックで `PassthroughVideoEncoder` を駆動し、転送されるフレームがキーフレームか、連続した範囲の継続であることを検証する。
- Dart: 統計モデル、タブの警告表示、`requestKeyFrame` の経路。
- ドキュメントと l10n 文言は翻訳サービスを経由して作る (英原文を先に用意し、記号は半角)。

## 8. タスクと完了条件

| # | 進捗 | タスク | 完了条件 |
|---|---|---|---|
| T0 | ほぼ完了 (11.1 節で根本確定。破棄理由の内訳のみネイティログ待ち) | ログと統計で破棄の層を分ける (ステージ 0) | 観察した 1 件について、どのレイヤーでフレームが失われたかを特定できる |
| T1 | 完了 (コード・pin とも push 済み、trial 文字列を修正済み) | フォークに field trial の口を足し、sardry が起動時に適用する | 間引きの有無でノイズを比較できる (ステージ 0 の実測は未実施) |
| T2 | 未着手 | F1 (穴のあとは転送しない) をパッチとリレーへ入れる | C++ のテストで穴のあとのデルタフレームが転送されないことを示せる |
| T3 | 未着手 | F2 (RTP / ntp タイムスタンプ) を patch 02 とリレーへ入れる | ログに重複破棄が出ず、転送フレーム数と `framesEncoded` の差が 0 で保てる |
| T4 | F3 完了、F4 未着手 | F3 (ゲート無害化) と F4 (キーフレーム要求の実配線) | 要求が OBS に届き応答が統計に出る。応答しない場合は制限として文書に書く |
| T5 | 未着手 | F5 で p8 へ更新し、ピンとライブラリをそろえる | 実機でノイズがフリーズへ変わったことを確認できる |
| T6 | 未着手 | sardry 側の表示と確認項目、l10n、文書 | UI テストが通る。S5 の確認項目に新しいチェックが入る |
| T7 | 未着手 | フォーク修正: `wait_for_keyframe` を PLI / FIR では発動させない (入力の穴とエンコードエラーのみ)。11.3 節。手順は `fork_keyframe_wait_plan.md` | p14 で PLI 嵐中でも送信率が GOP 非依存に戻る。視聴側の穴が実回線損失のみになる |

F3 (2026-12-20): パッチ 03 から目標ビットレート 0 と 1.5 倍超過のゲートを削除し、ネイティブテスト `third_party/libwebrtc/tests/passthrough_rate_test.cc` を追加しました。`m150.7871.09-p8` として公開し、sardry のピンを `b8277e7` へ更新しました。Linux デバッグバンドルの `libwebrtc.so` は p8 アーカイブと一致しています。

## 9. リスク

| リスク | 対策 |
|---|---|
| 間引きを止めると圧力が pacer キューに移動するだけ | F1 を先に適用する。キュー増加は遅延と実損失に化けるので、実測して決める |
| F1 で短いフリーズが目立つ | OBS の GOP が長いと停止も長くなる。推奨設定のキーフレーム 1 秒は必須のまま |
| OBS が PLI / FIR を無視する (2026-12-23 実測で確定: ボタン押下でも追加キーフレーム 0) | F4 は実測で可否を確定し、無視されるなら回復時間は GOP 依存だと文書に書く |
| patch 02 のシグネチャ変更でプラグインと libwebrtc の組み合わせがずれる | ピンと `libwebrtc_version.ini` を同時更新し、`libwebrtc.so` の sha256 を照合する |
| field trial はプロセスグローバルで最初のピア接続前に決まる | `initialize` の呼び出し順をテストで固める (LiveKit より先) |

## 10. 未決事項

- C1 を止めるのか、C1 が起きても穴あきにならない形 (F1) で受け止めるのかの最終判断 (T0 の実測で決める)。
- F4 のリレー到達口: トラック ID キーのレジストリか、エンコーダ生成時にコールバックを渡す形にするか。
- 破棄の内訳を統計としてどこまで細かくするか (リレー / VSE 推定 / 送出側損失)。
- 2 つ目のセッション扱いなど既存の未決事項は `sardry_plan.md` の 10 節のまま。

## 11. ステージ 0 の実測 (2026-12-23)

OBS AV1 (キーフレーム間隔 約 1.5 秒)、2 秒周期の統計増分:

```text
relay(+178, key+2, dropped+0) send(+0, pli+0, fir+0, nack+0, retx+0, gap=単調増加)
```

観察:

1. 送信が完全凍結。`framesSent` は 1 フレームも進まず、リレーは受信を続けている (キーフレームも届いている)。
2. PLI / FIR / NACK の増分がすべて 0。視聴側 (LiveKit SFU 経由) からキーフレーム要求も再送要求も返っていない。PLI カスケード単体 (候補 A) ではこの状態を説明できない: キーフレームが VSE に届き続けているなら、カスケードは解けて送信が再開するはず。
3. H264 でも未送信フレームが増えて映像が止まることがある。破棄の仕組み (候補 B: VSE のエンコード前破棄・停止) はコーデック非依存なので矛盾しない。H264 は OBS が PLI / FIR に応答してキーフレームを出すため回復するが、AV1 は回復が観察されない。
4. 「完全凍結 + フィードバックゼロ」は、パケータより上流で全フレームが黙って捨てられているか、送信ストリーム自体が非アクティブ (mute / 再ネゴシエート) かを示す。

追加した計測:

- `packetsSent` / `bytesSent`: フレームが凍ったままパケットが動けば破棄はペーサより上流 (VSE / エンコーダ)。両方凍るなら送信ストリームが停止中。
- `ssrc`: 切り替わっていれば publish PC の再ネゴシエーション (再接続) があった証拠。
- `active`: false なら LiveKit 側がトラックを disable / mute している。
- ネイティブログ (`SARDRY_WEBRTC_LOG=info`): `VideoStreamEncoder` の破棄行とパススルーのキーフレーム待機行を確認する。

判断 (暫定): 候補 A (PLI カスケード) は増幅要因へ格下げ。主容疑は候補 B (VSE のエンコード前破棄・エンコーダ停止・ビットレート押し戻し) か送信ストリームの停止。ネイティブログで切り分ける。

## 11.1 修正後の実測 (2026-12-23、ssrc 修正後)

目標ビットレート 2.3 Mbps。sardry は WHIP の publish 上限を 30 Mbps
(`kWhipPassthroughMaxBitrate`) で LiveKit に渡しているので、2.3 Mbps は
LiveKit 上限ではなく SFU 向けの transport-wide 帯域推定 (BWE) である。

- 送信バイトは割り当てに追従: 2 秒あたり 1.8〜2.8 Mbps で目標 2.3 Mbps と一致。
  送信フレーム数が揺れる (25〜90/2 秒) のはフレームサイズ差。
- `DropDueToSize` はこの構成では発火しない: 既定の解像度リミットは
  サイマルキャスト多レイヤーのときだけ適用
  (`video_stream_encoder.cc` の `GetEncoderInfoWithBitrateLimitUpdate`、
  `simulcast_layers.size() <= 1` で早期 return)、フォールバックのしきいは
  割り当て 500 kbps 以下のみ。2.3 Mbps では false。
- よって破棄はレート / キュー起因: バイトレート = 割り当てに収める形で
  絞られている (cwnd 押し戻しのビットレートモード、ペーサキュー、
  `TransportOverheadMediaRateLimiter` のいずれか)。正確な内訳は
  `video_send_stream.cc` の "Number of frames: captured ..., dropped ..." 行が
  理由別に出す (`SARDRY_WEBRTC_LOG=info` で拾える)。
- 視聴側: PLI +3〜4/2 秒 (穴でデコーダが飢えている)。NACK 0・再送 0
  (このストリームは RTX 未使用)。active=true・SSRC 変更なし。

根本: OBS の出力 (1080p 約 90fps、キーフレーム約 1.1 秒間隔) が
LiveKit SFU までの上り (~2.3 Mbps) を超えており、割り当てに収めるため
フレームの約半分が意図的に破棄される形。AV1 は穴より後のデルタを
復旧できないため、視聴者にはキーフレーム付近の更新だけ見える。
H264 もビットレート超過時は同じ仕組みで同じ症状 (以前の実測と整合)。

対策の順序:

1. OBS を上りに合わせる: 映像ビットレートを推定値の 8 割 (~2 Mbps)、
   FPS を下げる (90fps は無益)。gap と PLI が 0 になれば完了。
2. BWE 自体が AV1 キーフレームのバースト (hugeFramesSent ≈ キーフレーム数)
   で押し下げられている可能性。GOP を伸ばす / キーフレームを小さくすると
   推定が戻るかもしれない。
3. ステージ 1: PLI → wait_for_keyframe のカスケードは増幅器のまま
   (PLI が送り続けられるため)。F1 (穴のあとは転送しない) と穴検出ベースの
   待機は有効。`resolution_bitrate_limits` で DropDueToSize を止める work は
   このビットレートでは発火しないため優先度下げ。

## 11.2 H264 と AV1 の比較 (2026-12-23)

OBS は両コーデック 6 Mbps で送出。H264: 目標ビットレート約 14 Mbps まで
上がり、gap は 9746 中 882 (9%)、PLI 累積 18、NACK 6 / 再送 8 (RTX 動作)。
AV1: 目標 2.3 Mbps、PLI +3〜4/2 秒、NACK 0 / 再送 0、gap +60〜130/2 秒。

回線が問題ではない: 同じ回線で H264 の推定は 14 Mbps に達する。AV1 の
巨大キーフレーム (100KB 級を秒に 1 発、hugeFramesSent ≈ キーフレーム数)
で未 ACK データが輻輳ウィンドウのデータウィンドウを超え、プッシュバック
係数 (0.9 / 0.95 のラチェット、`congestion_window_pushback_controller.cc`)
が割り当てを引き下げ続けている形。

破棄の検算は wait_for_keyframe カスケードと一致: PLI 約 0.5 秒ごと、
OBS の GOP 約 1.1 秒なので、2 秒あたり送れる区間は合計 0.3〜0.7 秒。
send +25〜90 フレーム・1.8〜2.8 Mbps (OBS 6 Mbps × 時間占比) に収まる。
パケータより上流の破棄はパススルーエンコーダの待ち (DropDueToSize と
cwnd フレーム間引きは発火しないことを確認済み)。

実験 1: CongestionWindow trial の MinBitrate を 30 Mbps (publish 上限) へ
引き上げた。下限が常に推定より上になるのでプッシュバックの係数が実質
無効 (m150 コードで確認: 調整値 < 下限のとき元の推定へ従う)。目標
ビットレートが戻ればプッシュバックが絞っていた、2.3 Mbps のままなら
TWCC の遅延推定自体が壊れている。

実験 2: 統計画面を見ながらキーフレーム要求ボタンを押す。リレーの
キーフレームが即 +N なら OBS は PLI / FIR に応答する。何も来なければ
回復時間は GOP 依存 (カスケードは自己修復できない)。

未解決: AV1 で NACK / 再送が 0、H264 で 6 / 8 の非対称 (このストリームで
RTX が使われていない?) が次の手がかり。

## 11.3 MinBitrate 実験後: 自己維持カスケード (2026-12-23)

目標ビットレートは回復 (開始時は約 2 Mbps、経過で 9.1 Mbps。OBS は CBR)。
それでも送信 16203 / 受信 37891 (43%)、未送信 21688。

- 受信キーフレーム 427 = 37891 / 89 と自然 GOP (1.0 秒) とぴったり一致。
  PLI は 565 (約 1.4 個/秒) も届いているのに追加キーフレームはゼロ。
  F4 配線後も OBS がキーフレームを増やさない = OBS は PLI / FIR に応答
  しない (または F4 の送信経路が死んでいる。ボタン実測で判別できる)。
- 定常状態の検算: GOP (1.0 秒) ごとに最初の SFU PLI (約 1.4 個/秒) で
  エンコーダ待ちが発動し、解錠は次の自然キーフレームのみ。送れる窓は
  GOP あたり約 0.3〜0.5 秒 → 送信率 43%・32fps で実測と一致。
- 回線が綺麗でもループは自己維持する: 待ち破棄が視聴側に見える穴を
  作る → SFU / 視聴者が PLI → また待ちが発動。回線損失は小さい
  (NACK 9・再送 15) ので、穴のほぼすべては待ちによるローカル生成。

修正: フォークパッチで `wait_for_keyframe` を PLI / FIR (VSE のキーフレーム
要求) では発動させない。実入力の穴 (リレーの RTP / NTP ギャップ) と
エンコードエラーでのみ発動させ、p14 でビルドする。

再ビルドなしの暫定緩和: OBS のキーフレーム間隔を 0.5 秒に短縮すると
待ちの解錠が 2 倍の頻度になり、視聴側の更新間隔は半分の 0.5 秒になる。
キーフレームバーストが 2 倍になるので BWE 推定の値も見る。
→ 2026-12-23 実測でこの緩和は不可 (OBS WHIP のキーフレーム間隔は 1 秒が
最短)。同じ実測でキーフレーム要求ボタン押下でも追加キーフレームは 0。
OBS は PLI / FIR に応答しない確定。修正はフォーク側のみ
(`fork_keyframe_wait_plan.md`)。
