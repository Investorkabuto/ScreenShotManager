import SwiftData
import SwiftUI

/// 上から下りてくる検索パネル（ダイナミック表示で使う）
///
/// メモ・文字起こし・画像内の文字（OCR）・場所の名前・カテゴリー名を検索し、
/// 期間・種類・状態・カテゴリーのチップで絞り込む。結果をタップするとその記録へ移動する。
struct TimelineSearchDrawer: View {
    let items: [LogItem]
    let categories: [LogCategory]
    let onSelect: (LogItem) -> Void
    let onClose: () -> Void

    @AppStorage("search.recent") private var recentRaw: String = ""
    @State private var query = ""
    @State private var period: Period = .all
    @State private var kind: Kind = .all
    @State private var status: StatusFilter = .all
    @State private var category: CategoryFilter = .all
    @FocusState private var isFocused: Bool

    enum Period: String, CaseIterable { case today = "今日", week = "7日間", month = "30日間", all = "すべて" }
    enum Kind: String, CaseIterable { case all = "すべて", screenshot = "スクショ", audio = "音声", camera = "カメラ" }
    enum StatusFilter: String, CaseIterable { case all = "すべて", todo = "やること", done = "完了" }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var recentSearches: [String] {
        recentRaw.split(separator: "\n").map(String.init)
    }

    private var hasConditions: Bool {
        !trimmedQuery.isEmpty || period != .all || kind != .all || status != .all || category != .all
    }

