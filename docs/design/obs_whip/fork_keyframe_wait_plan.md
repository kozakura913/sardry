# キーフレーム待ちの発動条件再設計 作業計画 (フォーク側, T7)

作成日: 2026-12-23。前提データは `block_noise_plan.md` 11.3 節。

## 1. 目的

視聴側のキーフレーム要求 (PLI / FIR) で `PassthroughVideoEncoder::wait_for_keyframe_`
を発動させない。発動はこのパイプラインに実在する穴のみに限定し、
11.3 節の自己維持カスケードを構造的に終わらせる。

## 2. 実測で確定した前提 (2026-12-23)

- キーフレーム要求ボタンを押してもリレーのキーフレームは増えない
  (キーフレーム 427 = 自然 GOP 37891/89 と完全一致)。F4 の送信経路は
  ボタンと同じなので、OBS 側が PLI / FIR に応答していない確定証拠。
- 定常状態: PLI 約 1.4 個/秒で発動し、解錠は次の自然キーフレームのみ。
  送信率は 43% (1 秒 GOP のうち送れる窓 0.3〜0.5 秒) で安定。
  回線損失は極小 (NACK 9・再送 15) で、穴のほぼ全部がローカル生成。
- OBS WHIP のキーフレーム間隔は 1 秒が最短。GOP を短くする暫定緩和は
  使えない (ユーザー環境で確認済み)。

## 3. 現在の発動条件 (p13 の patch 03)

`EncodePassthrough`: `key_frame_requested` (Encode の `frame_types` に
`kVideoFrameKey` がある) か `ntp_gap` (`ntp_time_ms` の飛躍 > 500 ms) で
発動。ほかに `InitEncode` 直後の初回待機と、`OnEncodedImage` がエラーを
返したときの発動。発動中は F4 が WHIP 受信側 (OBS) へ `RequestKeyFrame()`
を 1 回呼ぶ。

## 4. `frame_types=KEY` を作る経路 (m150 調査済み)

- パブリッシャー PC の PLI / FIR:
  `Call::DeliverRtcp` → `EncoderRtcpFeedback::OnReceivedIntraFrameRequest`
  (`video/encoder_rtcp_feedback.cc`、300 ms に 1 回のレート制限) →
  `VideoStreamEncoder::SendKeyFrame` → `next_frame_types_` →
  `encoder_->Encode(..., &next_frame_types_)`。**除去対象の嵐の経路**。
- `setParameters` の `request_key_frame` (pc 層) も同経路。LiveKit は
  現在設定していない。
- NACK 枯渇のキーフレーム要求 (`modules/video_coding/nack_requester.cc:245`)
  は受信側の機構 (リモート = OBS へ PLI を送る) で、このエンコーダには
  到達しない。
- VSE 内部要求 (エンコーダ再構成、一時停止からの再開) も同じ
  `frame_types` に集約される。パススルーではどれもう穴を作らないため
  発動させてはいけない。

## 5. 新しい発動条件

| 条件 | 発動 | 備考 |
|---|---|---|
| `InitEncode` 直後の初回待機 | する (維持) | 初回キーフレーム待ち |
| `key_frame_requested` (frame_types=KEY) | **しない (削除)** | 値は読むだけ |
| `ntp_gap` > 500 ms | する (維持) | VSE の停止・破棄のプロキシ |
| `rtp_gap` (新規) | する | 入力 RTP タイムスタンプが直前フレーム間隔の 2 倍超 (かつ 90 kHz で 10 ms = 900 ticks 超) で飛ぶ。patch 05 のペーシング後なので RTP ギャップは上流穴の直接証拠。OBS のフレーム間隔はほぼ一定なので単純 2 倍ルールで十分。係数は定数にして実測後に調整 |
| `OnEncodedImage` エラー | する (維持) | 送信されなかったフレームの実証 |

F4 はそのまま (発動 1 回につき OBS へキーフレーム要求 1 回)。新しい条件で
は実穴のときだけ発火し、将来 OBS が PLI に応答するようなら凍結長が
自動的に縮む。

## 6. コード変更 (flutter-webrtc repo, `whip-relay-poc`)

- `third_party/libwebrtc/patches/03-passthrough-video-encoder.patch`:
  `EncodePassthrough` を 5 節どおり改修。`last_rtp_ts_` と直前差分の
  追跡を追加。待機ログ ("waiting for a key frame before forwarding") は維持。
- `third_party/libwebrtc/tests/passthrough_rate_test.cc` に追加:
  1. 入力ギャップなしで `frame_types` KEY だけ → デルタを止めてはいけない
  2. RTP ts ギャップ → 発動、次のキーフレームまでデルタ破棄、
     OBS への要求は正確に 1 回
  3. `ntp_gap` > 500 ms → 発動
  4. `OnEncodedImage` エラー → 発動
  5. キーフレーム到達で解錠
  6. 初回待機 (`InitEncode`) は従来どおり
- patch 01 / 02 / 04 / 05 / 06 は変更なしで共存する。

## 7. ビルドとリリース

1. `whip-relay-poc` で wrapper patch 03 の改修をコミットし、
   wrapper のネイティブテストが通ることを確認。
2. stage B で libwebrtc をビルドし、artifact タグ `m150.7871.09-p14`
   を発行 (p13 は上書きしない)。
3. `third_party/libwebrtc/VERSIONS` の `artifact_tag` を更新。
4. sardry 追従: `libwebrtc_version.ini` (binary_version_linux /
   sha256_linux) と `pubspec.yaml` / `pubspec.lock` のピン更新、
   `libwebrtc.so` の sha256 照合。
5. `patches/` ディレクトリの再エクスポート (03 の更新か 07 追加、
   SHA256SUMS 更新)。

## 8. sardry 側の受け入れ条件

- 統計カード: 未送信フレームが収束 (< 2%)、配信 FPS が OBS FPS に近づく。
- delta ログ: `send(+)` ≈ `relay(+)`。PLI 増分はほぼ 0 へ。
  残る PLI は実回線損失で、調査は AV1 RTX の非対称 (NACK 0) へ移る。
- ネイティログ: `waiting for a key frame before forwarding` は開始時・
  エラー・まれな入力穴でのみ出る。

## 9. リスク

- チェーンを失った視聴者は破棄されるデルタを受け取り続ける
  (実回線損失 1 回につき最大 GOP 1 ぶんの帯域浪費)。フリーズループより
  マシな有限コスト。問題になるなら時間制限付きゲートを将来再検討。
- ローカル破棄が消えるので、回線が厳しい環境では破棄の代わりに
  ペーサ滞留 (遅延) が出る。MinBitrate 下限実験 (30 Mbps) は実測完了まで
  維持する。
- 将来 OBS が PLI に応答するバージョンなら F4 経由で凍結長が自動短縮。

## 10. 範囲外 (別作業)

- AV1 の RTX / NACK 非対称 (NACK 0・再送 0 の回と 15 の回がある)。
- LiveKit SFU の PLI 中継挙動 (300 ms レート制限の体感確認)。
- MinBitrate 下限 30 Mbps の本番採用判断。
