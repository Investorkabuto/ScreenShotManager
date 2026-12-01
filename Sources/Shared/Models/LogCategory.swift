import Foundation
import SwiftData

/// ユーザーが編集できるカテゴリー（SwiftData モデル）
///
/// 記録（`LogItem`）とは名前ではなく関連（リレーション）で結び付くため、
/// 名前やアイコンを変えても記録との対応は崩れない。
/// カテゴリーを削除すると、そのカテゴリーの記録は「未分類」（`category == nil`）になる。
@Model
public final class LogCategory {
    public var id: UUID
    public var name: String
    /// SF Symbols 名
    public var iconName: String
    /// ☰ メニュー・編集画面での表示順（小さいほど上）
    public var sortOrder: Int
    /// 初期カテゴリーのキー（ユーザーが追加したカテゴリーは nil）
    public var presetKey: String?
    public var createdAt: Date

    @Relationship(deleteRule: .nullify, inverse: \LogItem.category)
    public var items: [LogItem]? = []

    public init(
        id: UUID = UUID(),
        name: String,
        iconName: String,
        sortOrder: Int,
        presetKey: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.sortOrder = sortOrder
        self.presetKey = presetKey
        self.createdAt = createdAt
    }
}
