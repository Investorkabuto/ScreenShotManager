import SwiftData
import SwiftUI

/// 3つ目のタブ：月間カレンダー（記録ありドット付き＋選択日の記録プレビュー）
struct CalendarTabView: View {
    @Query(sort: \LogItem.capturedAt, order: .reverse) private var allItems: [LogItem]
    let onJumpToTimeline: (Date) -> Void

    @State private var displayedMonth: Date = Date()
    @State private var selectedDate: Date = Date()

    private let calendar = Calendar.current
    private let weekdays = ["日", "月", "火", "水", "木", "金", "土"]

    private var monthDays: [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
              let firstWeek = calendar.dateInterval(of: .weekOfMonth, for: monthInterval.start) else {
            return []
        }

        let range = calendar.range(of: .day, in: .month, for: displayedMonth) ?? 1..<31
        let leadingEmptyCount = calendar.dateComponents([.day], from: firstWeek.start, to: monthInterval.start).day ?? 0

        var result: [Date?] = Array(repeating: nil, count: max(0, leadingEmptyCount))
        for day in range {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthInterval.start) {
                result.append(date)
            }
        }
        return result
    }

    private var selectedDateItems: [LogItem] {
        allItems.filter { calendar.isDate($0.capturedAt, inSameDayAs: selectedDate) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 月切替ヘッダー
                    HStack {
                        Button {
                            if let prev = calendar.date(byAdding: .month, value: -1, to: displayedMonth) {
                                displayedMonth = prev
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .frame(width: 34, height: 34)
                                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 12))
                        }

                        Spacer()

                        Text(monthTitle(displayedMonth))
                            .font(.headline)

                        Spacer()

                        Button {
                            if let next = calendar.date(byAdding: .month, value: 1, to: displayedMonth) {
                                displayedMonth = next
                            }
                        } label: {
                            Image(systemName: "chevron.right")
                                .frame(width: 34, height: 34)
                                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }

                    // 月間カレンダーカード
                    VStack(spacing: 10) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                            ForEach(weekdays, id: \.self) { dow in
                                Text(dow)
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                            }

                            ForEach(Array(monthDays.enumerated()), id: \.offset) { _, dateOpt in
                                if let date = dateOpt {
                                    let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
                                    let hasItems = allItems.contains { calendar.isDate($0.capturedAt, inSameDayAs: date) }

                                    Button {
                                        selectedDate = date
                                    } label: {
                                        VStack(spacing: 3) {
                                            Text("\(calendar.component(.day, from: date))")
                                                .font(.subheadline.weight(isSelected ? .bold : .regular))
                                            Circle()
                                                .fill(hasItems ? (isSelected ? Color.white : Color.accentColor) : Color.clear)
                                                .frame(width: 5, height: 5)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(
                                            isSelected ? Color.accentColor : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 14)
                                        )
                                        .foregroundStyle(isSelected ? .white : .primary)
                                    }
                                } else {
                                    Color.clear.frame(height: 36)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 24))

                    // 選択日の記録プレビュー
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("\(dayTitle(selectedDate))の記録（\(selectedDateItems.count)件）")
                                .font(.subheadline.bold())
                            Spacer()
                            if !selectedDateItems.isEmpty {
                                Button("タイムラインで見る →") {
                                    onJumpToTimeline(selectedDate)
                                }
                                .font(.caption.bold())
                            }
                        }

                        if selectedDateItems.isEmpty {
                            Text("この日の記録はありません")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(24)
                                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 24))
                        } else {
                            ForEach(selectedDateItems) { item in
                                LogCardView(item: item, showDate: false)
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("カレンダー")
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "yyyy年M月"
        return f.string(from: date)
    }

    private func dayTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M月d日(E)"
        return f.string(from: date)
    }
}
