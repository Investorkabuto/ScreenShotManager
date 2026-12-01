# アーキテクチャ ＆ Xcode セットアップガイド

## 1. ディレクトリ構成

```text
ScreenShotManager/
├── project.yml                         # XcodeGen 定義（本体App + ShareExtension）
├── docs/
│   ├── requirements.md                 # 要件定義書
│   └── architecture.md                 # 本ドキュメント
└── Sources/
    ├── Shared/                         # 本体アプリ & ShareExtension 共通モジュール
    │   ├── Models/
    │   │   ├── LogItem.swift           # SwiftData モデル（記録）
    │   │   ├── LogCategory.swift       # SwiftData モデル（ユーザーが編集できるカテゴリー）
    │   │   └── CategoryPreset.swift    # 初期カテゴリーと選べるアイコン
    │   ├── Services/
    │   │   ├── AppGroupStorage.swift   # App Group 隔離保存・HEIC圧縮・サムネイル生成
    │   │   ├── CategoryStore.swift     # カテゴリーの初期登録・旧データ移行・並べ替え・削除
    │   │   └── VoiceTranscriber.swift  # オンデバイス音声文字起こし（Speech Framework）
    │   ├── Theme/
    │   │   └── AppTheme.swift          # 色（グレー＋エメラルド）と日付フォーマッタ
    │   └── Views/
    │       └── CategoryChipPicker.swift # 保存時のカテゴリー選択チップ
    ├── App/                            # 本体アプリ（iOS / iPadOS）
    │   ├── ScreenShotManagerApp.swift  # アプリエントリーポイント（SwiftData初期化）
    │   ├── Intents/
    │   │   └── CaptureScreenshotIntent.swift # App Intents（アクションボタン / 背面タップ連携）
    │   ├── Services/
    │   │   ├── CategoryClassifier.swift # Vision OCR ＋ Foundation Models による分類・新カテゴリー提案
    │   │   └── AudioPlayback.swift     # 録音の再生（アプリ全体で1つ）と波形の読み込み
    │   └── Views/
    │       ├── MainTabView.swift       # 4タブ（タイムライン / やること / カレンダー / 設定）
    │       ├── TimelineView.swift      # 時刻の線つきタイムライン・日付バー・左上☰カテゴリーメニュー・検索
    │       ├── TodoView.swift          # 残り件数・進捗バー・「未完了 / 完了」リスト
    │       ├── CategoryEditorView.swift # カテゴリーの追加・編集・並べ替え・削除・AI提案
    │       ├── Timeline/
    │       │   ├── TimelineDisplaySettings.swift     # 表示設定の保存値と、カードの動きの計算
    │       │   ├── TimelineDisplaySettingsView.swift # 設定 → タイムラインの表示（プレビュー付き）
    │       │   ├── DynamicTimelineFeed.swift         # ダイナミック表示（時刻の線＋流れるカード）
    │       │   ├── TimelineCardComponents.swift      # 大きな画像・全体表示・完了ボタン・再生バー
    │       │   └── TimelineSearchDrawer.swift        # 上から下りてくる検索
    │       ├── CalendarTabView.swift   # 月間カレンダー＋選択日プレビュー
    │       ├── SettingsView.swift      # ストレージ節約メーター・設定・Proプレビュー
    │       └── Components/
    │           ├── LogCardView.swift       # タイムライン・カレンダー共通の記録カード
    │           ├── LogItemComponents.swift # サムネイルキャッシュ・操作ボタン（共有／…メニュー／削除確認）
    │           ├── QuickCaptureSheet.swift # 撮影直後の音声メモ（録音も保存）＋カテゴリー選択シート
    │           ├── VoiceMemoSheet.swift    # 声だけのメモ（画像なしの記録）
    │           ├── CameraPickerView.swift  # アプリ内カメラ（写真フォルダ非保存）
    │           ├── PhotoImportSheet.swift  # 日付で絞れるスクショ取り込み・AI分類の確認
    │           └── ShareHelper.swift       # X / Instagram 共有・画像コピー・1枚書き出し
    └── ShareExtension/                 # OS標準スクショ共有用 Share Extension
        └── ShareViewController.swift   # 共有シートからアプリ切替なしで保存
```

---

## 2. コア技術設計ポイント

