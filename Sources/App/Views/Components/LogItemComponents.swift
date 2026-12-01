import SwiftData
import SwiftUI
import UIKit

// MARK: - サムネイル

/// サムネイル画像のメモリキャッシュ（スクロールのたびにディスクから読み直さない）
final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 300
    }

    func image(named fileName: String) -> UIImage? {
        guard !fileName.isEmpty else { return nil }
        let key = fileName as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = AppGroupStorage.shared.loadImage(named: fileName) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    func remove(_ fileName: String) {
        cache.removeObject(forKey: fileName as NSString)
    }
}

/// 記録のサムネイル（画像がない場合はグレーの枠に写真アイコン）
struct LogThumbnail: View {
    let fileName: String
    var width: CGFloat = 64
    var height: CGFloat = 88
    var cornerRadius: CGFloat = 8

    var body: some View {
        Group {
            if let image = ThumbnailCache.shared.image(named: fileName) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(AppTheme.fill)
                    .overlay {
                        // 画像のない記録（声だけのメモ）は波形のアイコン
                        Image(systemName: fileName.isEmpty ? "waveform" : "photo")
                            .foregroundStyle(fileName.isEmpty ? AppTheme.accent : Color.secondary)
                    }
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }
}

// MARK: - カテゴリー表示

/// カテゴリーのアイコンを角丸の薄い緑の背景に載せたもの
struct CategoryTile: View {
    let iconName: String
    var size: CGFloat = 30
    var isMuted: Bool = false

    var body: some View {
        Image(systemName: iconName)
            .font(.system(size: size * 0.5, weight: .medium))
            .foregroundStyle(isMuted ? Color.secondary : AppTheme.accent)
            .frame(width: size, height: size)
            .background(isMuted ? AppTheme.fill : AppTheme.accentSoft, in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }
}

/// 「アイコン＋カテゴリー名」の小さなラベル（カードの上部などに使う）
struct CategoryInlineLabel: View {
    let category: LogCategory?

    var body: some View {
        Label {
            Text(category?.name ?? "未分類")
        } icon: {
            Image(systemName: category?.iconName ?? CategoryIcon.uncategorized)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .labelStyle(.titleAndIcon)
        .lineLimit(1)
    }
}

// MARK: - 記録の操作（共有・メニュー・削除）

enum LogItemActions {
    /// 記録と画像ファイルを削除する
    @MainActor
    static func delete(_ item: LogItem, in context: ModelContext) {
        AudioPlaybackController.shared.stopIfPlaying(item.audioFileName)
        AppGroupStorage.shared.deleteAudio(named: item.audioFileName)
        ThumbnailCache.shared.remove(item.thumbnailFileName)
        AppGroupStorage.shared.deleteImages(
            imageFileName: item.imageFileName,
            thumbnailFileName: item.thumbnailFileName
        )
        context.delete(item)
        try? context.save()
    }

