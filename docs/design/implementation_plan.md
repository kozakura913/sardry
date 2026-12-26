# Discord風 Matrix クライアント 実装計画（音声・チャット / Linux・Android・Windows）

## 目的

Discord の UI/UX をベースにした Matrix クライアントをこのリポジトリに新規作成する。

- **チャット**: スペース / サブスペース / ルームを Matrix の用語のまま表示する Discord 風レイアウト。DM、返信・編集・削除・リアクション、添付ファイル、スレッド、E2EE に対応する
- **音声**: MatrixRTC（MSC4143）＋ LiveKit SFU。**Element Call / Element X / Element Web と相互通話できる**ようにする。ボイスルームの参加者は、自分が参加していなくてもサイドバーに常に表示する（Discord と同じ）
- **ビデオ配信・画面共有は今回は対象外**（将来の追加を見越して、構造上は拡張できるようにしておく）
- 対象プラットフォーム: Linux / Android / Windows（iOS は対象外）
- ホームサーバー: matrix.org などの公開サーバー

### 確定した前提（ヒアリング結果）

| 項目 | 決定 |
|---|---|
| 技術スタック | Flutter ＋ matrix Dart SDK（famedly）＋ livekit_client |
| 音声方式 | MatrixRTC ＋ LiveKit（Element Call 互換） |
| サーバー | matrix.org 等の公開サーバー |
| MVP 機能 | E2EE、スペース/ルーム表示、DM、返信・編集・削除・リアクション、添付、スレッド、デスクトップ通知・トレイ常駐、音声設定（PTT・入力感度・ノイズ抑制） |
| MVP 対象外 | タイピング/既読表示、Android プッシュ通知（UnifiedPush/FCM） |
| CI | GitHub Actions（cam-relay と同じ構成） |

---

## 調査結果（計画に影響する重要事項）

1. **matrix.org は MatrixRTC 用 LiveKit を提供済み**
   `/.well-known/matrix/client` に `org.matrix.msc4143.rtc_foci: [{type: livekit, livekit_service_url: https://livekit-jwt.call.matrix.org}]` が載っており、`GET /_matrix/client/v1/rtc/transports` も 401（認証が必要＝エンドポイントは存在する）を返す。`org.matrix.msc4143.stable: true` なので、**自前の SFU は不要**。
2. **matrix.org は delayed events（MSC4140）と sticky events（MSC4354）が無効**
   `/versions` を見ると `msc4140: false` / `msc4354: false`。そのため、**従来方式（state event `org.matrix.msc3401.call.member`）**でメンバーシップを管理する必要がある。クラッシュしたクライアントのメンバーシップは「幽霊参加者」として残るため、`expires` を短くして定期的に更新することで対策する（後述）。
3. **famedly の matrix Dart SDK の通話実装は Element Call と互換性がない**
   SDK はメンバーシップに `com.famedly.call.member` を使っているが、Element Call は `org.matrix.msc3401.call.member`（従来方式）または `m.rtc.member`（新方式）を使う。**そのため MatrixRTC 層は SDK の VoIP モジュールを使わずに自前で実装する**。matrix-js-sdk（Apache-2.0）の `src/matrixrtc/` をリファレンスとして Dart に移植する。
4. **LiveKit の JWT 取得エンドポイントが移行期にある**
   lk-jwt-service は `/get_token`（新、MSC4195）と `/sfu/get`（旧）の両方を提供しており、さらにホームサーバーの `/_matrix/client/v1/rtc/livekit/get_token` も存在する。新しい方から順に試し、失敗したら古い方に切り替える。
5. **認証**: matrix.org は `m.login.password` / `m.login.sso` に加えて、OAuth 2.0（MAS、`/v1/auth_metadata`）にも対応している。SDK には MSC2964（OIDC ログインフロー）と MSC2966（動的クライアント登録）の拡張がある。
6. **ライセンス**: matrix Dart SDK は **AGPL-3.0**。

---

## ユーザー確認事項

> [!IMPORTANT]
> **ライセンス**: matrix Dart SDK が AGPL-3.0 のため、本クライアントも **AGPL-3.0**（またはそれと互換のライセンス）で配布する必要があります。個人利用だけなら問題ありませんが、配布する場合はソース公開の義務が生じます。

