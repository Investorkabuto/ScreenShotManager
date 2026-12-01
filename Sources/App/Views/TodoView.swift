import SwiftData
import SwiftUI

/// 2つ目のタブ：「📌 やること / ✅ できた！」＋ オンデバイスAI 今日のまとめ
struct TodoView: View {
    @Query(sort: \LogItem.capturedAt, order: .reverse) private var allItems: [LogItem]
    @State private var filterStatus: ActionStatus = .todo

    private var todoItems: [LogItem] {
        allItems.filter { $0.actionStatus == .todo }
    }

    private var doneItems: [LogItem] {
        allItems.filter { $0.actionStatus == .done }
    }

    private var displayedItems: [LogItem] {
        filterStatus == .todo ? todoItems : doneItems
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // オンデバイスAI 今日のまとめカード（Phase 3 で Foundation Models 連携）
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("今日のまとめ（オンデバイスAI）", systemImage: "sparkles")
                                .font(.caption.bold())
                                .foregroundStyle(.tint)
                            Spacer()
                            Text("端末内処理")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text("これからやることが \(todoItems.count) 件、できた！が \(doneItems.count) 件あります。Apple Intelligence 対応機種では1日の自動要約がここに表示されます。")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                    .padding(16)
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 24))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(Color.accentColor.opacity(0.35), lineWidth: 1)
                    )

                    // やること / できた！切替セグメント
                    Picker("ステータス", selection: $filterStatus) {
                        Text("📌 やること (\(todoItems.count))").tag(ActionStatus.todo)
                        Text("✅ できた！ (\(doneItems.count))").tag(ActionStatus.done)
                    }
                    .pickerStyle(.segmented)

                    if displayedItems.isEmpty {
                        ContentUnavailableView(
                            filterStatus == .todo ? "やることが全部片付きました！" : "まだ完了した記録がありません",
                            systemImage: filterStatus == .todo ? "party.popper" : "checkmark.circle",
                            description: Text("カードの「📌 やること」をタップすると「✅ できた！」へ移動します。")
                        )
                        .padding(.top, 32)
                    } else {
                        LazyVStack(spacing: 14) {
                            ForEach(displayedItems) { item in
                                LogCardView(item: item, showDate: true)
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("やること")
        }
    }
}
