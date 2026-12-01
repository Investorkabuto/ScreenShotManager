import Foundation
import ImageIO
import SwiftData
import UIKit
import UniformTypeIdentifiers

/// App Group 専用領域への隔離保存・HEIC 高効率圧縮・サムネイル生成を担当
public final class AppGroupStorage: Sendable {
    public static let shared = AppGroupStorage()

    /// Xcode の Signing & Capabilities (App Groups) と一致させること
    public static let appGroupIdentifier = "group.com.investorkabuto.screenshotmanager"

    public struct SavedImageResult: Sendable {
        public let imageFileName: String
        public let thumbnailFileName: String
        public let compressedByteSize: Int
        public let originalByteSize: Int
    }

    private init() {}

    /// App Group 共有コンテナのルートURL（シミュレータや未設定時は Documents へフォールバック）
    public var containerURL: URL {
        if let groupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
        ) {
            return groupURL
        }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// 隔離画像フォルダのURL（写真アプリからは一切見えない領域）
    public var imagesDirectoryURL: URL {
        let dir = containerURL.appendingPathComponent("IsolatedImages", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// 録音フォルダのURL
    public var audioDirectoryURL: URL {
        let dir = containerURL.appendingPathComponent("Audio", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// 録音ファイルのURL
    public func audioURL(named fileName: String) -> URL {
        audioDirectoryURL.appendingPathComponent(fileName)
    }

    /// 録音ファイルを削除する
    public func deleteAudio(named fileName: String?) {
        guard let fileName, !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: audioURL(named: fileName))
    }

    /// 保存済み画像を、長辺が maxPixelSize 以下になるよう縮小しながら読み込む（大きく表示する用）
    public func loadDownsampledImage(named fileName: String, maxPixelSize: Int) -> UIImage? {
        guard !fileName.isEmpty else { return nil }
        let url = imagesDirectoryURL.appendingPathComponent(fileName)
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    /// 共有 SwiftData ModelContainer を構築（本体アプリと ShareExtension で同一ストアを共有）
    public static func makeSharedModelContainer() throws -> ModelContainer {
        let schema = Schema([LogItem.self, LogCategory.self])
        let storeURL = shared.containerURL.appendingPathComponent("ScreenShotManager.store")
        let config = ModelConfiguration(schema: schema, url: storeURL)
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// UIImage を HEIC 高効率圧縮して隔離保存し、軽量サムネイルも同時生成する
    public func saveIsolatedImage(
        _ image: UIImage,
        compressionQuality: CGFloat = 0.75
    ) throws -> SavedImageResult {
        let id = UUID().uuidString
        let imageFileName = "\(id).heic"
        let thumbFileName = "\(id)_thumb.jpg"

        let originalSize = image.pngData()?.count ?? 0

        // 1. HEIC 変換（非対応環境では JPEG にフォールバック）
        let imageData: Data
        if let heicData = encodeHEIC(image: image, quality: compressionQuality) {
            imageData = heicData
        } else if let jpegData = image.jpegData(compressionQuality: compressionQuality) {
            imageData = jpegData
        } else {
            throw NSError(domain: "AppGroupStorage", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "画像のエンコードに失敗しました"
            ])
        }

        let imageURL = imagesDirectoryURL.appendingPathComponent(imageFileName)
        try imageData.write(to: imageURL, options: .atomic)

        // 2. タイムライン高速表示用の軽量サムネイル（長辺 420px）
        let thumbnail = resizeImage(image, maxDimension: 420)
        let thumbData = thumbnail.jpegData(compressionQuality: 0.7) ?? imageData
        let thumbURL = imagesDirectoryURL.appendingPathComponent(thumbFileName)
        try thumbData.write(to: thumbURL, options: .atomic)

        return SavedImageResult(
            imageFileName: imageFileName,
            thumbnailFileName: thumbFileName,
            compressedByteSize: imageData.count,
            originalByteSize: max(originalSize, imageData.count)
        )
    }

    /// 保存済み画像を読み込む
    public func loadImage(named fileName: String) -> UIImage? {
        let url = imagesDirectoryURL.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    /// 画像とサムネイルを削除する
    public func deleteImages(imageFileName: String, thumbnailFileName: String) {
        let fm = FileManager.default
        try? fm.removeItem(at: imagesDirectoryURL.appendingPathComponent(imageFileName))
        try? fm.removeItem(at: imagesDirectoryURL.appendingPathComponent(thumbnailFileName))
    }

    // MARK: - Private Helpers

    private func encodeHEIC(image: UIImage, quality: CGFloat) -> Data? {
        guard let cgImage = image.cgImage else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.heic.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    private func resizeImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
