import SwiftData
import SwiftUI

/// タイムライン・やること・カレンダー共通の可愛い記録カードUI
struct LogCardView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var item: LogItem
    var showDate: Bool = false

    @State private var showShareSheet = false
    @State private var showShareOptions = false
    @State private var toastText: String?

    private var thumbnailImage: UIImage? {
        AppGroupStorage.shared.loadImage(named: item.thumbnailFileName)
    }

    private var fullImage: UIImage? {
        AppGroupStorage.shared.loadImage(named: item.imageFileName) ?? thumbnailImage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 上段: 「📌 やること / ✅ できた！」＋カテゴリー＋ピン
            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(duration: 0.25)) {
                        item.actionStatus = (item.actionStatus == .todo) ? .done : .todo
                    }
                } label: {
                    Text("\(item.actionStatus.emoji) \(item.actionStatus.label)")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            item.actionStatus == .done
                                ? Color.green.opacity(0.15)
                                : Color.accentColor.opacity(0.15),
                            in: Capsule()
                        )
                        .foregroundStyle(item.actionStatus == .done ? .green : .accentColor)
                }

                Text("\(CategoryPreset.icon(for: item.categoryName)) \(item.categoryName)")
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color(.secondarySystemBackground), in: Capsule())
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    item.isPinned.toggle()
                } label: {
                    Image(systemName: item.isPinned ? "star.fill" : "star")
                        .foregroundStyle(item.isPinned ? .yellow : .secondary)
                }
            }

            // 中段: サムネイル＋音声メモ
            HStack(alignment: .top, spacing: 12) {
                if let thumb = thumbnailImage {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 68, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                } else {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.secondarySystemBackground))
                        .frame(width: 68, height: 84)
                        .overlay {
                            Image(systemName: "photo")
                                .foregroundStyle(.secondary)
                        }
                }

                VStack(alignment: .leading, spacing: 6) {
                    if item.voiceMemoText.isEmpty {
                        Text("（音声メモなし）")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(item.voiceMemoText)
                            .font(.subheadline)
                            .strikethrough(item.actionStatus == .done, color: .secondary)
                            .foregroundStyle(item.actionStatus == .done ? .secondary : .primary)
                            .lineLimit(4)
                    }

                    if let place = item.placeName, !place.isEmpty {
                        Label(place, systemImage: "mappin.and.ellipse")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider()

            // 下段: 時刻・共有・削除
            HStack {
                Text(formattedTimestamp)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                if let toastText {
                    Text(toastText)
                        .font(.caption.bold())
                        .foregroundStyle(.tint)
                }

                Spacer()

                Button {
                    showShareOptions = true
                } label: {
                    Label("共有", systemImage: "square.and.arrow.up")
                        .font(.caption.bold())
                }
                .padding(.trailing, 8)

                Button(role: .destructive) {
                    AppGroupStorage.shared.deleteImages(
                        imageFileName: item.imageFileName,
                        thumbnailFileName: item.thumbnailFileName
                    )
                    modelContext.delete(item)
                } label: {
                    Text("削除")
                        .font(.caption)
                }
            }
        }
        .padding(14)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color(.separator).opacity(0.35), lineWidth: 1)
        )
        .opacity(item.actionStatus == .done ? 0.85 : 1.0)
        .confirmationDialog("共有・外部書き出し", isPresented: $showShareOptions) {
            Button("𝕏 / Instagram 等へ共有（カメラロール非保存）") {
                if !item.voiceMemoText.isEmpty {
                    ExternalShareHelper.copyTextToClipboard(item.voiceMemoText)
                }
                showShareSheet = true
            }
            Button("画像をクリップボードにコピー") {
                if let img = fullImage {
                    ExternalShareHelper.copyImageToClipboard(img)
                    showTemporaryToast("コピーしました")
                }
            }
            Button("この1枚だけ写真アプリへ保存") {
                guard let img = fullImage else { return }
                Task {
                    try? await ExternalShareHelper.saveSingleImageToPhotoLibrary(img)
                    showTemporaryToast("写真へ保存しました")
                }
            }
            Button("キャンセル", role: .cancel) {}
        }
        .sheet(isPresented: $showShareSheet) {
            if let img = fullImage {
                let shareItems: [Any] = item.voiceMemoText.isEmpty ? [img] : [img, item.voiceMemoText]
                ActivityShareSheet(items: shareItems)
            }
        }
    }

    private var formattedTimestamp: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = showDate ? "M/d HH:mm" : "HH:mm"
        return formatter.string(from: item.capturedAt)
    }

    private func showTemporaryToast(_ message: String) {
        toastText = message
        Task {
            try? await Task.sleep(for: .seconds(2))
            toastText = nil
        }
    }
}
