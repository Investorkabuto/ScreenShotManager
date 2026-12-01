import Photos
import SwiftData
import SwiftUI

/// 写真アプリ内の「スクリーンショットだけ」を自動抽出し、元の撮影日時（creationDate）でタイムラインへ一括取り込み＆お掃除するシート
struct PhotoImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var existingItems: [LogItem]

    @State private var screenshotAssets: [PHAsset] = []
    @State private var selectedIDs: Set<String> = []
    @State private var deleteOriginalsAfterImport: Bool = true
    @State private var isLoading = true
    @State private var isImporting = false
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("写真アプリからスクショを探しています…")
                } else if screenshotAssets.isEmpty {
                    ContentUnavailableView(
                        "未取り込みのスクショはありません",
                        systemImage: "sparkles",
                        description: Text("写真フォルダは綺麗に整理されています！")
                    )
                } else {
                    VStack(spacing: 12) {
                        HStack {
                            Text("未取り込みスクショ（\(screenshotAssets.count)件）")
                                .font(.subheadline.bold())
                            Spacer()
                            Button("すべて選択") {
                                selectedIDs = Set(screenshotAssets.map(\.localIdentifier))
                            }
                            .font(.subheadline.bold())
                        }
                        .padding(.horizontal)

                        List(screenshotAssets, id: \.localIdentifier) { asset in
                            PhotoAssetRow(
                                asset: asset,
                                isSelected: selectedIDs.contains(asset.localIdentifier)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if selectedIDs.contains(asset.localIdentifier) {
                                    selectedIDs.remove(asset.localIdentifier)
                                } else {
                                    selectedIDs.insert(asset.localIdentifier)
                                }
                            }
                        }
                        .listStyle(.plain)

                        VStack(spacing: 10) {
                            Toggle("取り込み後に写真アプリ側の元スクショを削除（お掃除）", isOn: $deleteOriginalsAfterImport)
                                .font(.caption)

                            if let statusMessage {
                                Text(statusMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Button {
                                Task { await runImport() }
                            } label: {
                                Text(isImporting ? "取り込み中…" : "\(selectedIDs.count)件を元の撮影日時で取り込む")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(selectedIDs.isEmpty ? Color.gray : Color.accentColor, in: RoundedRectangle(cornerRadius: 18))
                                    .foregroundStyle(.white)
                            }
                            .disabled(selectedIDs.isEmpty || isImporting)
                        }
                        .padding()
                        .background(.ultraThinMaterial)
                    }
                }
            }
            .navigationTitle("写真アプリから取り込み")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .task {
                await loadScreenshots()
            }
        }
    }

    private func loadScreenshots() async {
        isLoading = true
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            statusMessage = "写真ライブラリへのアクセスが許可されていません。"
            isLoading = false
            return
        }

        let importedSet = Set(existingItems.compactMap(\.sourceAssetIdentifier))
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "(mediaSubtype & %d) != 0",
            PHAssetMediaSubtype.photoScreenshot.rawValue
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 60

        let result = PHAsset.fetchAssets(with: .image, options: options)
        var fetched: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in
            if !importedSet.contains(asset.localIdentifier) {
                fetched.append(asset)
            }
        }
        screenshotAssets = fetched
        isLoading = false
    }

    private func runImport() async {
        isImporting = true
        let targets = screenshotAssets.filter { selectedIDs.contains($0.localIdentifier) }
        var importedAssets: [PHAsset] = []

        for asset in targets {
            if let image = await fetchFullImage(for: asset),
               let saved = try? AppGroupStorage.shared.saveIsolatedImage(image) {
                let item = LogItem(
                    capturedAt: asset.creationDate ?? Date(),
                    sourceType: .photoImport,
                    imageFileName: saved.imageFileName,
                    thumbnailFileName: saved.thumbnailFileName,
                    compressedByteSize: saved.compressedByteSize,
                    originalByteSize: saved.originalByteSize,
                    voiceMemoText: "",
                    categoryName: CategoryPreset.defaultCategory.name,
                    actionStatus: .todo,
                    latitude: asset.location?.coordinate.latitude,
                    longitude: asset.location?.coordinate.longitude,
                    sourceAssetIdentifier: asset.localIdentifier
                )
                modelContext.insert(item)
                importedAssets.append(asset)
            }
        }

        try? modelContext.save()

        if deleteOriginalsAfterImport && !importedAssets.isEmpty {
            try? await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(importedAssets as NSArray)
            }
        }

        isImporting = false
        dismiss()
    }

    private func fetchFullImage(for asset: PHAsset) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .default,
                options: options
            ) { image, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if !isDegraded {
                    continuation.resume(returning: image)
                }
            }
        }
    }
}

private struct PhotoAssetRow: View {
    let asset: PHAsset
    let isSelected: Bool
    @State private var thumb: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                .font(.title3)

            if let thumb {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 48, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(.secondarySystemBackground))
                    .frame(width: 48, height: 60)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(formattedDate(asset.creationDate))
                    .font(.subheadline.bold())
                Text("元の撮影日時でタイムラインへ配置")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task {
            let options = PHImageRequestOptions()
            options.deliveryMode = .fastFormat
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: 120, height: 150),
                contentMode: .aspectFill,
                options: options
            ) { img, _ in
                thumb = img
            }
        }
    }

    private func formattedDate(_ date: Date?) -> String {
        guard let date else { return "日時不明" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "yyyy/M/d (E) HH:mm"
        return f.string(from: date)
    }
}
