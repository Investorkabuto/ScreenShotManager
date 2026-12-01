# ScreenShotManager（仮称）

日々のタイムラインに沿ってスクリーンショットと一言音声メモを記録・管理する、**完全オンデバイスAI対応・写真フォルダ隔離型ライフログアプリ（iOS / iPadOS）** です。

> **コンセプト**  
> 「写真フォルダを汚さず、見ていた画面と“その瞬間の思考”を3秒で残す。外部サーバーに一切送らない、自分だけの外部脳タイムライン。」

---

## 主な特徴

- **写真フォルダを汚さない隔離保存**: アプリ専用領域に保存するため、カメラロールや家族に見せる写真一覧にスクショが混ざりません。
- **3つの撮影・取り込みルート**:
  1. **アクションボタン / 背面タップ（ショートカット連携）**: 実質1アクションで写真フォルダを通さず直接記録
  2. **通常スクショからの共有（Share Extension）**: アクションボタン非搭載機種や普段の癖でも、元のアプリを離れず音声メモ付きで保存
  3. **写真アプリからの一括取り込み＆お掃除**: スクショだけを自動抽出し、元の撮影日時のままタイムラインへ配置＋元画像の一括削除
- **撮影直後の3秒音声メモ**: `SpeechAnalyzer`（オンデバイス音声認識）により、API課金ゼロ・オフラインで高速に文字起こし。
- **完全オンデバイスAI活用**: Apple Intelligence 対応機種では `Foundation Models` フレームワークにより、音声メモの自動整形・自動タグ提案・1日の振り返り自動要約を端末内で完結。
- **容量を圧迫しない工夫**: HEIC高効率圧縮に加え、古い未ピン留め画像を軽量化するスマート容量管理。
- **サーバー代ゼロの複数端末同期**: `iCloud (CloudKit)` を利用し、iPhone ↔ iPad 間でタイムラインを安全に同期。

---

## 技術スタック（予定）

| 領域 | 採用技術 |
| :--- | :--- |
| プラットフォーム | iOS / iPadOS（将来的にAndroid展開を検討） |
| 言語 / UI | Swift / SwiftUI |
| ローカルDB / 同期 | SwiftData + CloudKit (iCloud) |
| 撮影・外部連携 | App Intents（ショートカット）, Share Extension, PhotoKit |
| 音声文字起こし | Speech Framework (`SpeechAnalyzer` / `SFSpeechRecognizer`) |
| 画像内テキスト認識（OCR） | Vision Framework (`VNRecognizeTextRequest`) |
| オンデバイスLLM | Foundation Models Framework（Apple Intelligence対応機種） |
| 課金 | StoreKit 2 |

---

## ドキュメント

- [要件定義書 (`docs/requirements.md`)](docs/requirements.md)

---

## 開発ロードマップ（概要）

- **Phase 1（MVP）**: 写真フォルダ隔離保存、3つの取り込みルート、撮影直後の音声文字起こし、1日のタイムライン表示、振り返りビュー、HEIC圧縮、SNS共有
- **Phase 2（Pro機能・強化）**: Vision OCR全文検索、iCloud同期（iPhone/iPad）、スマート容量自動圧縮、Face IDロック、StoreKit 2 課金実装
- **Phase 3（オンデバイスAI・拡張）**: Foundation Models による音声整形・自動タグ・1日のAI振り返り要約、エクスポート機能、Android展開検討