> [!IMPORTANT]
> **ビルド環境の導入**: この環境（Debian 13）には Flutter と Rust がインストールされていません。以下をインストールしてよいか確認させてください。
> - Flutter SDK（stable）→ `~/sdk/flutter`
> - Rust（rustup）。E2EE ライブラリ `flutter_vodozemac` のビルドに必須
> - apt パッケージ: `clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libayatana-appindicator3-dev libnotify-dev libpulse-dev xvfb`
> - Android SDK（cmdline-tools）→ `~/sdk/android`。Android のローカルビルド用で、CI だけで済ませる場合は不要
>
> Windows 版のビルドは Windows ランナー（GitHub Actions の `windows-latest`）で行います。

> [!WARNING]
> **Element Call との通話時のメディア E2EE 互換性が最大の技術リスクです。** 暗号化ルームでは、Element Call は参加者ごとの鍵（to-device の `io.element.call.encryption_keys`）で LiveKit のフレームを暗号化します。鍵導出（HKDF/ラチェットの salt・ウィンドウサイズ）を Flutter 版 livekit_client の `BaseKeyProvider` で再現する必要があります。対策として、**平文ルームでの通話を先に完成させ（Phase 4a）、そのあと E2EE メディアに対応します（Phase 4b）**。互換性は Element Web（app.element.io）との実際の通話で検証します。

> [!WARNING]
> **プラットフォームごとの制限**
> - **グローバル PTT ホットキー**: Windows と Linux/X11 では対応します。**Linux/Wayland** では、アプリにフォーカスがあるときだけ動作します（Wayland にはグローバルホットキーの標準的な手段がないため）。将来は XDG GlobalShortcuts portal への対応を検討します。
> - **Android の通知**: プッシュ通知は MVP 対象外のため、アプリが起動している間（通話中はフォアグラウンドサービスで維持）だけ通知します。
> - **幽霊参加者**: matrix.org は delayed events に対応していないため、アプリが異常終了すると、`expires`（予定: 10 分）が切れるまで他のユーザーの画面に参加者として残ります。

## 未決事項

> [!IMPORTANT]
> 1. **アプリ名とパッケージ ID**: 仮に表示名「Matrix Voice」（仮）、Dart パッケージ名 `matrix_voice`、Android の applicationId `dev.ast.matrixvoice` とします。希望があれば教えてください。
> 2. **GitHub リポジトリ**: このリポジトリで `git init` します。リモート（GitHub リポジトリの URL）は決まっていますか？ CI のワークフローは作成しますが、push はリモートの指定があった場合だけ行います。
> 3. **ボイスルームの作成方法**: Element の「ビデオルーム」と同じルームタイプ `org.matrix.msc3417.call` で作成する案です。こうすると Element 側でも通話ルームとして表示されます。通常のテキストルームで通話している場合も、「通話中」として参加者を表示します。この方針でよいですか？

---

## アーキテクチャ

```mermaid
flowchart TD
    subgraph UI["UI層（Flutter / Discord風）"]
        Rail["SpaceRail<br/>スペース一覧 + 自分のアイコン"]
        Side["RoomSidebar<br/>カテゴリ/ルーム/ボイス参加者"]
        Chat["ChatView<br/>タイムライン/コンポーザ/スレッド"]
        Voice["VoiceRoomView<br/>参加者タイル"]
        Panel["VoiceStatusBar<br/>接続状態/PTT/ミュート/切断"]
    end
    subgraph State["状態層（Riverpod）"]
        CM["ClientManager"]
        ST["SpaceTreeProvider"]
        VC["VoiceController"]
        AS["AudioSettings<br/>音声設定"]
        BS["BroadcastSettings<br/>配信設定"]
    end
    subgraph Core["コア"]
        SDK["matrix Dart SDK<br/>sync / E2EE(vodozemac) / DB(sqlite)"]
        RTC["MatrixRTC層（自前実装）<br/>Membership / Transport / KeyTransport"]
        LK["livekit_client<br/>WebRTC音声 / FrameCryptor"]
    end
    subgraph Platform["プラットフォーム統合"]
        Tray["tray_manager / window_manager"]
        Notif["flutter_local_notifications"]
        FGS["Android Foreground Service"]
        HK["hotkey_manager (PTT)"]
    end
    UI --> State
    CM --> SDK
    ST --> SDK
    VC --> RTC
    VC --> LK
    RTC --> SDK
    State --> Platform
    SDK <--> HS[("matrix.org")]
    RTC -->|"OpenID → JWT"| JWT[("livekit-jwt.call.matrix.org")]
    LK <-->|"WebRTC"| SFU[("LiveKit SFU")]
```

