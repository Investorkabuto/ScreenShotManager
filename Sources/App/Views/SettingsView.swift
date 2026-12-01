import SwiftData
import SwiftUI

/// 4つ目のタブ：スッキリ整理された設定画面
struct SettingsView: View {
    @Query private var allItems: [LogItem]
    @State private var showPhotoImport = false
    @State private var showShortcutGuide = false
    @State private var showPremiumSheet = false

    private var totalCompressedBytes: Int {
        allItems.reduce(0) { $0 + $1.compressedByteSize }
    }

    private var totalOriginalBytes: Int {
        allItems.reduce(0) { $0 + max($1.originalByteSize, $1.compressedByteSize) }
    }

    private var savedPercent: Int {
        guard totalOriginalBytes > 0 else { return 0 }
        let ratio = 1.0 - (Double(totalCompressedBytes) / Double(totalOriginalBytes))
        return max(0, Int(ratio * 100))
    }

    var body: some View {
        NavigationStack {
            List {
                // 上段: よく使う機能だけシンプルに
                Section("取り込み・撮影") {
                    Button {
                        showPhotoImport = true
                    } label: {
                        Label {
                            Text("写真アプリからスクショを取り込む")
                                .foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "square.and.arrow.down.fill")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }

                    Button {
                        showShortcutGuide = true
                    } label: {
                        Label {
                            Text("アクションボタン・背面タップの設定")
                                .foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "bolt.circle.fill")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                }

                Section("表示") {
                    NavigationLink {
                        TimelineDisplaySettingsView()
                    } label: {
                        Label {
                            Text("タイムラインの表示")
                        } icon: {
                            Image(systemName: "rectangle.stack")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                }

                Section("整理") {
                    NavigationLink {
                        CategoryEditorView()
                    } label: {
                        Label {
                            Text("カテゴリー管理")
                        } icon: {
                            Image(systemName: "folder")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                }

                // 中段: プレミアムプラン（課金要素をスッキリ1行に）
                Section("プラン") {
                    Button {
                        showPremiumSheet = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "crown.fill")
                                .font(.title3)
                                .foregroundStyle(AppTheme.onAccent)
                                .frame(width: 36, height: 36)
                                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 10))

                            VStack(alignment: .leading, spacing: 2) {
                                Text("プレミアムプラン（Pro）")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.primary)
                                Text("iCloud同期・OCR検索・AIまとめなど")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                    }
                }

                // 下段: データ・ストレージ情報（必要な人だけ確認）
                Section("データ管理") {
                    HStack {
                        Text("保存している記録")
                        Spacer()
                        Text("\(allItems.count) 件")
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text("使用中の容量（HEIC圧縮）")
                        Spacer()
                        Text(formatMB(totalCompressedBytes))
                            .foregroundStyle(.secondary)
                    }

                    if savedPercent > 0 {
                        HStack {
                            Text("自動圧縮で節約した容量")
                            Spacer()
                            Text("\(savedPercent)% オフ")
                                .font(.subheadline.bold())
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                }
            }
            .navigationTitle("設定")
            .sheet(isPresented: $showPhotoImport) {
                PhotoImportSheet()
            }
            .sheet(isPresented: $showShortcutGuide) {
                ShortcutGuideSheet()
            }
            .sheet(isPresented: $showPremiumSheet) {
                PremiumInfoSheet()
            }
        }
    }

    private func formatMB(_ bytes: Int) -> String {
        let mb = Double(bytes) / (1024.0 * 1024.0)
        return String(format: "%.1f MB", mb)
    }
}

/// ショートカット設定ガイドシート
private struct ShortcutGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("写真フォルダを汚さずに1タップで撮影する設定方法です。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                stepRow(num: "1", title: "「ショートカット」アプリを開く", desc: "右上の「＋」から新しいショートカットを作成します。")
                stepRow(num: "2", title: "2つのアクションを追加", desc: "「スクリーンショットを撮る」→「ScreenShotManager に記録」の順に追加します。")
                stepRow(num: "3", title: "ボタンに割り当て", desc: "iPhoneの「設定」からアクションボタン、または「アクセシビリティ → タッチ → 背面タップ」に割り当てれば完了です。")

                Spacer()
            }
            .padding(20)
            .navigationTitle("かんたん撮影の設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func stepRow(num: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(num)
                .font(.caption.bold())
                .foregroundStyle(AppTheme.onAccent)
                .frame(width: 24, height: 24)
                .background(AppTheme.accent, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.bold())
                Text(desc).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// プレミアムプラン（有料課金要素）の案内シート
private struct PremiumInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(AppTheme.accent)
                    Text("プレミアムプラン（Pro）")
                        .font(.title3.bold())
                    Text("毎日の記録はずっと無料。\nさらに便利に使いたい方向けのオプションです。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 14) {
                    featureRow(icon: "icloud.fill", title: "iPhone・iPad で自動同期", desc: "自分の iCloud を使って端末間でタイムラインを共有")
                    featureRow(icon: "doc.text.viewfinder", title: "画像の中の文字まで検索", desc: "メモを書き忘れても、写っている文字から一発検索")
                    featureRow(icon: "sparkles", title: "AI による1日の自動まとめ", desc: "端末内の Apple Intelligence でプライバシーを守りつつ要約")
                    featureRow(icon: "faceid", title: "Face ID ロック", desc: "誰にも見られない自分だけの外部脳として安心保護")
                }
                .padding(18)
                .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))

                Spacer()

                Text("※ 現在開発プレビュー版のため準備中です")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func featureRow(icon: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(AppTheme.accent)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold())
                Text(desc).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
