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
    │   │   ├── LogItem.swift           # SwiftData モデル定義
    │   │   └── CategoryPreset.swift    # カテゴリー定義（アイコン・デフォルト値）
    │   └── Services/
    │       ├── AppGroupStorage.swift   # App Group 隔離保存・HEIC圧縮・サムネイル生成
    │       └── VoiceTranscriber.swift  # オンデバイス音声文字起こし（Speech Framework）
    ├── App/                            # 本体アプリ（iOS / iPadOS）
    │   ├── ScreenShotManagerApp.swift  # アプリエントリーポイント（SwiftData初期化）
    │   ├── Intents/
    │   │   └── CaptureScreenshotIntent.swift # App Intents（アクションボタン / 背面タップ連携）
    │   └── Views/
    │       ├── MainTabView.swift       # 4タブ（タイムライン / やること / カレンダー / 設定）
    │       ├── TimelineView.swift      # 横スライド日付バー・左上☰メニュー・折りたたみ検索
    │       ├── TodoView.swift          # 「やること / できた！」＋オンデバイスAIまとめ枠
    │       ├── CalendarTabView.swift   # 月間カレンダー＋選択日プレビュー
    │       ├── SettingsView.swift      # ストレージ節約メーター・設定・Proプレビュー
    │       └── Components/
    │           ├── LogCardView.swift       # 共通カードUI（やることトグル・SNS共有）
    │           ├── QuickCaptureSheet.swift # 撮影直後の音声メモ＋カテゴリー選択シート
    │           ├── CameraPickerView.swift  # アプリ内カメラ（写真フォルダ非保存）
    │           ├── PhotoImportSheet.swift  # PhotoKit スクショ自動抽出＆一括削除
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

### 2.4 アクションボタン / 背面タップ連携（`CaptureScreenshotIntent.swift`）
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