    static func fullImage(for item: LogItem) -> UIImage? {
        guard !item.isVoiceOnly else { return nil }
        return AppGroupStorage.shared.loadImage(named: item.imageFileName)
            ?? ThumbnailCache.shared.image(named: item.thumbnailFileName)
    }
}

/// カード下部の「ピン・共有・…」ボタン群
///
/// 「…」メニューには画像のコピー、写真アプリへの保存、カテゴリーの変更、削除を入れる。
/// 削除は確認を1回はさむ。
struct LogItemActionButtons: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\LogCategory.sortOrder), SortDescriptor(\LogCategory.createdAt)])
    private var categories: [LogCategory]

    @Bindable var item: LogItem
    var showsPin: Bool = true
    /// アイコンの色（緑の音声カードの上では白にする）
    var iconColor: Color = .secondary

    @State private var showShareSheet = false
    @State private var confirmDelete = false
    @State private var toastText: String?

    var body: some View {
        HStack(spacing: 16) {
            if let toastText {
                Text(toastText)
                    .font(.caption.bold())
                    .foregroundStyle(AppTheme.accent)
                    .transition(.opacity)
            }

            if showsPin {
                Button {
                    item.isPinned.toggle()
                } label: {
                    Image(systemName: item.isPinned ? "star.fill" : "star")
                        .foregroundStyle(item.isPinned ? AppTheme.pin : iconColor)
                }
                .accessibilityLabel(item.isPinned ? "ピン留めを外す" : "ピン留めする")
            }

            Button {
                if !item.voiceMemoText.isEmpty {
                    ExternalShareHelper.copyTextToClipboard(item.voiceMemoText)
                }
                showShareSheet = true
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .foregroundStyle(iconColor)
            }
            .accessibilityLabel("共有")

            Menu {
                if !item.isVoiceOnly {
                Button {
                    if let image = LogItemActions.fullImage(for: item) {
                        ExternalShareHelper.copyImageToClipboard(image)
                        showToast("コピーしました")
                    }
                } label: {
                    Label("画像をコピー", systemImage: "doc.on.doc")
                }

                Button {
                    guard let image = LogItemActions.fullImage(for: item) else { return }
                    Task {
                        do {
                            try await ExternalShareHelper.saveSingleImageToPhotoLibrary(image)
                            showToast("写真に保存しました")
                        } catch {
                            showToast("保存できませんでした")
                        }
                    }
                } label: {
                    Label("写真アプリに保存", systemImage: "square.and.arrow.down")
                }
                }

                Menu {
                    Picker("カテゴリー", selection: categoryBinding) {
                        ForEach(categories) { category in
                            Label(category.name, systemImage: category.iconName)
                                .tag(Optional(category.id))
                        }
                        Label("未分類", systemImage: CategoryIcon.uncategorized)
                            .tag(UUID?.none)
                    }
                } label: {
                    Label("カテゴリーを変更", systemImage: "folder")
                }

                Divider()

                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("削除…", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(iconColor)
                    .frame(width: 28, height: 24)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("その他の操作")
        }
        .font(.system(size: 16))
        .buttonStyle(.plain)
        .confirmationDialog(
            "この記録と画像を削除します。この操作は取り消せません。",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("削除", role: .destructive) {
                LogItemActions.delete(item, in: modelContext)
            }
            Button("キャンセル", role: .cancel) {}
        }
        .sheet(isPresented: $showShareSheet) {
            let shareItems = shareContents
            if !shareItems.isEmpty {
                ActivityShareSheet(items: shareItems)
            }
        }
    }

    /// 共有する内容（画像・文字起こし・録音ファイル）
    private var shareContents: [Any] {
        var contents: [Any] = []
        if let image = LogItemActions.fullImage(for: item) { contents.append(image) }
        if !item.voiceMemoText.isEmpty { contents.append(item.voiceMemoText) }
        if item.isVoiceOnly, let audio = item.audioFileName, !audio.isEmpty {
            contents.append(AppGroupStorage.shared.audioURL(named: audio))
        }
        return contents
    }

    private var categoryBinding: Binding<UUID?> {
        Binding(
            get: { item.category?.id },
            set: { newID in
                item.category = categories.first { $0.id == newID }
                try? modelContext.save()
            }
        )
    }

    private func showToast(_ message: String) {
        withAnimation { toastText = message }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { toastText = nil }
        }
    }
}

/// 「やること／完了」を切り替える小さなボタン
struct StatusToggleButton: View {
    @Bindable var item: LogItem

    var body: some View {
        let isDone = item.actionStatus == .done
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                item.actionStatus = isDone ? .todo : .done
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isDone ? "checkmark.circle" : "circle")
                Text(isDone ? "完了" : "やること")
            }
            .font(.caption.weight(.semibold))
            .padding(.leading, 7)
            .padding(.trailing, 10)
            .frame(height: 26)
            .foregroundStyle(isDone ? AppTheme.accent : Color.secondary)
            .background(isDone ? AppTheme.accentSoft : Color.clear, in: Capsule())
            .overlay {
                if !isDone {
                    Capsule().strokeBorder(Color(.separator), lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isDone ? "完了。タップでやることに戻す" : "やること。タップで完了にする")
    }
}