### Matrix の概念と表示

| Matrix | 表示 | 備考 |
|---|---|---|
| スペース（`m.space`） | スペース | 左端のスペースレールに表示。どのスペースにも属さないルームは「ホーム」に表示 |
| サブスペース | カテゴリ | 子スペースを1階層だけ展開してカテゴリとして表示 |
| 通常ルーム | テキストルーム | `m.space.child` の `order` で並べ、なければ名前順 |
| `type: org.matrix.msc3417.call` のルーム | ボイスルーム | 通話メンバーシップを持つ参加者を、ルームの下にアバター付きで表示 |
| `m.direct` に登録されたルーム | DM | ホーム画面に一覧表示。DM 内でも通話を開始できる |
| `m.thread` リレーション | スレッド | 右側のパネルにスレッドを表示 |

---

## 音声（MatrixRTC）の詳細設計

### 参加シーケンス

```mermaid
sequenceDiagram
    participant U as ユーザー
    participant VC as VoiceController
    participant HS as Homeserver
    participant JWT as lk-jwt-service
    participant SFU as LiveKit SFU
    U->>VC: ボイスルームをクリック
    VC->>HS: GET /_matrix/client/v1/rtc/transports
    alt 未対応
        VC->>HS: GET /.well-known/matrix/client (rtc_foci)
    end
    VC->>HS: POST /user/{me}/openid/request_token
    VC->>JWT: POST /get_token（失敗時 /sfu/get）
    JWT-->>VC: { url, jwt }
    VC->>SFU: Room.connect(url, jwt, e2ee?)
    VC->>HS: PUT state org.matrix.msc3401.call.member（自分のメンバーシップ）
    VC->>HS: to-device io.element.call.encryption_keys（暗号化ルームのみ）
    loop expires の 80% 経過ごと
        VC->>HS: メンバーシップを更新（expires を延長）
    end
    U->>VC: 切断
    VC->>HS: PUT state {}（空のcontent＝退出）
    VC->>SFU: disconnect
```

### 送信するメンバーシップイベント（Element Call の従来方式と互換）

```json5
// type: org.matrix.msc3401.call.member
// state_key: "_@alice:matrix.org_ABCDEF_m.call"
//   （読み取り時は state_key の書式に依存せず、content の内容で判定する）
{
  "application": "m.call",
  "call_id": "",                 // ルーム全体の通話
  "scope": "m.room",
  "device_id": "ABCDEF",
  "created_ts": 1765300000000,
  "expires": 600000,             // delayed events がない場合は10分にして定期更新する
  "focus_active": { "type": "livekit", "focus_selection": "multi_sfu" },
  "foci_preferred": [{
    "type": "livekit",
    "livekit_service_url": "https://livekit-jwt.call.matrix.org",
    "livekit_alias": "!roomid:matrix.org"
  }],
  "m.call.intent": "audio"
}
```

- サーバーが `org.matrix.msc4140` に対応している場合は、delayed leave イベントで退出を予約し、異常終了時も自動で退出させる（自前サーバーに移行したときのための将来対応）
- `m.rtc.member`（sticky events 方式）を**受信する**処理は実装する。**送信する**処理は、サーバーが MSC4354 に対応していれば有効にする方針で、インターフェースだけ用意しておく

### 参加者情報（Discord 風表示）

`VoiceParticipant` モデルは、2つの情報源を統合して作る。