    private var results: [LogItem] {
        let calendar = Calendar.current
        let now = Date()
        let q = trimmedQuery.lowercased()
        return items.filter { item in
            switch period {
            case .today: if !calendar.isDateInToday(item.capturedAt) { return false }
            case .week: if item.capturedAt < calendar.date(byAdding: .day, value: -7, to: now)! { return false }
            case .month: if item.capturedAt < calendar.date(byAdding: .day, value: -30, to: now)! { return false }
            case .all: break
            }
            switch kind {
            case .screenshot: if item.isVoiceOnly || item.sourceType == .camera { return false }
            case .audio: if !item.hasAudio { return false }
            case .camera: if item.sourceType != .camera { return false }
            case .all: break
            }
            switch status {
            case .todo: if item.actionStatus != .todo { return false }
            case .done: if item.actionStatus != .done { return false }
            case .all: break
            }
            guard category.matches(item) else { return false }
            guard !q.isEmpty else { return true }
            return searchFields(of: item).contains { $0.text.lowercased().contains(q) }
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityLabel("検索を閉じる")
                .accessibilityAddTraits(.isButton)

            VStack(alignment: .leading, spacing: 12) {
                searchBar
                chipGroup("期間", Period.allCases, selection: $period)
                chipGroup("種類", Kind.allCases, selection: $kind)
                chipGroup("状態", StatusFilter.allCases, selection: $status)
                categoryGroup
                Divider()
                resultsArea
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .frame(maxHeight: 620, alignment: .top)
            .background(
                Color(.systemBackground)
                    .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 24, bottomTrailingRadius: 24))
                    .ignoresSafeArea(edges: .top)
                    .shadow(color: .black.opacity(0.25), radius: 20, y: 10)
            )
        }
        .onAppear { isFocused = true }
    }

    // MARK: - 検索欄

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("メモ・文字起こし・画像内の文字", text: $query)
                    .focused($isFocused)
                    .submitLabel(.search)
                    .onSubmit { remember(trimmedQuery) }
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("検索語を消す")
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 12))

            Button("キャンセル", action: onClose)
                .foregroundStyle(AppTheme.accent)
        }
    }

    // MARK: - 絞り込みチップ

    private func chipGroup<T: RawRepresentable & CaseIterable & Hashable>(
        _ title: String,
        _ options: T.AllCases,
        selection: Binding<T>
    ) -> some View where T.RawValue == String, T.AllCases: RandomAccessCollection {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(options), id: \.self) { option in
                        chip(option.rawValue, icon: nil, isOn: selection.wrappedValue == option) {
                            selection.wrappedValue = option
                        }
                    }
                }
            }
        }
    }

    private var categoryGroup: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("カテゴリー")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    chip("すべて", icon: nil, isOn: category == .all) { category = .all }
                    ForEach(categories) { item in
                        chip(item.name, icon: item.iconName, isOn: category == .category(item.id)) {
                            category = .category(item.id)
                        }
                    }
                    chip("未分類", icon: CategoryIcon.uncategorized, isOn: category == .uncategorized) {
                        category = .uncategorized
                    }
                }
            }
        }
    }

    private func chip(_ title: String, icon: String?, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.footnote.weight(isOn ? .semibold : .regular))
            .padding(.horizontal, 11)
            .frame(height: 30)
            .foregroundStyle(isOn ? AppTheme.onAccent : Color.primary)
            .background(isOn ? AppTheme.accent : Color.clear, in: Capsule())
            .overlay {
                if !isOn { Capsule().strokeBorder(Color(.separator)) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: - 結果

    @ViewBuilder
    private var resultsArea: some View {
        if !hasConditions {
            if recentSearches.isEmpty {
                Text("メモ、文字起こし、画像内の文字、場所の名前を検索できます。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("最近の検索")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(recentSearches, id: \.self) { word in
                                chip(word, icon: "magnifyingglass", isOn: false) { query = word }
                            }
                        }
                    }
                }
            }
        } else {
            let found = results
            if found.isEmpty {
                Text(trimmedQuery.isEmpty ? "条件に合う記録はありません" : "「\(trimmedQuery)」に一致する記録はありません")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 30)
            } else {
                Text("\(found.count)件")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(found) { item in
                            Button {
                                remember(trimmedQuery)
                                onSelect(item)
                            } label: {
                                resultRow(item)
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private func resultRow(_ item: LogItem) -> some View {
        let match = bestMatch(for: item)
        return HStack(spacing: 10) {
            LogThumbnail(fileName: item.thumbnailFileName, width: 34, height: 72, cornerRadius: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(AppFormatters.monthDayTime.string(from: item.capturedAt)) · \(item.category?.name ?? "未分類")")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(highlighted(match.text.isEmpty ? "メモなし" : match.text))
                    .font(.subheadline)
                    .lineLimit(2)
                if let source = match.source, !trimmedQuery.isEmpty {
                    Text("\(source)で一致")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    // MARK: - 一致の判定と強調

    private struct Field {
        let source: String
        let text: String
    }

    private func searchFields(of item: LogItem) -> [Field] {
        [
            Field(source: item.hasAudio ? "文字起こし" : "メモ", text: item.voiceMemoText),
            Field(source: "場所", text: item.placeName ?? ""),
            Field(source: "画像内の文字", text: item.ocrText ?? ""),
            Field(source: "カテゴリー", text: item.category?.name ?? "未分類")
        ]
    }

    /// 結果に表示する文章と、どこで一致したか
    private func bestMatch(for item: LogItem) -> (text: String, source: String?) {
        let q = trimmedQuery.lowercased()
        guard !q.isEmpty else { return (item.voiceMemoText, nil) }
        for field in searchFields(of: item) where field.text.lowercased().contains(q) {
            if field.source == "画像内の文字" {
                return (snippet(field.text, around: q), field.source)
            }
            return (field.text, field.source)
        }
        return (item.voiceMemoText, nil)
    }

    /// 長い OCR の文章から、一致した前後だけを切り出す
    private func snippet(_ text: String, around q: String) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        guard let range = flat.range(of: q, options: .caseInsensitive) else { return flat }
        let start = flat.index(range.lowerBound, offsetBy: -16, limitedBy: flat.startIndex) ?? flat.startIndex
        let end = flat.index(range.upperBound, offsetBy: 40, limitedBy: flat.endIndex) ?? flat.endIndex
        let prefix = start > flat.startIndex ? "…" : ""
        let suffix = end < flat.endIndex ? "…" : ""
        return prefix + String(flat[start..<end]) + suffix
    }

    private func highlighted(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        let q = trimmedQuery
        guard !q.isEmpty else { return attributed }
        var searchStart = attributed.startIndex
        while searchStart < attributed.endIndex,
              let range = attributed[searchStart...].range(of: q, options: .caseInsensitive) {
            attributed[range].backgroundColor = AppTheme.accent.opacity(0.3)
            attributed[range].font = .subheadline.weight(.semibold)
            searchStart = range.upperBound
        }
        return attributed
    }

    private func remember(_ word: String) {
        guard !word.isEmpty else { return }
        var list = recentSearches.filter { $0 != word }
        list.insert(word, at: 0)
        recentRaw = list.prefix(6).joined(separator: "\n")
    }
}
