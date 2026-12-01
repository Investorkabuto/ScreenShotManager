import AppIntents
import SwiftData
import UIKit

/// アクションボタン / 背面タップの iOS ショートカットから呼び出す App Intent
/// ショートカット例: 「スクリーンショットを撮る」→「ScreenShotManagerに記録する」
struct CaptureScreenshotIntent: AppIntent {
    static var title: LocalizedStringResource = "スクリーンショットを記録"
    static var description = IntentDescription(
        "写真フォルダを汚さずに、スクリーンショットを ScreenShotManager のタイムラインへ直接保存します。"
    )
    static var openAppWhenRun: Bool = true

    @Parameter(
        title: "スクリーンショット画像",
        supportedTypeIdentifiers: ["public.image"]
    )
    var imageFile: IntentFile

    @Parameter(title: "メモ（任意）")
    var memo: String?

    @Parameter(title: "カテゴリー", default: "開発・仕事")
    var categoryName: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let uiImage = UIImage(data: imageFile.data) else {
            return .result(dialog: "画像を読み込めませんでした。")
        }

        let saved = try AppGroupStorage.shared.saveIsolatedImage(uiImage)
        let container = try AppGroupStorage.makeSharedModelContainer()
        let context = ModelContext(container)

        let item = LogItem(
            capturedAt: Date(),
            sourceType: .screenshot,
            imageFileName: saved.imageFileName,
            thumbnailFileName: saved.thumbnailFileName,
            compressedByteSize: saved.compressedByteSize,
            originalByteSize: saved.originalByteSize,
            voiceMemoText: memo ?? "",
            categoryName: categoryName,
            actionStatus: .todo
        )
        context.insert(item)
        try context.save()

        return .result(dialog: "写真フォルダを汚さずタイムラインに保存しました。")
    }
}

/// ショートカットアプリに自動で候補表示する AppShortcutsProvider
struct ScreenShotManagerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureScreenshotIntent(),
            phrases: [
                "\(.applicationName)でスクリーンショットを記録",
                "\(.applicationName)に保存"
            ],
            shortTitle: "スクショを記録",
            systemImageName: "camera.viewfinder"
        )
    }
}
