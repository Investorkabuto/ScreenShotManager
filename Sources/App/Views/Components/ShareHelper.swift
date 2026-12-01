import Photos
import SwiftUI
import UIKit

/// X / Instagram 共有シート（カメラロール非保存）・画像コピー・1枚書き出しのヘルパー
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

enum ExternalShareHelper {
    /// 画像をクリップボードへコピー（X / LINE / Slack 等へのペースト添付用・写真フォルダ非保存）
    static func copyImageToClipboard(_ image: UIImage) {
        UIPasteboard.general.image = image
    }

    /// 音声メモのテキストをクリップボードへコピー（X投稿の下書き補助用）
    static func copyTextToClipboard(_ text: String) {
        UIPasteboard.general.string = text
    }

    /// 必要な1枚だけを写真アプリへ書き出す（フォールバック用）
    static func saveSingleImageToPhotoLibrary(_ image: UIImage) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
    }
}
