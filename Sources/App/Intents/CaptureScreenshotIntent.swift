import AppIntents
import SwiftData
import UIKit

/// アクションボタン / 背面タップの iOS ショートカットから呼び出すメイン App Intent
/// アプリ内「設定 → アクションボタンの動作」に応じて 1案(即音声シート) / 2案(3択メニュー) / 3案(即保存) を自動切替
struct CaptureScreenshotIntent: AppIntent {
    static var title: LocalizedStringResource = "スクリーンショットを記録"
    static var description = IntentDescription(
        "写真フォルダを汚さず、設定メニューで選んだ動作（即音声メモ / 3択メニュー / 即保存）で記録します。"
    )
    static var openAppWhenRun: Bool {
        AppPreferences.shared.actionButtonBehavior != .screenshotSilent
    }

    @Parameter(
        title: "スクリーンショット画像",
        supportedTypeIdentifiers: ["public.image"]
    )
    var imageFile: IntentFile

    @Parameter(title: "メモ（任意）")
    var memo: String?

    /// カテゴリー名。アプリに同じ名前のカテゴリーがなければ「未分類」になる。
    @Parameter(title: "カテゴリー名（任意）")
    var categoryName: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let uiImage = UIImage(data: imageFile.data) else {
            return .result(dialog: "画像を読み込めませんでした。")
        }

        let behavior = AppPreferences.shared.actionButtonBehavior

        switch behavior {
        case .screenshotWithVoice:
            AppPreferences.shared.setPendingAction(.quickVoiceCapture, tempImage: uiImage)
            return .result(dialog: "音声メモ画面を開きます。")

        case .choiceMenu:
            AppPreferences.shared.setPendingAction(.choiceMenu, tempImage: uiImage)
            return .result(dialog: "記録メニューを開きます。")

        case .screenshotSilent:
            let saved = try AppGroupStorage.shared.saveIsolatedImage(uiImage)
            let ocrText = await OCRService.recognizeText(from: uiImage)
            let container = try AppGroupStorage.makeSharedModelContainer()
            let context = ModelContext(container)
            CategoryStore.prepare(in: context)
            let category = categoryName.flatMap { CategoryStore.find(named: $0, in: context) }

            let item = LogItem(
                capturedAt: Date(),
                sourceType: .screenshot,
                imageFileName: saved.imageFileName,
                thumbnailFileName: saved.thumbnailFileName,
                compressedByteSize: saved.compressedByteSize,
                originalByteSize: saved.originalByteSize,
                voiceMemoText: memo ?? "",
                ocrText: ocrText,
                category: category,
                actionStatus: .todo,
                extractedAmountYen: ocrText.flatMap { OCRService.extractApproximateYenAmount(from: $0) }
            )
            context.insert(item)
            try context.save()
            return .result(dialog: "写真フォルダを汚さずタイムラインに保存しました。")
        }
    }
}

/// 単体ショートカット用: アプリ内カメラを直接起動
struct OpenQuickCameraIntent: AppIntent {
    static var title: LocalizedStringResource = "メモ写真カメラを起動"
    static var description = IntentDescription("写真フォルダに保存せず、メモ写真やレシートを撮影します。")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppPreferences.shared.setPendingAction(.quickCamera)
        return .result()
    }
}

/// 単体ショートカット用: 音声メモ入力を直接起動
struct OpenVoiceMemoIntent: AppIntent {
    static var title: LocalizedStringResource = "音声メモを記録"
    static var description = IntentDescription("思いついたことを録音＆文字起こししてタイムラインに記録します。")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppPreferences.shared.setPendingAction(.voiceOnly)
        return .result()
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
        AppShortcut(
            intent: OpenQuickCameraIntent(),
            phrases: ["\(.applicationName)でメモ写真を撮る"],
            shortTitle: "メモ写真を撮る",
            systemImageName: "camera.fill"
        )
        AppShortcut(
            intent: OpenVoiceMemoIntent(),
            phrases: ["\(.applicationName)で音声メモを残す"],
            shortTitle: "音声メモを残す",
            systemImageName: "mic.fill"
        )
    }
}
