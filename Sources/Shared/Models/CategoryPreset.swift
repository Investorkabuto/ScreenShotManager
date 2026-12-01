import Foundation

/// デフォルトのカテゴリー定義（将来的にユーザーカスタマイズ可能）
public struct CategoryPreset: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let icon: String

    public init(name: String, icon: String) {
        self.id = name
        self.name = name
        self.icon = icon
    }

    public static let allFilterName = "すべて"

    public static let defaults: [CategoryPreset] = [
        CategoryPreset(name: "開発・仕事", icon: "💻"),
        CategoryPreset(name: "UI・アイデア", icon: "💡"),
        CategoryPreset(name: "場所・お店", icon: "☕"),
        CategoryPreset(name: "買い物", icon: "🛍️"),
        CategoryPreset(name: "あとで読む", icon: "📖"),
        CategoryPreset(name: "レシート", icon: "🧾")
    ]

    public static var defaultCategory: CategoryPreset {
        defaults[0]
    }

    public static func icon(for categoryName: String) -> String {
        if categoryName == allFilterName { return "🌈" }
        return defaults.first(where: { $0.name == categoryName })?.icon ?? "🏷️"
    }
}
