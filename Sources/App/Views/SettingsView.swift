import SwiftData
import SwiftUI

/// 4つ目のタブ：設定・容量節約状況・ショートカットガイド・Pro機能管理
struct SettingsView: View {
    @Query private var allItems: [LogItem]
    @State private var showPhotoImport = false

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
                // ストレージ節約メーター
                Section("ストレージ節約状況（HEIC圧縮）") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("保存件数: \(allItems.count) 件")
                                .font(.subheadline.bold())
                            Spacer()
                            Text("\(savedPercent)% 削減中")
                                .font(.subheadline.bold())
                                .foregroundStyle(.green)
                        }

                        ProgressView(
                            value: totalOriginalBytes > 0
                                ? Double(totalCompressedBytes) / Double(totalOriginalBytes)
                                : 0
                        )

                        HStack {
                            Text("現在: \(formatMB(totalCompressedBytes))")
                            Spacer()
                            Text("PNG換算: \(formatMB(totalOriginalBytes))")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                // 撮影・取り込みツール
                Section("撮影・取り込み") {
                    Button {
                        showPhotoImport = true
                    } label: {
                        Label("写真アプリからスクショを一括取り込み", systemImage: "square.and.arrow.down")
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Label("アクションボタン / 背面タップ設定", systemImage: "bolt.fill")
                            .font(.subheadline.bold())
                        Text("iOS「ショートカット」アプリで「スクリーンショットを撮る → ScreenShotManagerに記録」を作成し、アクションボタンまたは背面ダブルタップに割り当てると写真フォルダを汚さず1アクションで保存できます。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                // Pro 機能（Phase 2〜3）
                Section("Pro 機能（サーバー代ゼロ・完全ローカル構成）") {
                    Label("iCloud 同期（iPhone ↔ iPad）", systemImage: "icloud")
                    Label("画像内 OCR 全文検索（Vision）", systemImage: "doc.text.viewfinder")
                    Label("スマート自動圧縮（30日後に未ピン留め軽量化）", systemImage: "archivebox")
                    Label("Apple Intelligence 1日の自動まとめ", systemImage: "sparkles")
                    Label("Face ID / Touch ID ロック", systemImage: "faceid")
                }
            }
            .navigationTitle("設定")
            .sheet(isPresented: $showPhotoImport) {
                PhotoImportSheet()
            }
        }
    }

    private func formatMB(_ bytes: Int) -> String {
        let mb = Double(bytes) / (1024.0 * 1024.0)
        return String(format: "%.2f MB", mb)
    }
}
