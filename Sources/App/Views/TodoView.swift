import SwiftData
import SwiftUI

/// 2つ目のタブ：「やること」
///
/// 上に残り件数と進捗バー、その下に「未完了／完了」の切り替え、1つのリストに記録を並べる。
/// 左の丸をタップすると完了になる。
struct TodoView: View {
    @Query(sort: \LogItem.capturedAt, order: .reverse) private var allItems: [LogItem]
    @State private var filterStatus: ActionStatus = .todo

    var body: some View {
        let todoItems = allItems.filter { $0.actionStatus == .todo }
        let doneItems = allItems.filter { $0.actionStatus == .done }
        let displayed = filterStatus == .todo ? todoItems : doneItems

        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    summaryCard(todo: todoItems.count, done: doneItems.count, total: allItems.count)

                    Picker("表示", selection: $filterStatus) {
                        Text("未完了 \(todoItems.count)").tag(ActionStatus.todo)
                        Text("完了 \(doneItems.count)").tag(ActionStatus.done)
                    }
                    .pickerStyle(.segmented)

                    if displayed.isEmpty {
                        emptyState
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(displayed.enumerated()), id: \.element.id) { index, item in
                                if index > 0 {
                                    Divider().padding(.leading, 52)
                                }
                                TodoRow(item: item)
                            }
                        }
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
            .background(AppTheme.background)
            .navigationTitle("やること")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private func summaryCard(todo: Int, done: Int, total: Int) -> some View {
        let progress = total > 0 ? Double(done) / Double(total) : 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(todo)")
                    .font(.system(size: 28, weight: .bold).monospacedDigit())
                + Text(" 件 残り")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(total) 件中 \(done) 件完了")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: progress)
                .tint(AppTheme.accent)
                .animation(.easeOut(duration: 0.35), value: progress)
        }
        .padding(16)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            filterStatus == .todo ? "未完了の記録はありません" : "完了した記録はありません",
            systemImage: "checkmark.circle",
            description: Text(
                filterStatus == .todo
                    ? "タイムラインで追加した記録がここに表示されます。"
                    : "左の丸をタップすると完了になります。"
            )
        )
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }
}

/// 「やること」の1行（リマインダー風）
private struct TodoRow: View {
    @Bindable var item: LogItem

    var body: some View {
        let isDone = item.actionStatus == .done
        HStack(alignment: .top, spacing: 10) {
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    item.actionStatus = isDone ? .todo : .done
                }
            } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(isDone ? AppTheme.accent : Color(.tertiaryLabel))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? "未完了に戻す" : "完了にする")

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    CategoryInlineLabel(category: item.category)
                    Spacer(minLength: 4)
                    Text(AppFormatters.monthDayTime.string(from: item.capturedAt))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Text(item.voiceMemoText.isEmpty ? "メモなし" : item.voiceMemoText)
                    .font(.subheadline)
                    .foregroundStyle(item.voiceMemoText.isEmpty || isDone ? .secondary : .primary)
                    .lineLimit(3)

                if let place = item.placeName, !place.isEmpty {
                    Label(place, systemImage: "mappin.and.ellipse")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                LogItemActionButtons(item: item)
                    .padding(.top, 6)
            }

            LogThumbnail(fileName: item.thumbnailFileName, width: 56, height: 72)
        }
        .padding(.vertical, 12)
        .padding(.leading, 12)
        .padding(.trailing, 12)
    }
}
