import Foundation
import SwiftData

/// 記録のアクションステータス（「やること / できた！」）
public enum ActionStatus: String, Codable, CaseIterable, Sendable {
    case todo = "todo"
    case done = "done"

    public var label: String {
        switch self {
        case .todo: return "やること"
        case .done: return "完了"
        }
    }

    public var emoji: String {
        switch self {
        case .todo: return "📌"
        case .done: return "✅"
        }
    }
}

/// 記録元の種別
public enum LogSourceType: String, Codable, CaseIterable, Sendable {
    case screenshot = "screenshot"         // アクションボタン / 背面タップ（App Intents）
    case shareExtension = "shareExtension" // 通常スクショからの共有シート
    case photoImport = "photoImport"       // 写真アプリからの一括取り込み
    case camera = "camera"                 // アプリ内クイックカメラ（メモ写真・レシート等）
    case voice = "voice"                   // 声だけのメモ（画像なし）
}

/// タイムラインの1記録（SwiftData モデル）
@Model
public final class LogItem {
    public var id: UUID
    /// タイムライン・カレンダー表示の基準となる撮影日時
    public var capturedAt: Date
    /// アプリへの登録日時
    public var createdAt: Date
    /// 記録元の種別（RawValue保存）
    public var sourceTypeRaw: String
    /// App Group 専用領域内の HEIC 圧縮画像ファイル名
    public var imageFileName: String
    /// タイムライン高速表示・アーカイブ用の軽量サムネイルファイル名
    public var thumbnailFileName: String
    /// 圧縮後のファイルサイズ（バイト）
    public var compressedByteSize: Int
    /// 圧縮前の推定サイズ（バイト・節約率表示用）
    public var originalByteSize: Int
    /// スマート自動圧縮（アーカイブ）済みフラグ
    public var isArchivedImage: Bool
    /// 音声文字起こし・手入力メモ
    public var voiceMemoText: String
    /// Vision OCR 抽出テキスト（Phase 2）
    public var ocrText: String?
    /// 旧バージョンのカテゴリー名（移行用）。新しい記録では空文字。
    /// 現在のカテゴリーは `category` を使う。
    public var categoryName: String
    /// カテゴリー（nil は「未分類」）
    public var category: LogCategory?
    /// アクションステータス（RawValue保存）
    public var actionStatusRaw: String
    /// ピン留め（お気に入り・自動圧縮対象外）
    public var isPinned: Bool
    /// 撮影時または MapKit 解決済みの位置情報（任意）
    public var latitude: Double?
    public var longitude: Double?
    public var placeName: String?
    /// レシート等から抽出したゆるい金額メモ（任意・Phase 3）
    public var extractedAmountYen: Int?
    /// PhotoKit 取り込み時の重複防止識別子
    public var sourceAssetIdentifier: String?
    /// 録音ファイル名（App Group の Audio フォルダ内・AAC）。録音がなければ nil
    public var audioFileName: String?
    /// 録音の長さ（秒）
    public var audioDuration: Double?

    public init(
        id: UUID = UUID(),
        capturedAt: Date = Date(),
        createdAt: Date = Date(),
        sourceType: LogSourceType = .screenshot,
        imageFileName: String,
        thumbnailFileName: String,
        compressedByteSize: Int = 0,
        originalByteSize: Int = 0,
        isArchivedImage: Bool = false,
        voiceMemoText: String = "",
        ocrText: String? = nil,
        category: LogCategory? = nil,
        actionStatus: ActionStatus = .todo,
        isPinned: Bool = false,
        latitude: Double? = nil,
        longitude: Double? = nil,
        placeName: String? = nil,
        extractedAmountYen: Int? = nil,
        sourceAssetIdentifier: String? = nil,
        audioFileName: String? = nil,
        audioDuration: Double? = nil
    ) {
        self.id = id
        self.capturedAt = capturedAt
        self.createdAt = createdAt
        self.sourceTypeRaw = sourceType.rawValue
        self.imageFileName = imageFileName
        self.thumbnailFileName = thumbnailFileName
        self.compressedByteSize = compressedByteSize
        self.originalByteSize = originalByteSize
        self.isArchivedImage = isArchivedImage
        self.voiceMemoText = voiceMemoText
        self.ocrText = ocrText
        self.categoryName = ""
        self.category = category
        self.actionStatusRaw = actionStatus.rawValue
        self.isPinned = isPinned
        self.latitude = latitude
        self.longitude = longitude
        self.placeName = placeName
        self.extractedAmountYen = extractedAmountYen
        self.sourceAssetIdentifier = sourceAssetIdentifier
        self.audioFileName = audioFileName
        self.audioDuration = audioDuration
    }

    public var actionStatus: ActionStatus {
        get { ActionStatus(rawValue: actionStatusRaw) ?? .todo }
        set { actionStatusRaw = newValue.rawValue }
    }

    /// 画像のない記録（声だけのメモ）
    public var isVoiceOnly: Bool {
        imageFileName.isEmpty
    }

    /// 再生できる録音があるか
    public var hasAudio: Bool {
        !(audioFileName ?? "").isEmpty
    }

    public var sourceType: LogSourceType {
        get { LogSourceType(rawValue: sourceTypeRaw) ?? .screenshot }
        set { sourceTypeRaw = newValue.rawValue }
    }
}
