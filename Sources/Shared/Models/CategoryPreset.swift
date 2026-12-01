import Foundation

/// 初期カテゴリーの定義。初回起動時に `LogCategory` として登録され、
/// 「初期カテゴリーに戻す」でもこの内容に戻す。
public struct CategoryPreset: Identifiable, Hashable, Sendable {
    /// 初期カテゴリーを識別するキー（名前を変更しても変わらない）
    public let key: String
    public let name: String
    /// SF Symbols 名
    public let iconName: String

    public var id: String { key }

    public init(key: String, name: String, iconName: String) {
        self.key = key
        self.name = name
        self.iconName = iconName
    }

    public static let defaults: [CategoryPreset] = [
        CategoryPreset(key: "work", name: "開発・仕事", iconName: "laptopcomputer"),
        CategoryPreset(key: "idea", name: "UI・アイデア", iconName: "lightbulb"),
        CategoryPreset(key: "place", name: "場所・お店", iconName: "cup.and.saucer"),
        CategoryPreset(key: "shopping", name: "買い物", iconName: "bag"),
        CategoryPreset(key: "readLater", name: "あとで読む", iconName: "book"),
        CategoryPreset(key: "receipt", name: "レシート", iconName: "doc.text")
    ]

    /// 旧バージョンで絵文字付きの名前を保存していた場合の対応表（移行用）
    static let legacyNames: [String: String] = Dictionary(
        uniqueKeysWithValues: defaults.map { ($0.name, $0.key) }
    )
}

/// カテゴリーに選べるアイコン（SF Symbols）
public enum CategoryIcon {
    public static let choices: [String] = [
        "laptopcomputer", "lightbulb", "cup.and.saucer", "bag", "book",
        "doc.text", "airplane", "heart", "house", "chevron.left.forwardslash.chevron.right",
        "music.note", "fork.knife", "tag", "calendar", "pills",
        "cart", "star", "person.2", "gamecontroller", "figure.run"
    ]

    /// 未分類
    public static let uncategorized = "tray"
    /// すべて
    public static let all = "square.grid.2x2"
    /// 不明なアイコン名のときの代わり
    public static let fallback = "tag"

    public static func validated(_ name: String) -> String {
        choices.contains(name) ? name : fallback
    }
}
