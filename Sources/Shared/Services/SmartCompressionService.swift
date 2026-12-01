import Foundation
import SwiftData

/// 一定期間経過した未ピン留め画像の元HEICを削除し、サムネイル＋音声メモ＋OCRテキストだけを残して容量を大幅節約するサービス
public enum SmartCompressionService {
    public struct CompressionReport: Sendable {
        public let archivedCount: Int
        public let savedBytes: Int
    }

    @MainActor
    public static func archiveOldUnpinnedItems(
        in context: ModelContext,
        olderThanDays days: Int
    ) -> CompressionReport {
        guard let cutoffDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) else {
            return CompressionReport(archivedCount: 0, savedBytes: 0)
        }

        let descriptor = FetchDescriptor<LogItem>(
            predicate: #Predicate { item in
                !item.isPinned && !item.isArchivedImage && item.capturedAt < cutoffDate
            }
        )

        guard let targets = try? context.fetch(descriptor), !targets.isEmpty else {
            return CompressionReport(archivedCount: 0, savedBytes: 0)
        }

        let fm = FileManager.default
        let dir = AppGroupStorage.shared.imagesDirectoryURL
        var count = 0
        var totalSaved = 0

        for item in targets {
            guard !item.imageFileName.isEmpty, !item.thumbnailFileName.isEmpty else { continue }
            let fullURL = dir.appendingPathComponent(item.imageFileName)
            let thumbURL = dir.appendingPathComponent(item.thumbnailFileName)
            guard fm.fileExists(atPath: thumbURL.path) else { continue }

            let beforeSize = item.compressedByteSize
            try? fm.removeItem(at: fullURL)

            let thumbSize = (try? fm.attributesOfItem(atPath: thumbURL.path)[.size] as? Int) ?? 0
            item.imageFileName = item.thumbnailFileName
            item.compressedByteSize = thumbSize
            item.isArchivedImage = true

            totalSaved += max(0, beforeSize - thumbSize)
            count += 1
        }

        try? context.save()
        return CompressionReport(archivedCount: count, savedBytes: totalSaved)
    }
}