```dart
class VoiceParticipant {
  final String userId;          // Matrix の user ID
  final String deviceId;
  final String displayName;     // ルームのメンバー情報から取得
  final Uri? avatarUrl;
  // 以下は自分も LiveKit に接続しているときだけ確定する
  final bool isSpeaking;        // LiveKit の ActiveSpeakersChangedEvent / audioLevel
  final bool isMuted;           // マイクトラックの muted 状態
  final bool isDeafened;        // LiveKit の participant attributes で共有（独自キー）
  final ConnectionQuality quality;
}
```

- **未参加のとき**: ルーム状態にあるメンバーシップから、サイドバーに参加者のアバターと名前を表示する
- **参加中のとき**: LiveKit の情報と突き合わせて、発話中を示す緑のリング、ミュート/スピーカーミュートのアイコン、接続品質を表示する
- `VoiceRoomView` では、映像がないので Discord と同じく**アバタータイルのグリッド**で参加者を表示する

### 音声設定

| 機能 | 実装 |
|---|---|
| 入出力デバイスの選択 | `Hardware.instance.enumerateDevices()` と `room.setAudioOutputDevice` |
| ノイズ抑制・エコーキャンセル・自動ゲイン調整 | `AudioCaptureOptions(noiseSuppression, echoCancellation, autoGainControl)` で WebRTC 標準の処理を使う |
| 入力感度（VAD ゲート） | ローカルトラックの audioLevel を監視し、しきい値を下回ったら送信をミュートする（無音判定には 300ms のヒステリシスを持たせる）。設定画面にレベルメーターを表示する |
| プッシュトゥトーク | デスクトップでは `hotkey_manager` でグローバルホットキーに対応（Wayland はアプリにフォーカスがあるときのみ）。Android では画面上の PTT ボタンで操作する |
| スピーカーミュート | すべてのリモート音声トラックを無効化し、同時に自分のマイクもミュートする（Discord と同じ動作） |
| 参加者ごとの音量 | リモート音声トラックの `setVolume`（参加者メニューから変更） |
| Android でのバックグラウンド通話 | `foregroundServiceType="microphone"` のフォアグラウンドサービスで維持する |

---

## 変更内容

すべて新規作成（このリポジトリ）。依存関係の順に並べています。

### プロジェクト基盤

#### [NEW] AGENT.md
既存プロジェクトと同じ運用ルール（コミットメッセージは日本語）を記載する。

#### [NEW] README.md
ビルド手順、対応機能、プラットフォームごとの制限、ライセンス（AGPL-3.0）を記載する。

#### [NEW] pubspec.yaml（主な依存パッケージ）
```yaml
environment:
  sdk: ">=3.11.0 <4.0.0"
  flutter: ">=3.38.0"
dependencies:
  matrix: ^20.0.0            # Matrix SDK（sync/E2EE/DB）
  flutter_vodozemac: ^0.10.0 # Olm/Megolm
  livekit_client: ^2.15.0    # 音声（SFU）
  flutter_riverpod: ^3.x     # 状態管理
  go_router: ^x              # 画面遷移
  sqflite_common_ffi: ^x     # デスクトップ用 DB
  flutter_secure_storage: ^x # アクセストークンや鍵の保存（Linux は libsecret）
  flutter_web_auth_2: ^x     # SSO/OIDC のリダイレクト受信
  file_picker / cached_network_image / flutter_markdown / emoji_picker_flutter
  tray_manager / window_manager / flutter_local_notifications / hotkey_manager
  flutter_foreground_task    # Android の通話維持
dev_dependencies:
  flutter_test / integration_test / mocktail / flutter_lints
```
（`^x` のパッケージは、実装時に pub.dev の最新安定版に固定する）

#### [NEW] .github/workflows/build.yaml
- `analyze-test`（ubuntu）: `flutter analyze` と `flutter test`
- `build-linux`（ubuntu）: リリースビルドと tar.gz の作成
- `build-android`（ubuntu）: APK（split-per-abi）
- `build-windows`（windows-latest）: リリースビルドと zip の作成
- いずれのジョブも Rust ツールチェーンをセットアップする（vodozemac のため）。タグを push したときは成果物を Release に添付する

---

### コア（`lib/core/`）

