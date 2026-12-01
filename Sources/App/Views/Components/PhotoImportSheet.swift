import Photos
import SwiftData
import SwiftUI

/// 写真アプリ内のスクリーンショットを、元の撮影日時でタイムラインへ取り込むシート
///
/// - 「今日／昨日／日付を選ぶ／すべて」で絞り込む。タイムラインで見ている日から開くと、その日で絞った状態で開く。
/// - 日付ごとにまとめて表示し、日付ごとに「すべて選択」できる。
/// - Apple Intelligence が使える端末では、取り込み後にカテゴリーの提案を確認してから確定する。
///   使えない端末では、カテゴリーをまとめて1つ選ぶ。
struct PhotoImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var existingItems: [LogItem]
    @Query(sort: [SortDescriptor(\LogCategory.sortOrder), SortDescriptor(\LogCategory.createdAt)])
    private var categories: [LogCategory]

    /// 取り込みが終わったとき（件数, 取り込んだ最初の記録の日付）
    var onImported: (Int, Date?) -> Void

    enum DateRange: Hashable {
        case today, yesterday, pick, all
    }

    private enum Phase: Equatable {
        case loading
        case picking
        case denied
        case importing(done: Int, total: Int)
        case review
    }

    private struct ReviewRow: Identifiable {
        let item: LogItem
        let proposedCategoryID: UUID?
        var categoryID: UUID?
        var id: UUID { item.id }
    }

    @State private var range: DateRange
    @State private var pickedDate: Date
    @State private var phase: Phase = .loading
    @State private var assets: [PHAsset] = []
    @State private var selectedIDs: Set<String> = []
    @State private var useAI: Bool = CategoryClassifier.isAvailable
    @State private var bulkCategoryID: UUID?
    @State private var bulkCategoryInitialized = false
    @State private var deleteOriginalsAfterImport = false
    @State private var reviewRows: [ReviewRow] = []
    @State private var importedCount = 0
    @State private var firstImportedDate: Date?

    private let calendar = Calendar.current
    /// 「すべて」のときに読み込む上限
    private let allRangeLimit = 500

    init(initialDate: Date? = nil, onImported: @escaping (Int, Date?) -> Void = { _, _ in }) {
        self.onImported = onImported
        let calendar = Calendar.current
        let date = initialDate ?? Date()
        if calendar.isDateInToday(date) {
            _range = State(initialValue: .today)
        } else if calendar.isDateInYesterday(date) {
            _range = State(initialValue: .yesterday)
        } else {
            _range = State(initialValue: .pick)
        }
        _pickedDate = State(initialValue: calendar.startOfDay(for: date))
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .review:
                    reviewContent
                case .denied:
                    ContentUnavailableView(
                        "写真へのアクセスが許可されていません",
                        systemImage: "photo.badge.exclamationmark",
                        description: Text("設定アプリの「プライバシーとセキュリティ」→「写真」から許可してください。")
                    )
                default:
                    pickerContent
                }
            }
            .background(AppTheme.background)
            .navigationTitle(phase == .review ? "分類の確認" : "写真から取り込む")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if phase != .review {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("閉じる") { dismiss() }
                            .disabled(isImporting)
                    }
                }
            }
        }
        .tint(AppTheme.accent)
        .interactiveDismissDisabled(isImporting || phase == .review)
        .task(id: LoadKey(range: range, day: calendar.startOfDay(for: pickedDate))) {
            await loadScreenshots()
        }
        .onAppear {
            if !bulkCategoryInitialized {
                bulkCategoryID = categories.first?.id
                bulkCategoryInitialized = true
            }
        }
    }

    private struct LoadKey: Equatable {
        let range: DateRange
        let day: Date
    }

    private var isImporting: Bool {
        if case .importing = phase { return true }
        return false
    }

    // MARK: - 選択画面

    private var pickerContent: some View {
        VStack(spacing: 0) {
            Picker("期間", selection: $range) {
                Text("今日").tag(DateRange.today)
                Text("昨日").tag(DateRange.yesterday)
                Text("日付を選ぶ").tag(DateRange.pick)
                Text("すべて").tag(DateRange.all)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.bottom, 10)
            .disabled(isImporting)

            if range == .pick {
                dayStepper
                    .padding(.horizontal)
                    .padding(.bottom, 10)
            }

            ScrollView {
                if phase == .loading {
                    ProgressView("スクリーンショットを探しています…")
                        .padding(.top, 60)
                } else if groupedAssets.isEmpty {
                    ContentUnavailableView(
                        emptyTitle,
                        systemImage: "photo.on.rectangle",
                        description: Text("取り込み済みのものは表示しません。ほかの日を選ぶか「すべて」で探せます。")
                    )
                    .padding(.top, 40)
                } else {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(groupedAssets, id: \.day) { group in
                            Section {
                                assetGrid(group.assets)
                                    .padding(.bottom, 14)
                            } header: {
                                dayHeader(group.day, assets: group.assets)
                            }
                        }
                    }
                    if range == .all && assets.count >= allRangeLimit {
                        Text("新しい順に \(allRangeLimit) 枚まで表示しています。古いスクショは「日付を選ぶ」で探せます。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding()
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            bottomPanel
        }
    }

    private var dayStepper: some View {
        let today = calendar.startOfDay(for: Date())
        let isToday = calendar.isDate(pickedDate, inSameDayAs: today)
        return HStack {
            Button {
                shiftPickedDate(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 40, height: 36)
            }
            .accessibilityLabel("前の日")

            Spacer()
            DatePicker("日付", selection: $pickedDate, in: ...Date(), displayedComponents: .date)
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "ja_JP"))
            Spacer()

            Button {
                shiftPickedDate(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 40, height: 36)
            }
            .disabled(isToday)
            .accessibilityLabel("次の日")
        }
        .padding(4)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 12))
        .disabled(isImporting)
    }

    private func shiftPickedDate(by days: Int) {
        guard let next = calendar.date(byAdding: .day, value: days, to: pickedDate) else { return }
        pickedDate = min(calendar.startOfDay(for: next), calendar.startOfDay(for: Date()))
    }

    private var emptyTitle: String {
        switch range {
        case .today: return "今日のスクショはありません"
        case .yesterday: return "昨日のスクショはありません"
        case .pick: return "\(AppFormatters.dayTitle.string(from: pickedDate))のスクショはありません"
        case .all: return "未取り込みのスクショはありません"
        }
    }

    private struct DayGroup {
        let day: Date
        let assets: [PHAsset]
    }

    private var groupedAssets: [DayGroup] {
        let grouped = Dictionary(grouping: assets) { calendar.startOfDay(for: $0.creationDate ?? .distantPast) }
        return grouped
            .map { DayGroup(day: $0.key, assets: $0.value) }
            .sorted { $0.day > $1.day }
    }

    private func dayHeader(_ day: Date, assets dayAssets: [PHAsset]) -> some View {
        let ids = Set(dayAssets.map(\.localIdentifier))
        let allSelected = ids.isSubset(of: selectedIDs)
        return HStack(alignment: .firstTextBaseline) {
            Text(day == .distantPast ? "日時不明" : AppFormatters.dayTitle.string(from: day))
                .font(.headline)
            Text("\(dayAssets.count)枚")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            Button(allSelected ? "選択解除" : "すべて選択") {
                if allSelected {
                    selectedIDs.subtract(ids)
                } else {
                    selectedIDs.formUnion(ids)
                }
            }
            .font(.subheadline)
            .disabled(isImporting)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(AppTheme.background)
    }

    private func assetGrid(_ dayAssets: [PHAsset]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 4), spacing: 2) {
            ForEach(dayAssets, id: \.localIdentifier) { asset in
                let isSelected = selectedIDs.contains(asset.localIdentifier)
                Button {
                    if isSelected {
                        selectedIDs.remove(asset.localIdentifier)
                    } else {
                        selectedIDs.insert(asset.localIdentifier)
                    }
                } label: {
                    AssetThumbnail(asset: asset)
                        .aspectRatio(3 / 4, contentMode: .fit)
                        .overlay {
                            if isSelected { Color.white.opacity(0.18) }
                        }
                        .overlay(alignment: .bottomLeading) {
                            if let date = asset.creationDate {
                                Text(AppFormatters.time.string(from: date))
                                    .font(.caption2.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.6), radius: 2)
                                    .padding(5)
                            }
                        }
                        .overlay(alignment: .bottomTrailing) {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? AppTheme.accent : Color.black.opacity(0.15))
                                Circle()
                                    .strokeBorder(.white, lineWidth: 1.5)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(AppTheme.onAccent)
                                }
                            }
                            .frame(width: 22, height: 22)
                            .padding(5)
                        }
                }
                .buttonStyle(.plain)
                .disabled(isImporting)
                .accessibilityLabel(asset.creationDate.map { AppFormatters.monthDayTime.string(from: $0) } ?? "スクリーンショット")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var bottomPanel: some View {
        VStack(spacing: 0) {
            if CategoryClassifier.isAvailable {
                Toggle(isOn: $useAI) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Apple Intelligence で分類")
                        Text("取り込み後に提案を確認できます")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
                Divider()
            }

            if !CategoryClassifier.isAvailable || !useAI {
                HStack {
                    Text("カテゴリー")
                    Spacer()
                    Picker("カテゴリー", selection: $bulkCategoryID) {
                        ForEach(categories) { category in
                            Label(category.name, systemImage: category.iconName)
                                .tag(Optional(category.id))
                        }
                        Label("未分類", systemImage: CategoryIcon.uncategorized)
                            .tag(UUID?.none)
                    }
                    .pickerStyle(.menu)
                }
                .padding(.vertical, 4)
                Divider()
            }

            Toggle("取り込み後に写真アプリから削除", isOn: $deleteOriginalsAfterImport)
                .padding(.vertical, 8)

            Button {
                Task { await runImport() }
            } label: {
                Group {
                    if case .importing(let done, let total) = phase {
                        HStack(spacing: 8) {
                            ProgressView()
                                .tint(AppTheme.onAccent)
                            Text(useAI && CategoryClassifier.isAvailable ? "取り込み・分類中… \(done)/\(total)" : "取り込み中… \(done)/\(total)")
                        }
                    } else {
                        Text(selectedIDs.isEmpty ? "スクショを選んでください" : "\(selectedIDs.count)枚を取り込む")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(selectedIDs.isEmpty ? Color.secondary : AppTheme.onAccent)
                .background(selectedIDs.isEmpty ? AppTheme.fill : AppTheme.accent, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(selectedIDs.isEmpty || isImporting)
            .padding(.top, 6)
        }
        .disabled(isImporting)
        .padding(.horizontal)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .background(.bar)
    }

    // MARK: - 分類の確認画面

    private var reviewContent: some View {
        List {
            Section {
                ForEach($reviewRows) { $row in
                    HStack(spacing: 12) {
                        LogThumbnail(fileName: row.item.thumbnailFileName, width: 44, height: 60, cornerRadius: 6)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AppFormatters.monthDayTime.string(from: row.item.capturedAt))
                                .font(.subheadline.weight(.medium))
                            if row.categoryID == row.proposedCategoryID {
                                Label("AIの提案", systemImage: "sparkles")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppTheme.accent)
                            } else {
                                Text("変更済み")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 8)
                        Picker("カテゴリー", selection: $row.categoryID) {
                            ForEach(categories) { category in
                                Text(category.name).tag(Optional(category.id))
                            }
                            Text("未分類").tag(UUID?.none)
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }
                }
            } header: {
                Label("Apple Intelligence がカテゴリーを提案しました。違うものだけ変更してください。", systemImage: "sparkles")
                    .textCase(nil)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                applyReview()
            } label: {
                Text("\(reviewRows.count)件をタイムラインに追加")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(AppTheme.onAccent)
                    .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .padding()
            .background(.bar)
        }
    }

    private func applyReview() {
        for row in reviewRows {
            row.item.category = categories.first { $0.id == row.categoryID }
        }
        try? modelContext.save()
        finish()
    }

    private func finish() {
        onImported(importedCount, firstImportedDate)
        dismiss()
    }

    // MARK: - 読み込み

    private func loadScreenshots() async {
        if phase == .review || isImporting { return }
        phase = .loading
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            phase = .denied
            return
        }

        let importedSet = Set(existingItems.compactMap(\.sourceAssetIdentifier))
        let options = PHFetchOptions()
        let screenshot = PHAssetMediaSubtype.photoScreenshot.rawValue
        if let interval = dateInterval {
            options.predicate = NSPredicate(
                format: "(mediaSubtype & %d) != 0 AND creationDate >= %@ AND creationDate < %@",
                screenshot, interval.start as NSDate, interval.end as NSDate
            )
        } else {
            options.predicate = NSPredicate(format: "(mediaSubtype & %d) != 0", screenshot)
            options.fetchLimit = allRangeLimit
        }
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

        let result = PHAsset.fetchAssets(with: .image, options: options)
        var fetched: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in
            if !importedSet.contains(asset.localIdentifier) {
                fetched.append(asset)
            }
        }
        assets = fetched
        phase = .picking
    }

    /// 選んでいる期間（「すべて」は nil）
    private var dateInterval: DateInterval? {
        let today = calendar.startOfDay(for: Date())
        let day: Date
        switch range {
        case .today: day = today
        case .yesterday: day = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        case .pick: day = calendar.startOfDay(for: pickedDate)
        case .all: return nil
        }
        let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return DateInterval(start: day, end: end)
    }

    // MARK: - 取り込み

    private func runImport() async {
        // 選択は日付をまたいで保持されるので、今表示していない日の分も含めて取り込む
        let targets = PHAsset.fetchAssets(withLocalIdentifiers: Array(selectedIDs), options: nil)
        var targetAssets: [PHAsset] = []
        targets.enumerateObjects { asset, _, _ in targetAssets.append(asset) }
        targetAssets.sort { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        guard !targetAssets.isEmpty else { return }

        let classify = useAI && CategoryClassifier.isAvailable
        let candidates = categories.map { CategoryClassifier.Candidate(id: $0.id, name: $0.name) }
        let bulkCategory = categories.first { $0.id == bulkCategoryID }

        phase = .importing(done: 0, total: targetAssets.count)
        var rows: [ReviewRow] = []
        var importedAssets: [PHAsset] = []

        for (index, asset) in targetAssets.enumerated() {
            if let image = await fetchFullImage(for: asset),
               let saved = try? AppGroupStorage.shared.saveIsolatedImage(image) {
                var ocrText: String?
                var proposedID: UUID?
                if classify {
                    let text = await CategoryClassifier.recognizeText(in: image)
                    ocrText = text.isEmpty ? nil : text
                    proposedID = await CategoryClassifier.classify(
                        CategoryClassifier.Input(memo: "", ocrText: text, placeName: ""),
                        among: candidates
                    )
                }
                let category = classify ? categories.first(where: { $0.id == proposedID }) : bulkCategory
                let item = LogItem(
                    capturedAt: asset.creationDate ?? Date(),
                    sourceType: .photoImport,
                    imageFileName: saved.imageFileName,
                    thumbnailFileName: saved.thumbnailFileName,
                    compressedByteSize: saved.compressedByteSize,
                    originalByteSize: saved.originalByteSize,
                    voiceMemoText: "",
                    ocrText: ocrText,
                    category: category,
                    actionStatus: .todo,
                    latitude: asset.location?.coordinate.latitude,
                    longitude: asset.location?.coordinate.longitude,
                    sourceAssetIdentifier: asset.localIdentifier
                )
                modelContext.insert(item)
                rows.append(ReviewRow(item: item, proposedCategoryID: category?.id, categoryID: category?.id))
                importedAssets.append(asset)
            }
            phase = .importing(done: index + 1, total: targetAssets.count)
        }

        try? modelContext.save()
        importedCount = rows.count
        firstImportedDate = rows.first.map { calendar.startOfDay(for: $0.item.capturedAt) }

        if deleteOriginalsAfterImport && !importedAssets.isEmpty {
            // iOS の確認ダイアログが表示され、ユーザーが許可したときだけ削除される
            try? await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(importedAssets as NSArray)
            }
        }

        if classify && !rows.isEmpty {
            reviewRows = rows
            phase = .review
        } else {
            finish()
        }
    }

    private func fetchFullImage(for asset: PHAsset) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .default,
                options: options
            ) { image, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if !isDegraded {
                    continuation.resume(returning: image)
                }
            }
        }
    }
}

/// 写真アプリの画像の小さなサムネイル
private struct AssetThumbnail: View {
    let asset: PHAsset
    @State private var image: UIImage?

    var body: some View {
        Rectangle()
            .fill(AppTheme.fill)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .task(id: asset.localIdentifier) {
                image = await loadThumbnail()
            }
    }

    private func loadThumbnail() async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: 240, height: 320),
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }
}
