import SwiftData
import SwiftUI

/// カテゴリーの編集画面（☰ メニューと設定タブから開く）
///
/// 追加・名前とアイコンの変更・並べ替え・削除・初期カテゴリーに戻す。
/// Apple Intelligence が使える端末では、未分類の記録から新しいカテゴリーを提案する。
struct CategoryEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\LogCategory.sortOrder), SortDescriptor(\LogCategory.createdAt)])
    private var categories: [LogCategory]
    @Query private var allItems: [LogItem]

    @State private var editingTarget: CategoryFormTarget?
    /// シートを閉じてから実行する削除（表示中のカテゴリーを消さないため）
    @State private var pendingDeletion: (category: LogCategory, destination: LogCategory?)?
    @State private var confirmRestore = false
    @State private var suggestionState: SuggestionState = .idle

    private enum SuggestionState: Equatable {
        case idle
        case loading
        case ready(CategoryClassifier.NewCategorySuggestion)
        case nothing
        case dismissed
        case created(String)
    }

    private var uncategorizedItems: [LogItem] {
        allItems.filter { $0.category == nil }
    }

    var body: some View {
        let counts = Dictionary(grouping: allItems, by: { $0.category?.id }).mapValues(\.count)

        List {
            Section {
                ForEach(categories) { category in
                    Button {
                        editingTarget = .existing(category)
                    } label: {
                        HStack(spacing: 12) {
                            CategoryTile(iconName: category.iconName, size: 30)
                            Text(category.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(counts[category.id] ?? 0)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .accessibilityHint("名前とアイコンを編集")
                }
                .onMove(perform: move)
            } header: {
                Text("表示順")
            } footer: {
                Text("長押しして上下にドラッグすると並べ替えられます。")
            }

            Section {
                HStack(spacing: 12) {
                    CategoryTile(iconName: CategoryIcon.uncategorized, size: 30, isMuted: true)
                    Text("未分類")
                    Spacer()
                    Text("\(counts[nil] ?? 0)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            } footer: {
                Text("「未分類」は削除できません。カテゴリーを削除したときの移し先になります。")
            }

            Section {
                Button {
                    editingTarget = .new
                } label: {
                    Label("カテゴリーを追加", systemImage: "plus")
                }
            }

            suggestionSection

            Section {
                Button("初期カテゴリーに戻す") {
                    confirmRestore = true
                }
            } footer: {
                Text("変更・削除した最初の6つのカテゴリーを元に戻します。自分で追加したカテゴリーと記録はそのまま残ります。")
            }
        }
        .tint(AppTheme.accent)
        .navigationTitle("カテゴリー")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editingTarget = .new
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("カテゴリーを追加")
            }
        }
        .sheet(item: $editingTarget, onDismiss: performPendingDeletion) { target in
            CategoryFormSheet(target: target) { category, destination in
                pendingDeletion = (category, destination)
            }
        }
        .confirmationDialog(
            "最初の6つのカテゴリーの名前・アイコンを元に戻し、削除したものを復活させます。",
            isPresented: $confirmRestore,
            titleVisibility: .visible
        ) {
            Button("元に戻す") {
                CategoryStore.restorePresets(in: modelContext)
            }
            Button("キャンセル", role: .cancel) {}
        }
        .task(id: uncategorizedItems.map(\.id)) {
            await loadSuggestionIfNeeded()
        }
    }

    // MARK: - Apple Intelligence の提案

    @ViewBuilder
    private var suggestionSection: some View {
        if CategoryClassifier.isAvailable {
            switch suggestionState {
            case .loading:
                Section("Apple Intelligence の提案") {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("未分類の記録を見ています…")
                            .foregroundStyle(.secondary)
                    }
                }
            case .ready(let suggestion):
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("新しいカテゴリー", systemImage: "sparkles")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)
                        HStack(spacing: 8) {
                            CategoryTile(iconName: suggestion.iconName, size: 28)
                            Text("「\(suggestion.name)」を作りませんか？")
                                .font(.body.weight(.semibold))
                        }
                        Text("未分類の \(suggestion.itemIDs.count) 件が当てはまりそうです。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            Button("作成して \(suggestion.itemIDs.count) 件を移す") {
                                accept(suggestion)
                            }
                            .buttonStyle(.borderedProminent)
                            Button("今はしない") {
                                suggestionState = .dismissed
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.top, 2)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Apple Intelligence の提案")
                } footer: {
                    Text("提案は端末の中だけで作られ、承認したときだけ登録されます。")
                }
            case .created(let name):
                Section("Apple Intelligence の提案") {
                    Text("「\(name)」を作成し、記録を移しました。")
                        .foregroundStyle(.secondary)
                }
            case .idle, .nothing, .dismissed:
                EmptyView()
            }
        } else {
            Section("Apple Intelligence の提案") {
                Text("この iPhone では Apple Intelligence を使えないため、新しいカテゴリーの提案は表示されません。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func loadSuggestionIfNeeded() async {
        guard CategoryClassifier.isAvailable else { return }
        switch suggestionState {
        case .dismissed, .created: return
        default: break
        }
        let targets = uncategorizedItems.map { item in
            (id: item.id, input: CategoryClassifier.Input(
                memo: item.voiceMemoText,
                ocrText: item.ocrText ?? "",
                placeName: item.placeName ?? ""
            ))
        }
        guard targets.count >= 2 else {
            suggestionState = .nothing
            return
        }
        suggestionState = .loading
        let names = categories.map(\.name)
        if let suggestion = await CategoryClassifier.suggestNewCategory(from: targets, existingNames: names) {
            suggestionState = .ready(suggestion)
        } else {
            suggestionState = .nothing
        }
    }

    private func accept(_ suggestion: CategoryClassifier.NewCategorySuggestion) {
        let created = CategoryStore.add(name: suggestion.name, iconName: suggestion.iconName, in: modelContext)
        let ids = Set(suggestion.itemIDs)
        for item in allItems where ids.contains(item.id) && item.category == nil {
            item.category = created
        }
        try? modelContext.save()
        suggestionState = .created(suggestion.name)
    }

    private func performPendingDeletion() {
        guard let pending = pendingDeletion else { return }
        pendingDeletion = nil
        CategoryStore.delete(pending.category, movingItemsTo: pending.destination, in: modelContext)
    }

    // MARK: - 並べ替え

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = categories
        ordered.move(fromOffsets: source, toOffset: destination)
        CategoryStore.applyOrder(ordered, in: modelContext)
    }
}

// MARK: - 追加・編集シート

enum CategoryFormTarget: Identifiable {
    case new
    case existing(LogCategory)

    var id: String {
        switch self {
        case .new: return "new"
        case .existing(let category): return category.id.uuidString
        }
    }
}

struct CategoryFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\LogCategory.sortOrder), SortDescriptor(\LogCategory.createdAt)])
    private var categories: [LogCategory]

    let target: CategoryFormTarget
    /// 削除を選んだとき。実際の削除はシートが閉じてから呼び出し元で行う。
    let onRequestDelete: (LogCategory, LogCategory?) -> Void

    @State private var name: String = ""
    @State private var iconName: String = CategoryIcon.fallback
    @State private var confirmDelete = false
    @FocusState private var isNameFocused: Bool

    private var editingCategory: LogCategory? {
        if case .existing(let category) = target { return category }
        return nil
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isDuplicate: Bool {
        categories.contains { $0.name == trimmedName && $0.id != editingCategory?.id }
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !isDuplicate && trimmedName != "未分類"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        CategoryTile(iconName: iconName, size: 52)
                        TextField("カテゴリー名", text: $name)
                            .font(.title3.weight(.semibold))
                            .focused($isNameFocused)
                            .submitLabel(.done)
                    }
                    .padding(.vertical, 4)
                } footer: {
                    if isDuplicate {
                        Text("同じ名前のカテゴリーがすでにあります。")
                            .foregroundStyle(.red)
                    } else if trimmedName == "未分類" {
                        Text("「未分類」は使えません。")
                            .foregroundStyle(.red)
                    }
                }

                Section("アイコン") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                        ForEach(CategoryIcon.choices, id: \.self) { icon in
                            let isSelected = icon == iconName
                            Button {
                                iconName = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.system(size: 20))
                                    .frame(maxWidth: .infinity)
                                    .aspectRatio(1, contentMode: .fit)
                                    .foregroundStyle(isSelected ? AppTheme.onAccent : Color.secondary)
                                    .background(isSelected ? AppTheme.accent : AppTheme.fill, in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(icon)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                }

                if let category = editingCategory {
                    Section {
                        Button("カテゴリーを削除", role: .destructive) {
                            confirmDelete = true
                        }
                    } footer: {
                        Text("このカテゴリーの記録は \(category.items?.count ?? 0) 件です。削除するときに移し先を選べます。記録は削除されません。")
                    }
                }
            }
            .navigationTitle(editingCategory == nil ? "新しいカテゴリー" : "カテゴリーを編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .confirmationDialog(deleteTitle, isPresented: $confirmDelete, titleVisibility: .visible) {
                if let category = editingCategory {
                    if (category.items?.count ?? 0) == 0 {
                        Button("削除", role: .destructive) { delete(category, moveTo: nil) }
                    } else {
                        Button("未分類に移して削除", role: .destructive) { delete(category, moveTo: nil) }
                        ForEach(categories.filter { $0.id != category.id }) { other in
                            Button("「\(other.name)」にまとめて削除") { delete(category, moveTo: other) }
                        }
                    }
                }
                Button("キャンセル", role: .cancel) {}
            }
            .onAppear {
                if let category = editingCategory {
                    name = category.name
                    iconName = category.iconName
                } else {
                    isNameFocused = true
                }
            }
        }
        .tint(AppTheme.accent)
    }

    private var deleteTitle: String {
        guard let category = editingCategory else { return "" }
        let count = category.items?.count ?? 0
        return count == 0
            ? "「\(category.name)」を削除します。"
            : "「\(category.name)」の記録 \(count) 件をどうしますか？記録は削除されません。"
    }

    private func save() {
        guard canSave else { return }
        if let category = editingCategory {
            category.name = trimmedName
            category.iconName = iconName
            try? modelContext.save()
        } else {
            CategoryStore.add(name: trimmedName, iconName: iconName, in: modelContext)
        }
        dismiss()
    }

    private func delete(_ category: LogCategory, moveTo destination: LogCategory?) {
        onRequestDelete(category, destination)
        dismiss()
    }
}