#### [NEW] client_manager.dart
`Client` の生成、DB の初期化（`MatrixSdkDatabase` と sqlite）、`flutter_vodozemac.init()`、ログイン状態の復元を担当する。

#### [NEW] secure_store.dart / logging.dart
トークンや DB 暗号鍵の保存と、ログ出力を担当する。

---

### 認証・E2EE（`lib/features/auth/`, `lib/features/e2ee/`）

#### [NEW] login_page.dart / homeserver_discovery.dart / oidc_login.dart
ホームサーバーを入力すると、まず `/v1/auth_metadata` を確認する。OAuth 2.0 に対応していれば、MSC2966 の動的クライアント登録と PKCE を使ってログインする（デスクトップも Android も、`http://127.0.0.1:<port>` のループバックアドレスでリダイレクトを受ける）。OAuth に対応していなければ SSO、それもなければパスワードでログインする。

#### [NEW] bootstrap_wizard.dart / verification_dialog.dart / key_backup.dart
クロス署名と SSSS（リカバリーキー）の初期設定、絵文字 SAS による他デバイスの検証、鍵バックアップの復元を行う。

---

### Discord 風シェル（`lib/features/shell/`, `lib/features/spaces/`, `lib/app/`）

#### [NEW] theme.dart
Discord のレイアウト構造をベースに、Misskey 風ダークテーマ（下地 `#15161A` / 浮遊角丸カード `#1D1F24` / 入力・ハイライト `#24272F`、ライムグリーンアクセント `#86B300`〜`#A3D900`、丸みのあるピルボタン・リアクションチップ、右カラムのウィジェットカード構成）を定義する。デザイン案は [implementation_plan.svg](./implementation_plan.svg) を参照。

#### [NEW] responsive_shell.dart
- デスクトップ（幅 1000px 以上）: `SpaceRail`（72px）、`RoomSidebar`（240px）、`ChatView`、`MemberList`（240px、表示切替可能）の4カラム
- モバイル: Discord モバイルと同じく、左にスワイプでスペースとルーム、右にスワイプでメンバー一覧を表示する

#### [NEW] space_rail.dart / room_sidebar.dart / member_list.dart / voice_status_bar.dart
- `space_rail.dart`: 最左ペイン。スペース一覧・DM に加え、下部に設定ボタンと**自身のユーザーアイコン（ステータス表示・アカウントメニュー）**を配置する。
- `voice_status_bar.dart`: ルームサイドバー下部のフローティングカード。自身の名前は表示せず、通話接続状態・PTT 状態・マイク/スピーカーミュート・音声設定・切断のコントロールに専念する。

#### [NEW] space_tree.dart
スペースの階層を「カテゴリ → ルーム」のツリーに変換する純粋関数（テスト対象）。
```dart
List<RoomCategory> buildSpaceTree(Room space, Client client) {
  // m.space.child を order → 名前の順に並べる
  // 子がスペースの場合はカテゴリとして展開する（1階層まで）
  // room.type == 'org.matrix.msc3417.call' のルームは RoomKind.voice にする
}
```

---

### チャット（`lib/features/chat/`）

#### [NEW] timeline_view.dart / message_tile.dart
`room.getTimeline()` を使い、上方向へスクロールすると過去のメッセージを読み込む。Discord と同じく、同じ送信者の5分以内の連続メッセージは1つにまとめて表示する。日付の区切り線も入れる。

#### [NEW] composer.dart
Markdown 入力、返信と編集のプレビュー、添付ファイル（ドラッグ＆ドロップ、クリップボードからの貼り付け、file_picker）、@メンションの補完に対応する。

#### [NEW] reactions.dart / attachments.dart / thread_panel.dart / message_actions.dart
リアクション（`m.annotation`）、画像のプレビューとファイルのダウンロード（暗号化メディアの復号を含む）、スレッド、ホバー時のアクション（返信・編集・削除・リアクション・スレッド作成）を実装する。

#### [NEW] unread_badges.dart
未読数とメンション数のバッジ。Discord と同じく、未読があるルーム名を太字にし、メンションがあれば赤いバッジを表示する。

---

### 音声（`lib/features/voice/`）

