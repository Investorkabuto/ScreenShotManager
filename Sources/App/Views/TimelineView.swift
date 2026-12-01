import SwiftData
import SwiftUI

/// メインのタイムライン画面（横スライド日付バー・左上☰カテゴリーメニュー・折りたたみ検索・アプリ内カメラ）
struct TimelineView: View {
    @Query(sort: \LogItem.capturedAt, order: .reverse) private var allItems: [LogItem]
    @Binding var selectedDate: Date

    @State private var selectedCategory: String = CategoryPreset.allFilterName
    @State private var isDrawerOpen = false
    @State private var isSearchOpen = false
    @State private var searchQuery = ""
    @State private var showCamera = false
    @State private var capturedCameraImage: UIImage?
    @State private var showPhotoImport = false

    private let calendar = Calendar.current

    /// 直近14日分の横スライド日付リスト
    private var stripDates: [Date] {
        let today = calendar.startOfDay(for: Date())
        return (0..<14).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today)
        }
    }

    private var hasCategoryFilter: Bool {
        selectedCategory != CategoryPreset.allFilterName
    }

    private var filteredItems: [LogItem] {
        allItems.filter { item in
            let matchesDate = (hasCategoryFilter || !searchQuery.isEmpty)
                ? true
                : calendar.isDate(item.capturedAt, inSameDayAs: selectedDate)
            let matchesCategory = hasCategoryFilter ? (item.categoryName == selectedCategory) : true
            let matchesQuery: Bool
            if searchQuery.isEmpty {
                matchesQuery = true
            } else {
                let q = searchQuery.lowercased()
                matchesQuery = item.voiceMemoText.lowercased().contains(q)
                    || (item.ocrText?.lowercased().contains(q) ?? false)
                    || item.categoryName.lowercased().contains(q)
            }
            return matchesDate && matchesCategory && matchesQuery
        }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                // スッキリ1行ヘッダー: 左上☰ / 中央タイトル / 右上📷＆🔍
                HStack(spacing: 10) {
                    Button {
                        withAnimation(.spring(duration: 0.25)) {
                            isDrawerOpen = true
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal")
                            .font(.headline)
                            .frame(width: 38, height: 38)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                            .overlay(alignment: .topTrailing) {
                                if hasCategoryFilter {
                                    Circle()
                                        .fill(Color.accentColor)
                                        .frame(width: 9, height: 9)
                                        .offset(x: 2, y: -2)
                                }
                            }
                    }

                    Spacer()

                    Text(hasCategoryFilter ? "\(CategoryPreset.icon(for: selectedCategory)) \(selectedCategory)" : "タイムライン")
                        .font(.headline)
                        .lineLimit(1)

                    Spacer()

                    Button {
                        showCamera = true
                    } label: {
                        Image(systemName: "camera.fill")
                            .font(.subheadline)
                            .frame(width: 38, height: 38)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    }

                    Button {
                        withAnimation {
                            isSearchOpen.toggle()
                            if !isSearchOpen { searchQuery = "" }
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline)
                            .frame(width: 38, height: 38)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 10)

                // 折りたたみ式検索バー
                if isSearchOpen || !searchQuery.isEmpty {
                    HStack {
                        TextField("音声メモ・画像内OCRを検索…", text: $searchQuery)
                            .font(.subheadline)
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }

                // カテゴリー絞り込み解除バー or 可愛い横スライド日付バー
                if hasCategoryFilter {
                    HStack {
                        Text("カテゴリー: \(selectedCategory)（全期間）")
                            .font(.caption.bold())
                            .foregroundStyle(.tint)
                        Spacer()
                        Button("✕ 解除") {
                            selectedCategory = CategoryPreset.allFilterName
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(stripDates, id: \.self) { day in
                                    let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
                                    let hasRecords = allItems.contains { calendar.isDate($0.capturedAt, inSameDayAs: day) }

                                    Button {
                                        selectedDate = day
                                    } label: {
                                        VStack(spacing: 4) {
                                            Text(weekdayString(day))
                                                .font(.caption2)
                                            Text(dayNumberString(day))
                                                .font(.subheadline.bold())
                                            Circle()
                                                .fill(hasRecords ? (isSelected ? Color.white : Color.accentColor) : Color.clear)
                                                .frame(width: 5, height: 5)
                                        }
                                        .frame(width: 52, height: 64)
                                        .background(
                                            isSelected ? Color.accentColor : Color(.secondarySystemBackground),
                                            in: RoundedRectangle(cornerRadius: 18)
                                        )
                                        .foregroundStyle(isSelected ? .white : .primary)
                                    }
                                    .id(day)
                                }
                            }
                            .padding(.horizontal)
                        }
                        .padding(.bottom, 10)
                        .onAppear {
                            if let last = stripDates.last {
                                proxy.scrollTo(last, anchor: .trailing)
                            }
                        }
                    }
                }

                // タイムライン本体
                if filteredItems.isEmpty {
                    ContentUnavailableView(
                        "この日の記録はまだありません",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("アクションボタンや右上のカメラ、写真取込から記録を追加できます。")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            ForEach(filteredItems) { item in
                                LogCardView(
                                    item: item,
                                    showDate: hasCategoryFilter || !searchQuery.isEmpty
                                )
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                    }
                }
            }
            .background(Color(.systemGroupedBackground))

            // 左サイドドロワー（ハンバーガーメニュー）
            if isDrawerOpen {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(duration: 0.25)) { isDrawerOpen = false }
                    }

                CategoryDrawerView(
                    selectedCategory: $selectedCategory,
                    allItems: allItems,
                    onOpenPhotoImport: {
                        isDrawerOpen = false
                        showPhotoImport = true
                    },
                    onClose: {
                        withAnimation(.spring(duration: 0.25)) { isDrawerOpen = false }
                    }
                )
                .transition(.move(edge: .leading))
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
            PhotoImportSheet()
        }
    }

    private func weekdayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "E"
        return f.string(from: date)
    }

    private func dayNumberString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "d"
        return f.string(from: date)
    }
}

/// 左上ハンバーガーメニューのサイドドロワー
private struct CategoryDrawerView: View {
    @Binding var selectedCategory: String
    let allItems: [LogItem]
    let onOpenPhotoImport: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("カテゴリー・ツール")
                    .font(.headline)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    drawerRow(name: CategoryPreset.allFilterName, icon: "🌈", count: allItems.count)

                    ForEach(CategoryPreset.defaults) { cat in
                        let cnt = allItems.filter { $0.categoryName == cat.name }.count
                        drawerRow(name: cat.name, icon: cat.icon, count: cnt)
                    }

                    Divider().padding(.vertical, 8)

                    Button(action: onOpenPhotoImport) {
                        HStack {
                            Label("写真アプリから一括取込", systemImage: "square.and.arrow.down")
                                .font(.subheadline.bold())
                            Spacer()
                        }
                        .padding(12)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
            }

            Spacer()

            Text("🔒 写真フォルダから隔離保存中")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(width: 270)
        .frame(maxHeight: .infinity)
        .background(Color(.systemBackground))
        .shadow(radius: 12)
    }

    @ViewBuilder
    private func drawerRow(name: String, icon: String, count: Int) -> some View {
        let isSelected = selectedCategory == name
        Button {
            selectedCategory = name
            onClose()
        } label: {
            HStack {
                Text("\(icon) \(name)")
                    .font(.subheadline.weight(isSelected ? .bold : .regular))
                Spacer()
                Text("\(count)")
                    .font(.caption.monospacedDigit())
                    .opacity(0.75)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isSelected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(isSelected ? .white : .primary)
        }
    }
}
