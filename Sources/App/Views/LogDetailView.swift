import MapKit
import SwiftData
import SwiftUI

/// 記録の詳細画面（画像ピンチ拡大・音声再生・メモ＆カテゴリー編集・MapKit自動地図・@アカウント直リンク・OCRテキスト確認）
struct LogDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Query(sort: [SortDescriptor(\LogCategory.sortOrder), SortDescriptor(\LogCategory.createdAt)])
    private var categories: [LogCategory]

    @Bindable var item: LogItem

    @State private var zoomScale: CGFloat = 1.0
    @State private var selectedCategoryID: UUID?
    @State private var isScanningOCR = false
    @State private var mapSearchQuery = ""
    @State private var isSearchingMap = false
    @State private var mapCameraPosition: MapCameraPosition = .automatic

    private var fullImage: UIImage? {
        guard !item.imageFileName.isEmpty else { return nil }
        return AppGroupStorage.shared.loadImage(named: item.imageFileName)
            ?? AppGroupStorage.shared.loadImage(named: item.thumbnailFileName)
    }

    private var combinedText: String {
        [item.voiceMemoText, item.ocrText ?? ""].joined(separator: "\n")
    }

    private var detectedHandles: [String] {
        OCRService.extractSocialHandles(from: combinedText)
    }

    private var coordinate: CLLocationCoordinate2D? {
        guard let lat = item.latitude, let lon = item.longitude else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. 画像プレビュー（ピンチ拡大対応）
                    if let img = fullImage {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 360)
                            .scaleEffect(zoomScale)
                            .gesture(
                                MagnifyGesture()
                                    .onChanged { value in
                                        zoomScale = min(max(1.0, value.magnification), 3.0)
                                    }
                                    .onEnded { _ in
                                        withAnimation(.spring) { zoomScale = 1.0 }
                                    }
                            )
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
                    }

                    // 2. 録音再生・ステータス・カテゴリー・メモ編集
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            StatusToggleButton(item: item)
                            Spacer()
                            Button {
                                item.isPinned.toggle()
                            } label: {
                                Label(
                                    item.isPinned ? "ピン留め中" : "ピン留め",
                                    systemImage: item.isPinned ? "star.fill" : "star"
                                )
                                .font(.caption.bold())
                                .foregroundStyle(item.isPinned ? AppTheme.pin : .secondary)
                            }
                        }

                        if let audio = item.audioFileName, !audio.isEmpty {
                            AudioPlayerControl(fileName: audio, savedDuration: item.audioDuration, style: .regular)
                        }

                        CategoryChipPicker(categories: categories, selection: $selectedCategoryID)
                            .onChange(of: selectedCategoryID) { _, newID in
                                item.category = categories.first(where: { $0.id == newID })
                            }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("メモ（編集できます）")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            TextField("ひとことメモを入力…", text: $item.voiceMemoText, axis: .vertical)
                                .lineLimit(2...6)
                                .padding(10)
                                .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 10))
                        }

                        if let yen = item.extractedAmountYen {
                            HStack {
                                Label("抽出された金額メモ", systemImage: "yensign.circle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("¥\(yen.formatted())")
                                    .font(.subheadline.bold())
                            }
                        }
                    }
                    .padding(14)
                    .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))

                    // 3. スマートリンク（@アカウント直リンク ＆ インスタ検索）
                    if !detectedHandles.isEmpty || !(item.placeName ?? "").isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("スマートリンク", systemImage: "link.circle.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(AppTheme.accent)

                            ForEach(detectedHandles, id: \.self) { handle in
                                Button {
                                    if let url = URL(string: "https://www.instagram.com/\(handle)/") {
                                        openURL(url)
                                    }
                                } label: {
                                    HStack {
                                        Text("@\(handle) を Instagram で開く")
                                            .font(.subheadline.bold())
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                    }
                                    .padding(12)
                                    .background(AppTheme.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                                }
                            }

                            if let place = item.placeName, !place.isEmpty {
                                Button {
                                    let encoded = place.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                                    if let url = URL(string: "https://www.instagram.com/explore/search/keyword/?q=\(encoded)") {
                                        openURL(url)
                                    }
                                } label: {
                                    HStack {
                                        Text("「\(place)」を Instagram で探す")
                                            .font(.caption.bold())
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                    }
                                    .padding(10)
                                    .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                        .padding(14)
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
                    }

                    // 4. MapKit 自動地図カード（GPS または 店名検索）
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("場所・マップ", systemImage: "mappin.and.ellipse")
                                .font(.subheadline.bold())
                                .foregroundStyle(AppTheme.accent)
                            Spacer()
                            if let place = item.placeName, !place.isEmpty {
                                Text(place)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if let coord = coordinate {
                            Map(position: $mapCameraPosition) {
                                Marker(item.placeName ?? "記録した場所", coordinate: coord)
                                    .tint(AppTheme.accent)
                            }
                            .frame(height: 160)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .onAppear {
                                mapCameraPosition = .region(MKCoordinateRegion(
                                    center: coord,
                                    span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
                                ))
                            }

                            Button {
                                let mapItem = MKMapItem(placemark: MKPlacemark(coordinate: coord))
                                mapItem.name = item.placeName ?? "記録した場所"
                                mapItem.openInMaps()
                            } label: {
                                Label("Apple マップで開く", systemImage: "map.fill")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 10))
                            }
                        }

                        HStack(spacing: 8) {
                            TextField("店名・カフェ名で地図を紐づける…", text: $mapSearchQuery)
                                .font(.caption)
                                .padding(9)
                                .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 10))

                            Button {
                                Task { await searchPlaceOnMap() }
                            } label: {
                                Text(isSearchingMap ? "検索中…" : "地図検索")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 10))
                                    .foregroundStyle(AppTheme.onAccent)
                            }
                            .disabled(mapSearchQuery.trimmingCharacters(in: .whitespaces).isEmpty || isSearchingMap)
                        }
                    }
                    .padding(14)
                    .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))

                    // 5. Vision OCR 抽出テキスト
                    if fullImage != nil {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("画像内の文字（オンデバイス OCR）", systemImage: "doc.text.viewfinder")
                                    .font(.subheadline.bold())
                                Spacer()
                                Button {
                                    Task { await runOCR() }
                                } label: {
                                    Text(isScanningOCR ? "読み取り中…" : "再スキャン")
                                        .font(.caption.bold())
                                }
                                .disabled(isScanningOCR)
                            }

                            if let ocr = item.ocrText, !ocr.isEmpty {
                                Text(ocr)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 10))
                            } else {
                                Text("文字はまだ抽出されていません。「再スキャン」で画像内の文字を読み取れます。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(14)
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
                    }
                }
                .padding()
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("記録の詳細")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .onAppear {
                selectedCategoryID = item.category?.id
            }
        }
    }

    private func runOCR() async {
        guard let img = fullImage else { return }
        isScanningOCR = true
        if let text = await OCRService.recognizeText(from: img) {
            item.ocrText = text
            if item.extractedAmountYen == nil {
                item.extractedAmountYen = OCRService.extractApproximateYenAmount(from: text)
            }
        }
        isScanningOCR = false
    }

    private func searchPlaceOnMap() async {
        let query = mapSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        isSearchingMap = true
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let response = try? await MKLocalSearch(request: request).start(),
           let first = response.mapItems.first {
            let coord = first.placemark.coordinate
            item.latitude = coord.latitude
            item.longitude = coord.longitude
            item.placeName = first.name ?? query
            mapCameraPosition = .region(MKCoordinateRegion(
                center: coord,
                span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
            ))
        }
        isSearchingMap = false
    }
}