#### [NEW] rtc/call_membership.dart
`org.matrix.msc3401.call.member` と `m.rtc.member` の解析・生成、有効期限の判定。

#### [NEW] rtc/transport_discovery.dart
`/v1/rtc/transports` から利用可能な SFU の情報を取得し、使えなければ well-known の `rtc_foci` を使う。

#### [NEW] rtc/livekit_token.dart
OpenID トークンを取得し、`/get_token` で JWT を取得する。失敗したら `/sfu/get` を使う。

#### [NEW] rtc/membership_manager.dart
参加・更新・退出の状態遷移、レート制限時のリトライ、delayed events への対応（使える場合）を担当する。

#### [NEW] rtc/matrix_rtc_session.dart
ルームごとのセッション。メンバーシップの集合を監視し、参加者の変化をストリームで流す。

#### [NEW] rtc/key_transport.dart / rtc/matrix_key_provider.dart（Phase 4b）
送信: 暗号化した to-device イベント `io.element.call.encryption_keys` で自分の鍵を配る。受信: 届いた鍵を livekit の `BaseKeyProvider` に渡す。参加者が退出したら鍵をローテーションする。

#### [NEW] voice_controller.dart / audio_settings.dart / vad_gate.dart / ptt_service.dart

#### [NEW] ui/voice_room_view.dart / ui/participant_tile.dart / ui/voice_settings_page.dart

---

### プラットフォーム統合（`lib/platform/`）

#### [NEW] tray.dart / desktop_notifications.dart / android_foreground.dart / window_state.dart
- デスクトップ: ウィンドウを閉じるとトレイに格納する。トレイメニューから表示、ミュート、終了を操作できる。メンションと DM を通知する
- Android: 通話中は、ミュート/切断ボタン付きの常時表示通知を出す

---

### テスト（`test/`, `integration_test/`）

#### [NEW] test/voice/call_membership_test.dart
Element Call が実際に送るイベント（js-sdk のテスト用データから採取）を解析して往復変換できること、有効期限の判定が正しいことを確認する。

#### [NEW] test/voice/livekit_token_test.dart
モック HTTP で `/get_token` から `/sfu/get` への切り替えと、エラー処理を確認する。

#### [NEW] test/voice/membership_manager_test.dart
fake_async を使い、`expires` の更新タイミング、退出、リトライを確認する。

#### [NEW] test/spaces/space_tree_test.dart
SDK の `FakeMatrixApi` を使って、カテゴリ化、並び順、ボイスルームの判定を確認する。

#### [NEW] test/chat/message_grouping_test.dart / test/voice/vad_gate_test.dart

#### [NEW] integration_test/app_smoke_test.dart
FakeMatrixApi を使ってログインからルーム表示、メッセージ送信までを確認する（Linux では xvfb 上で実行する）。

---

## 実装フェーズ

```mermaid
flowchart LR
    P0["P0 環境/雛形/CI"] --> P1["P1 認証・同期・E2EE"]
    P1 --> P2["P2 Discord風シェル"]
    P2 --> P3["P3 チャット機能"]
    P2 --> P4a["P4a 音声(平文ルーム)"]
    P4a --> P4b["P4b 音声E2EE・音声設定"]
    P3 --> P5["P5 通知/トレイ/FGS"]
    P4b --> P5
    P5 --> P6["P6 パッケージング・仕上げ"]
```

| フェーズ | 完了条件 |
|---|---|
| P0 | `flutter create`（linux/android/windows）で雛形を作り、lint と CI を整備し、Linux ビルドが通る |
| P1 | matrix.org にログインでき、再起動後もセッションが復元され、暗号化ルームが復号できる |
| P2 | スペース、カテゴリ、ルーム、DM を Discord 風に表示できる（デスクトップとモバイルのレイアウト） |
| P3 | 送受信、返信、編集、削除、リアクション、添付、スレッドが Element Web と相互に正しく表示される |
| P4a | 平文ルームで Element Web（Element Call）と双方向に音声通話でき、参加者一覧・発話中表示・ミュートが正しく出る |
| P4b | 暗号化ルームで Element Web と通話できる。PTT、入力感度、ノイズ抑制、デバイスの選択が使える |
| P5 | デスクトップ通知とトレイ常駐が動作し、Android ではバックグラウンドでも通話が継続する |
| P6 | 3プラットフォームの成果物が CI で生成され、README が整備されている |

