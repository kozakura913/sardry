# ボイスチャットメンバーシップの状態フラグ

ボイスチャット（LiveKit SFU）に参加していないクライアントでも、通話参加者のマイクミュート・スピーカーミュート・ライブ配信状態を表示できるようにするため、通話メンバーシップイベントのトップレベルに bool フラグを載せています。

## 対象イベント

- `org.matrix.msc3401.call.member`（state event）
- `m.rtc.member`（将来の sticky event 形式）

既存の通話メンバーシップイベントにフラットに追加するため、`expires` / `created_ts` による自動失効、delayed leave、タイムラインの入退室判定とそのまま組み合わせられます。

## フィールド

| 状態 | JSON キー | 送信する値 | 互換性 |
|---|---|---|---|
| ライブ配信中（画面共有 **または** カメラ配信） | `org.sable.screen_sharing` | `true` のみ | Sable 互換 |
| スピーカーミュート（deafened） | `org.sable.deafened` | `true` のみ | Sable 互換 |
| マイクミュート（`selfMuted \|\| deafened`） | `com.tomadoi.app.sardry.muted` | `true` のみ | Sardry 独自 |

- `false` のキーは送信しません（Sable の規約に合わせています）。
- 送信するのは bool フラグのみです。画面タイトルや映像メタデータなどの情報は含めません。
- `org.matrix.msc3401.call.member` は E2EE ルームでも平文の state event として扱われます。

## 受信・表示

- `RtcCallMembership` の `isMuted` / `isDeafened` / `isStreaming` として読み取ります。
- ボイスチャット未参加のルームでは、メンバーシップの値をそのままサイドバーとボイスチャンネル画面へ反映します。
- ボイスチャット参加中は次の優先順位で反映します。
  - マイクミュート・ライブ配信: LiveKit の実トラック状態を優先。
  - スピーカーミュート: LiveKit 属性（`sardry.deafened`）またはメンバーシップの `isDeafened` のいずれかが `true` ならミュートとして扱います。
  - LiveKit 上にまだ見えていない参加者はメンバーシップの値にフォールバックします。

## 送信

`RtcMembershipManager.updateVoiceFlags` で送信します。

- 500ms のデバウンスで連続した切り替えをまとめます。
- 前回送信した値と同じ場合は送信しません。
- 送信時は `created_ts` と `expires` を維持するため、タイムラインの入退室ログには重複表示されません。
- MSC4140 の delayed events を使用している場合は、送信後に `restartDelayedEvent` を再実行します。
- フラグ更新の送信に失敗しても通話は切断せず、警告ログのみを出力します。
- `leave()` / `dispose()` / 失敗時はデバウンスタイマーと進行中の送信をキャンセルします。
