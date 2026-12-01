import SwiftData
import SwiftUI

/// カテゴリーの絞り込み状態
enum CategoryFilter: Hashable {
    case all
    case uncategorized
    case category(UUID)

    func matches(_ item: LogItem) -> Bool {
        switch self {
        case .all: return true
        case .uncategorized: return item.category == nil
        case .category(let id): return item.category?.id == id
        }
    }
}

/// メインのタイムライン画面
///
/// 左上 ☰ でカテゴリーメニュー、右上で検索と記録の追加（カメラ／写真から取り込む）。
/// 1日の記録を時刻の線に沿って並べる。カテゴリーで絞り込んでいるときと検索中は全期間を対象にする。
struct TimelineView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LogItem.capturedAt, order: .reverse) private var allItems: [LogItem]
    @Query(sort: [SortDescriptor(\LogCategory.sortOrder), SortDescriptor(\LogCategory.createdAt)])
    private var categories: [LogCategory]
    @Binding var selectedDate: Date

    @State private var filter: CategoryFilter = .all
    @State private var isDrawerOpen = false
    @State private var isSearchOpen = false
    @State private var searchQuery = ""
    @FocusState private var isSearchFocused: Bool
    @State private var showCategoryEditor = false
    @State private var showCamera = false
    @State private var capturedCameraImage: UIImage?
    @State private var showPhotoImport = false
    @State private var importMessage: String?
    @State private var showVoiceMemo = false

    // ダイナミック表示
    @AppStorage(TimelinePrefs.styleKey) private var style: TimelineStyle = .simple
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var dynamicPrefs = DynamicTimelinePrefs()
    @State private var focusedID: UUID?
    @State private var scrollRequest: UUID?
    @State private var isSearchDrawerOpen = false
    @State private var showDayPicker = false

    private let calendar = Calendar.current

    // MARK: - 絞り込み

    private var trimmedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 日付ではなく全期間を対象にしているか
    private var isAllTime: Bool {
        filter != .all || !trimmedQuery.isEmpty
    }

    private var filteredItems: [LogItem] {
        let q = trimmedQuery.lowercased()
        return allItems.filter { item in
            guard isAllTime || calendar.isDate(item.capturedAt, inSameDayAs: selectedDate) else { return false }
            guard filter.matches(item) else { return false }
            guard !q.isEmpty else { return true }
            let fields = [
                item.voiceMemoText,
                item.ocrText ?? "",
                item.category?.name ?? "未分類",
                item.placeName ?? ""
            ]
            return fields.contains { $0.lowercased().contains(q) }
        }
    }

    private var selectedCategory: LogCategory? {
        if case .category(let id) = filter {
            return categories.first { $0.id == id }
        }
        return nil
    }

    /// 日付バーに出す14日分。カレンダーから古い日を選んだ場合はその日を含むようにずらす。
    private var stripDates: [Date] {
        let today = calendar.startOfDay(for: Date())
        let selected = calendar.startOfDay(for: selectedDate)
        let daysAgo = calendar.dateComponents([.day], from: selected, to: today).day ?? 0
        let end: Date
        if daysAgo < 14 {
            end = today
        } else {
            end = min(today, calendar.date(byAdding: .day, value: 6, to: selected) ?? selected)
        }
        return (0..<14).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: end) }
    }

    /// 記録がある日（日付バーの点）。1回だけ計算する。
    private var daysWithRecords: Set<Date> {
        Set(allItems.map { calendar.startOfDay(for: $0.capturedAt) })
    }

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .leading) {
            NavigationStack {
                Group {
                    if style == .dynamic {
                        dynamicContent
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                subtitleRow
                                if isSearchOpen { searchBar }
                                if !isAllTime { dateStrip }
                                if let importMessage { importBanner(importMessage) }
                                listContent
                            }
                        }
                    }
                }
                .background(AppTheme.background)
                .navigationTitle(style == .dynamic ? "" : "タイムライン")
                .navigationBarTitleDisplayMode(style == .dynamic ? .inline : .large)
                .toolbar { toolbarContent }
                .navigationDestination(isPresented: $showCategoryEditor) {
                    CategoryEditorView()
                }
            }

            if isDrawerOpen {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { closeDrawer() }
                    .accessibilityLabel("メニューを閉じる")
                    .accessibilityAddTraits(.isButton)

                CategoryDrawerView(
                    categories: categories,
                    items: allItems,
                    filter: $filter,
                    onEditCategories: {
                        closeDrawer()
                        showCategoryEditor = true
                    },
                    onOpenPhotoImport: {
                        closeDrawer()
                        showPhotoImport = true
                    },
                    onClose: closeDrawer
                )
                .transition(.move(edge: .leading))
            }

            if isSearchDrawerOpen {
                TimelineSearchDrawer(
                    items: allItems,
                    categories: categories,
                    onSelect: { item in
                        if !filter.matches(item) { filter = .all }
                        closeSearchDrawer()
                        // 絞り込みを解除した直後でも一覧が組み直されてから移動する
                        DispatchQueue.main.async { scrollRequest = item.id }
                    },
                    onClose: closeSearchDrawer
                )
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(2)
            }
        }
        .onChange(of: selectedDate) { _, date in
            // カレンダーや日付の選択から来たときは、その日の最初の記録まで移動する
            if style == .dynamic { scrollToDay(date) }
        }
        .onChange(of: categories.map(\.id)) { _, ids in
            // 絞り込み中のカテゴリーが削除されたら解除する
            if case .category(let id) = filter, !ids.contains(id) {
                filter = .all
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPickerView { image in
                capturedCameraImage = image
            }
        }
        .sheet(isPresented: Binding(
            get: { capturedCameraImage != nil },
            set: { if !$0 { capturedCameraImage = nil } }
        )) {
            if let img = capturedCameraImage {
                QuickCaptureSheet(capturedImage: img, sourceType: .camera)
            }
        }
        .sheet(isPresented: $showPhotoImport) {
            PhotoImportSheet(initialDate: selectedDate) { count, date in
                if let date { selectedDate = date }
                filter = .all
                showImportMessage("\(count)件を取り込みました")
            }
        }
        .sheet(isPresented: $showVoiceMemo) {
            VoiceMemoSheet { date in
                filter = .all
                selectedDate = date
                showImportMessage("声のメモを保存しました")
            }
        }
    }

    // MARK: - ツールバー

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if style == .dynamic {
            ToolbarItem(placement: .principal) {
                dynamicDateButton
            }
        }
        ToolbarItem(placement: .topBarLeading) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { isDrawerOpen = true }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .overlay(alignment: .topTrailing) {
                        if filter != .all {
                            Circle()
                                .fill(AppTheme.accent)
                                .frame(width: 8, height: 8)
                                .offset(x: 5, y: -4)
                        }
                    }
            }
            .accessibilityLabel(filter == .all ? "カテゴリー" : "カテゴリー（絞り込み中）")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                if style == .dynamic {
                    withAnimation(.snappy(duration: 0.28)) {
                        showDayPicker = false
                        isSearchDrawerOpen = true
                    }
                } else {
                    withAnimation {
                        isSearchOpen.toggle()
                        if isSearchOpen {
                            isSearchFocused = true
                        } else {
                            searchQuery = ""
                        }
                    }
                }
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .accessibilityLabel("検索")

            Menu {
                Button {
                    showCamera = true
                } label: {
                    Label("カメラで撮影", systemImage: "camera")
                }
                Button {
                    showVoiceMemo = true
                } label: {
                    Label("声でメモ", systemImage: "mic")
                }
                Button {
                    showPhotoImport = true
                } label: {
                    Label("写真から取り込む", systemImage: "photo.on.rectangle")
                }
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("記録を追加")
        }
    }

    // MARK: - 見出しの下

    private var subtitleRow: some View {
        HStack(spacing: 8) {
            if filter != .all {
                Button {
                    withAnimation { filter = .all }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: selectedCategory?.iconName ?? CategoryIcon.uncategorized)
                        Text(selectedCategory?.name ?? "未分類")
                            .lineLimit(1)
                        Image(systemName: "xmark.circle.fill")
                            .opacity(0.75)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.onAccent)
                    .padding(.leading, 11)
                    .padding(.trailing, 7)
                    .frame(height: 30)
                    .background(AppTheme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("カテゴリー「\(selectedCategory?.name ?? "未分類")」の絞り込みを解除")
            }

            let headline = isAllTime
                ? "全期間"
                : AppFormatters.dayTitle.string(from: selectedDate)
            let todayMark = (!isAllTime && calendar.isDateInToday(selectedDate)) ? " 今日" : ""
            Text(headline).fontWeight(.semibold).foregroundStyle(.primary)
                + Text("\(todayMark) · \(filteredItems.count)件")
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .padding(.horizontal)
        .padding(.bottom, 10)
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("メモや画像内の文字を検索", text: $searchQuery)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("検索語を消す")
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 36)
            .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 10))

            Button("キャンセル") {
                withAnimation {
                    isSearchOpen = false
                    searchQuery = ""
                }
            }
            .foregroundStyle(AppTheme.accent)
        }
        .padding(.horizontal)
        .padding(.bottom, 10)
    }

    private var dateStrip: some View {
        let recordDays = daysWithRecords
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(stripDates, id: \.self) { day in
                        let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
                        let isSunday = calendar.component(.weekday, from: day) == 1
                        Button {
                            selectedDate = day
                        } label: {
                            VStack(spacing: 2) {
                                Text(AppFormatters.weekday.string(from: day))
                                    .font(.caption2)
                                    .foregroundStyle(isSelected ? AppTheme.onAccent.opacity(0.85) : (isSunday ? Color.red : Color.secondary))
                                Text(AppFormatters.dayNumber.string(from: day))
                                    .font(.headline.monospacedDigit())
                                Circle()
                                    .fill(recordDays.contains(day) ? (isSelected ? AppTheme.onAccent : AppTheme.accent) : Color.clear)
                                    .frame(width: 5, height: 5)
                                    .padding(.top, 2)
                            }
                            .frame(width: 44, height: 62)
                            .foregroundStyle(isSelected ? AppTheme.onAccent : Color.primary)
                            .background(isSelected ? AppTheme.accent : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .id(day)
                        .accessibilityLabel(AppFormatters.dayTitle.string(from: day))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 12)
            .onAppear { scrollToSelected(proxy) }
            .onChange(of: selectedDate) { _, _ in
                withAnimation { scrollToSelected(proxy) }
            }
        }
    }

    private func scrollToSelected(_ proxy: ScrollViewProxy) {
        let selected = calendar.startOfDay(for: selectedDate)
        if let match = stripDates.first(where: { calendar.isDate($0, inSameDayAs: selected) }) {
            proxy.scrollTo(match, anchor: .center)
        }
    }

    private func importBanner(_ message: String) -> some View {
        Label(message, systemImage: "checkmark.circle")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppTheme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(AppTheme.accentSoft, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal)
            .padding(.bottom, 12)
            .transition(.opacity)
    }

    // MARK: - 一覧

    @ViewBuilder
    private var listContent: some View {
        let items = filteredItems
        if items.isEmpty {
            emptyState
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    TimelineEntryRow(
                        item: item,
                        showDate: isAllTime,
                        isFirst: index == 0,
                        isLast: index == items.count - 1
                    )
                }
            }
            .padding(.trailing)
            .padding(.bottom, 24)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !trimmedQuery.isEmpty {
            ContentUnavailableView(
                "「\(trimmedQuery)」に一致する記録はありません",
                systemImage: "magnifyingglass",
                description: Text("メモ、画像内の文字、カテゴリー、場所の名前を検索しています。")
            )
        } else if filter != .all {
            ContentUnavailableView(
                "このカテゴリーの記録はありません",
                systemImage: selectedCategory?.iconName ?? CategoryIcon.uncategorized,
                description: Text("記録の「…」メニューからカテゴリーを変更できます。")
            )
        } else {
            ContentUnavailableView(
                style == .dynamic ? "記録はまだありません" : "この日の記録はありません",
                systemImage: "photo.on.rectangle.angled",
                description: Text("右上の ＋ から、カメラで撮る・声でメモする・写真から取り込むことができます。アクションボタンでも記録できます。")
            )
        }
    }

    // MARK: - ダイナミック表示

    /// ダイナミック表示で並べる記録（全期間・カテゴリーの絞り込みだけ反映）
    private var dynamicItems: [LogItem] {
        allItems.filter { filter.matches($0) }
    }

    /// 見出しに出す日（今見ているカードの日）
    private var focusedDate: Date {
        if let focusedID, let item = allItems.first(where: { $0.id == focusedID }) {
            return item.capturedAt
        }
        return dynamicItems.first?.capturedAt ?? selectedDate
    }

    private var dynamicContent: some View {
        let items = dynamicItems
        return ZStack(alignment: .top) {
            if items.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                DynamicTimelineFeed(
                    items: items,
                    effect: dynamicPrefs.effect(anchor: 16, gap: 24, reduceMotion: reduceMotion),
                    imageHeight: dynamicPrefs.imageSize.imageHeight,
                    snap: dynamicPrefs.snap,
                    focusedID: $focusedID,
                    scrollRequest: $scrollRequest
                )
            }

            VStack(spacing: 8) {
                if filter != .all {
                    HStack {
                        filterPill
                        Spacer()
                    }
                }
                if showDayPicker { dayPicker }
                if let importMessage { importBanner(importMessage).padding(.horizontal, -16) }
            }
            .padding(.horizontal)
            .padding(.top, 4)
        }
    }

    /// 見出しの日付（タップで日付を選ぶ）
    private var dynamicDateButton: some View {
        let date = focusedDate
        let count = dynamicItems.filter { calendar.isDate($0.capturedAt, inSameDayAs: date) }.count
        return Button {
            withAnimation(.snappy(duration: 0.25)) { showDayPicker.toggle() }
        } label: {
            VStack(spacing: 0) {
                Text(AppFormatters.dayTitle.string(from: date))
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                HStack(spacing: 3) {
                    Text("\(calendar.isDateInToday(date) ? "今日 · " : "")\(count)件")
                    Image(systemName: showDayPicker ? "chevron.up" : "chevron.down")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .animation(.snappy, value: date)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(AppFormatters.dayTitle.string(from: date))、\(count)件。タップで日付を選ぶ")
    }

    /// 絞り込み中のカテゴリー（✕ で解除）
    private var filterPill: some View {
        Button {
            withAnimation { filter = .all }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: selectedCategory?.iconName ?? CategoryIcon.uncategorized)
                Text(selectedCategory?.name ?? "未分類").lineLimit(1)
                Image(systemName: "xmark.circle.fill").opacity(0.75)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppTheme.onAccent)
            .padding(.leading, 11)
            .padding(.trailing, 7)
            .frame(height: 30)
            .background(AppTheme.accent, in: Capsule())
            .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("カテゴリー「\(selectedCategory?.name ?? "未分類")」の絞り込みを解除")
    }

    /// 見出しの日付から開く日付の一覧（記録のある日だけ押せる）
    private var dayPicker: some View {
        let recordDays = Set(dynamicItems.map { calendar.startOfDay(for: $0.capturedAt) })
        let current = calendar.startOfDay(for: focusedDate)
        let today = calendar.startOfDay(for: Date())
        let daysAgo = calendar.dateComponents([.day], from: current, to: today).day ?? 0
        let end = daysAgo < 14 ? today : min(today, calendar.date(byAdding: .day, value: 6, to: current) ?? current)
        let days = (0..<14).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: end) }
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(days, id: \.self) { day in
                        let isCurrent = calendar.isDate(day, inSameDayAs: current)
                        let hasRecords = recordDays.contains(day)
                        Button {
                            withAnimation(.snappy(duration: 0.25)) { showDayPicker = false }
                            scrollToDay(day)
                        } label: {
                            VStack(spacing: 2) {
                                Text(AppFormatters.weekday.string(from: day))
                                    .font(.caption2)
                                    .foregroundStyle(isCurrent ? AppTheme.onAccent.opacity(0.85) : Color.secondary)
                                Text(AppFormatters.dayNumber.string(from: day))
                                    .font(.headline.monospacedDigit())
                                Circle()
                                    .fill(hasRecords ? (isCurrent ? AppTheme.onAccent : AppTheme.accent) : Color.clear)
                                    .frame(width: 5, height: 5)
                            }
                            .frame(width: 44, height: 62)
                            .foregroundStyle(isCurrent ? AppTheme.onAccent : Color.primary)
                            .background(isCurrent ? AppTheme.accent : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                            .opacity(hasRecords ? 1 : 0.35)
                        }
                        .buttonStyle(.plain)
                        .disabled(!hasRecords)
                        .id(day)
                        .accessibilityLabel(AppFormatters.dayTitle.string(from: day))
                    }
                }
                .padding(8)
            }
            .onAppear { proxy.scrollTo(current, anchor: .center) }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    /// その日の最初（一番新しい）の記録まで移動する
    private func scrollToDay(_ day: Date) {
        if let first = dynamicItems.first(where: { calendar.isDate($0.capturedAt, inSameDayAs: day) }) {
            scrollRequest = first.id
        }
    }

    private func closeSearchDrawer() {
        withAnimation(.snappy(duration: 0.25)) { isSearchDrawerOpen = false }
    }

    // MARK: - Helpers

    private func closeDrawer() {
        withAnimation(.snappy(duration: 0.25)) { isDrawerOpen = false }
    }

    private func showImportMessage(_ message: String) {
        withAnimation { importMessage = message }
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { importMessage = nil }
        }
    }
}