各フェーズの完了時に、日本語のメッセージでコミットする。

---

## 検証計画

### 自動テスト
```bash
# リポジトリのルートで実行
flutter analyze
flutter test                                   # ユニットテスト・ウィジェットテスト
xvfb-run flutter test integration_test -d linux # スモークテスト
flutter build linux --release
flutter build apk --release --split-per-abi    # Android SDK を導入した場合
```
CI（GitHub Actions）で Linux、Android、Windows の3つのビルドが通ることも確認する。

### 手動検証（ユーザーに協力をお願いしたい項目）
matrix.org のテスト用アカウントが **2つ** 必要です（登録時にキャプチャがあるため、作成はユーザー側でお願いします）。

1. **チャット**: 本クライアントと Element Web（app.element.io）で同じルームを開き、返信・編集・削除・リアクション・添付・スレッドがお互いに正しく表示されることを確認する
2. **E2EE**: 新しいデバイスでログインし、リカバリーキーで過去のメッセージを復号できること、絵文字 SAS で検証できることを確認する
3. **音声（平文）**: Element Web のビデオルームで通話を開始し、本クライアントから参加する。双方向に音声が聞こえること、サイドバーに参加者が表示されること、発話中の表示、ミュート表示を確認する
4. **音声（E2EE）**: 暗号化ルームで手順3と同じことを確認する
5. **幽霊参加者**: 本クライアントを強制終了し、10 分以内に Element 側の参加者一覧から消えることを確認する
6. **プラットフォーム**: Windows ではトレイ、通知、グローバル PTT を確認する。Android ではアプリをバックグラウンドにしても通話が続くことを確認する
7. Linux 版のスクリーンショットを walkthrough に添付する

---

## スマートフォン カメラ配信（追補）

Android / iOS 実機の前面／背面カメラを LiveKit の `TrackSource.camera` として配信する（現状のリリース対象は Android）。

- **対象ファイル**: `lib/features/voice/voice_controller.dart`（カメラの開始・停止・切替）、
  `lib/features/voice/voice_models.dart`（`VoiceCameraFacing` / `isLocal` / `cameraEnabled` など）、
  `lib/features/voice/audio_settings.dart`（音声設定）、
  `lib/features/voice/broadcast_settings.dart`（配信設定。カメラ、将来の画面共有）、
  `lib/features/voice/voice_error_format.dart`（`VoiceCameraException`）、
  `lib/features/voice/ui/{voice_room_view,video_stream_tile,video_view_helpers,camera_settings_page,voice_settings_widgets}.dart`、
  `lib/features/settings/settings_page.dart`（「カメラ」セクションの追加と表示制御）、
  `lib/platform/platform_init.dart`（バックグラウンド時の自動停止）、
  `android/app/src/main/AndroidManifest.xml`（CAMERA 権限）
- **要件**:
  - アプリ設定の「カメラ」セクションでリア／フロントを個別に有効化し、無効な向きは初期設定・通話中の切替のどちらでも選べない。
    カメラ設定は音声設定から分離し、通話画面から開けるのは音声設定のみ。
  - 初期カメラ向きは既定リア。両方有効なときだけ通話中に切替できる（確認ダイアログ経由）。
  - 配信中に使用中のカメラを設定で無効化したら自動停止する。両方無効ならカメラボタンを無効化。
  - ローカルプレビューはフロントのみミラー、背面とリモートは正像。
  - UI は Android / iOS（判定は `voiceCameraUiSupportedProvider`）。非対応プラットフォームでは設定の「カメラ」節自体を出さない。制御ロジックはプラットフォーム非依存。
- **バックグラウンド停止**: `AppLifecycleState.paused` でカメラだけを止め、音声通話と `microphone` 型 FGS は継続する。
  `inactive`（通知シェード・権限ダイアログ）では止めない。
- **E2EE**: 既存の `MatrixKeyProvider` をそのまま使い、カメラの映像フレームも暗号化して配信する。