### 2.1 写真フォルダからの完全隔離（App Group）
- 本体アプリと `ShareExtension` の両方に同一の App Group ID（`group.com.investorkabuto.screenshotmanager`）を設定。
- 画像本体（`.heic`）・サムネイル（`.jpg`）・SwiftData ストアをすべて App Group 共有コンテナ内へ保存するため、iOS標準の写真アプリ（カメラロール）には一切表示されません。

### 2.2 HEIC 高効率圧縮（`AppGroupStorage.swift`）
- `ImageIO`（`CGImageDestination` + `UTType.heic`）を使用し、画質 `0.75` でHEIC保存。
- 同時に長辺 `400px` 以下の軽量サムネイルを生成し、タイムラインの高速スクロールを実現。

### 2.3 オンデバイス音声文字起こし（`VoiceTranscriber.swift`）
- `Speech` フレームワークの `SFSpeechRecognizer`（`requiresOnDeviceRecognition = true` 優先）で、完全ローカル・オフライン・API課金ゼロの文字起こしを実装。
- iOS 26 SDK 環境では `SpeechAnalyzer` / `SpeechTranscriber` への差し替えが容易なプロトコル構成。

### 2.4 カテゴリーと Apple Intelligence
- カテゴリーは `LogCategory`（SwiftData）として保存し、記録とはリレーションで結ぶ。名前を変えても記録との対応は崩れない。削除時は記録を未分類（`nil`）か別カテゴリーに移す。
- 起動時（本体アプリ・Share Extension・App Intent のどこでも）に `CategoryStore.prepare` が初期カテゴリーを登録し、旧バージョンの `categoryName` 文字列を `category` に移す。
- `CategoryClassifier` は Vision でスクショ内の文字を読み取り、Foundation Models（iOS 26 以降、Apple Intelligence 対応端末）でカテゴリーを1つ選ぶ。`#if canImport(FoundationModels)` で囲んでいるため、古い SDK でもビルドでき、使えない端末では手動選択になる。
- iOS 27 で追加された画像そのものの入力には未対応（今後の拡張）。

### 2.5 タイムラインのダイナミック表示
- 縦の `ScrollView` + `LazyVStack` に `scrollTargetLayout` と `scrollTargetBehavior(.viewAligned)`（「1枚ずつ止まる」がオンのとき）を付け、カードの上端が見出しの下にそろって止まる。
- 各カードに `visualEffect` を付け、スクロール領域内の位置から基準位置との距離を求め、`DynamicCardEffect` が大きさ・傾き（`rotation3DEffect` / `rotationEffect`）・横ずれ・透明度を決める。設定値は `@AppStorage`。
- 大きく表示する画像はサムネイル（長辺 420px）ではなく、元の HEIC を ImageIO で長辺 1,400px に縮小して読み込み、メモリにキャッシュする。
- 録音は `VoiceTranscriber` が文字起こしと同時に App Group の `Audio/` へ AAC で書き込み、`LogItem.audioFileName` / `audioDuration` に保存する。

### 2.6 アクションボタン / 背面タップ連携（`CaptureScreenshotIntent.swift`）
- `AppIntent` に `IntentFile`（画像）を受け取るパラメータを定義。
- ユーザーはiOSショートカットアプリで「スクリーンショットを撮る → ScreenShotManagerに記録する」の2アクションを登録し、アクションボタンまたは背面タップに割り当てるだけで、**写真フォルダを経由せず1アクション記録**が可能。

---

## 3. Mac（Xcode）でのビルド手順

### 方法A：XcodeGen を使う（推奨・最も簡単）
```bash
# XcodeGen が未インストールの場合
brew install xcodegen

# リポジトリルートで .xcodeproj を生成
xcodegen generate

# Xcode で開く
open ScreenShotManager.xcodeproj
```

### 方法B：Xcode で手動作成してファイルを追加
1. Xcode で新規 iOS App プロジェクト（Interface: SwiftUI, Storage: SwiftData）を作成。
2. `Sources/Shared` と `Sources/App` をプロジェクトへドラッグ＆ドロップ。
3. Signing & Capabilities で **App Groups**（`group.com.investorkabuto.screenshotmanager`）を有効化。
4. File → New → Target から **Share Extension** を追加し、`Sources/ShareExtension/ShareViewController.swift` と `Sources/Shared` をターゲットに含め、同じ App Group を設定。
5. `Info.plist` にマイク・音声認識・カメラ・写真ライブラリの利用目的（Usage Description）を設定。
