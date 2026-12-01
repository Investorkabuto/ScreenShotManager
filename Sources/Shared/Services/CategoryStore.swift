import Foundation
import SwiftData

/// カテゴリーの初期登録・移行・並べ替え・削除などをまとめた処理
public enum CategoryStore {
    /// 表示順に並べたカテゴリー一覧
    public static func fetchAll(in context: ModelContext) -> [LogCategory] {
        let descriptor = FetchDescriptor<LogCategory>(
            sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    /// カテゴリーが1つもなければ初期カテゴリーを登録し、旧バージョンの記録を移行する。
    /// 本体アプリ・Share Extension・App Intent のどこから最初に呼ばれても安全。
    public static func prepare(in context: ModelContext) {
        var categories = fetchAll(in: context)
        if categories.isEmpty {
            for (index, preset) in CategoryPreset.defaults.enumerated() {
                let category = LogCategory(
                    name: preset.name,
                    iconName: preset.iconName,
                    sortOrder: index,
                    presetKey: preset.key
                )
                context.insert(category)
                categories.append(category)
            }
        }
        migrateLegacyItems(in: context, categories: &categories)
        try? context.save()
    }

    /// 旧バージョンの `categoryName`（文字列）を `category`（関連）に移す
    private static func migrateLegacyItems(in context: ModelContext, categories: inout [LogCategory]) {
        let descriptor = FetchDescriptor<LogItem>(
            predicate: #Predicate { $0.categoryName != "" }
        )
        guard let legacyItems = try? context.fetch(descriptor), !legacyItems.isEmpty else { return }

        for item in legacyItems {
            let legacyName = item.categoryName
            if item.category == nil {
                if let match = categories.first(where: { $0.name == legacyName }) {
                    item.category = match
                } else if let key = CategoryPreset.legacyNames[legacyName],
                          let match = categories.first(where: { $0.presetKey == key }) {
                    item.category = match
                } else {
                    // 初期カテゴリーにない名前は、ユーザーのカテゴリーとして作り直す
                    let created = LogCategory(
                        name: legacyName,
                        iconName: CategoryIcon.fallback,
                        sortOrder: (categories.map(\.sortOrder).max() ?? -1) + 1
                    )
                    context.insert(created)
                    categories.append(created)
                    item.category = created
                }
            }
            item.categoryName = ""
        }
    }

    /// 名前で探す（App Intent などから）
    public static func find(named name: String, in context: ModelContext) -> LogCategory? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return fetchAll(in: context).first { $0.name == trimmed }
    }

    /// 同じ名前のカテゴリーがすでにあるか
    public static func nameExists(_ name: String, excluding: LogCategory?, in context: ModelContext) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return fetchAll(in: context).contains { $0.name == trimmed && $0.id != excluding?.id }
    }

    /// 新しいカテゴリーを末尾に追加する
    @discardableResult
    public static func add(name: String, iconName: String, in context: ModelContext) -> LogCategory {
        let last = fetchAll(in: context).map(\.sortOrder).max() ?? -1
        let category = LogCategory(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            iconName: CategoryIcon.validated(iconName),
            sortOrder: last + 1
        )
        context.insert(category)
        try? context.save()
        return category
    }

    /// 並べ替え結果をそのまま sortOrder に反映する
    public static func applyOrder(_ ordered: [LogCategory], in context: ModelContext) {
        for (index, category) in ordered.enumerated() where category.sortOrder != index {
            category.sortOrder = index
        }
        try? context.save()
    }

    /// カテゴリーを削除する。記録は `destination` に移す（nil なら未分類）。
    public static func delete(_ category: LogCategory, movingItemsTo destination: LogCategory?, in context: ModelContext) {
        for item in category.items ?? [] {
            item.category = destination
        }
        context.delete(category)
        try? context.save()
        applyOrder(fetchAll(in: context), in: context)
    }

    /// 初期カテゴリーの名前・アイコンを元に戻し、削除したものを復活させる。
    /// ユーザーが追加したカテゴリーと記録はそのまま残す。
    public static func restorePresets(in context: ModelContext) {
        var categories = fetchAll(in: context)
        for preset in CategoryPreset.defaults {
            if let existing = categories.first(where: { $0.presetKey == preset.key }) {
                existing.name = preset.name
                existing.iconName = preset.iconName
            } else {
                let restored = LogCategory(
                    name: preset.name,
                    iconName: preset.iconName,
                    sortOrder: -1,
                    presetKey: preset.key
                )
                context.insert(restored)
                categories.append(restored)
            }
        }
        // 初期カテゴリーを元の順で先頭に、追加したカテゴリーはその後ろに今の順のまま並べる
        let presetOrder = CategoryPreset.defaults.map(\.key)
        let presets = categories
            .filter { $0.presetKey != nil }
            .sorted { (presetOrder.firstIndex(of: $0.presetKey!) ?? 0) < (presetOrder.firstIndex(of: $1.presetKey!) ?? 0) }
        let custom = categories
            .filter { $0.presetKey == nil }
            .sorted { $0.sortOrder < $1.sortOrder }
        applyOrder(presets + custom, in: context)
    }
}