// MARK: - 時刻の線に沿った1行

private struct TimelineEntryRow: View {
    let item: LogItem
    let showDate: Bool
    let isFirst: Bool
    let isLast: Bool

    private static let timeWidth: CGFloat = 52
    private static let railWidth: CGFloat = 16
    private static let dotY: CGFloat = 10
    private var timeWidth: CGFloat { Self.timeWidth }
    private var railWidth: CGFloat { Self.railWidth }
    private var dotY: CGFloat { Self.dotY }
    private var railX: CGFloat { Self.timeWidth + Self.railWidth / 2 }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .trailing, spacing: 0) {
                if showDate {
                    Text(AppFormatters.monthDay.string(from: item.capturedAt))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(AppFormatters.time.string(from: item.capturedAt))
                    .font(.footnote.weight(.semibold).monospacedDigit())
            }
            .frame(width: timeWidth, alignment: .trailing)
            .padding(.top, 3)

            Color.clear.frame(width: railWidth, height: 1)

            LogCardView(item: item)
        }
        .padding(.bottom, 12)
        .background(alignment: .topLeading) {
            if !(isFirst && isLast) {
                GeometryReader { geo in
                    let top: CGFloat = isFirst ? dotY : 0
                    let bottom: CGFloat = isLast ? dotY : geo.size.height
                    Rectangle()
                        .fill(Color(.separator))
                        .frame(width: 1.5, height: max(0, bottom - top))
                        .offset(x: railX - 0.75, y: top)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            Circle()
                .fill(item.actionStatus == .done ? Color(.tertiaryLabel) : AppTheme.accent)
                .frame(width: 9, height: 9)
                .background(Circle().stroke(AppTheme.background, lineWidth: 6))
                .offset(x: railX - 4.5, y: dotY - 4.5)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - 左上 ☰ のカテゴリーメニュー

private struct CategoryDrawerView: View {
    let categories: [LogCategory]
    let items: [LogItem]
    @Binding var filter: CategoryFilter
    let onEditCategories: () -> Void
    let onOpenPhotoImport: () -> Void
    let onClose: () -> Void

    var body: some View {
        let counts = Dictionary(grouping: items, by: { $0.category?.id }).mapValues(\.count)
        let uncategorizedCount = counts[nil] ?? 0

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("カテゴリー")
                    .font(.title2.bold())
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(AppTheme.fill, in: Circle())
                }
                .accessibilityLabel("閉じる")
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    row(.all, name: "すべて", icon: CategoryIcon.all, count: items.count, muted: true)
                    ForEach(categories) { category in
                        row(.category(category.id), name: category.name, icon: category.iconName, count: counts[category.id] ?? 0)
                    }
                    if uncategorizedCount > 0 {
                        row(.uncategorized, name: "未分類", icon: CategoryIcon.uncategorized, count: uncategorizedCount, muted: true)
                    }

                    Divider()
                        .padding(.vertical, 10)
                        .padding(.horizontal, 10)

                    toolRow("カテゴリーを編集", icon: "pencil", action: onEditCategories)
                    toolRow("写真から取り込む", icon: "photo.on.rectangle", action: onOpenPhotoImport)
                }
                .padding(.horizontal, 10)
            }

            Label("画像は写真アプリとは別に保存されています", systemImage: "lock")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
        .frame(width: 300)
        .frame(maxHeight: .infinity)
        .background(AppTheme.card)
        .shadow(color: .black.opacity(0.18), radius: 16, x: 6)
    }

    private func row(_ target: CategoryFilter, name: String, icon: String, count: Int, muted: Bool = false) -> some View {
        let isSelected = filter == target
        return Button {
            filter = target
            onClose()
        } label: {
            HStack(spacing: 12) {
                CategoryTile(iconName: icon, size: 30, isMuted: muted)
                Text(name)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .lineLimit(1)
                Spacer()
                Text("\(count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(isSelected ? AppTheme.accent : Color.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isSelected ? AppTheme.accentSoft : Color.clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func toolRow(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CategoryTile(iconName: icon, size: 30)
                Text(title)
                    .foregroundStyle(AppTheme.accent)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
