import SwiftData
import SwiftUI

/// 2つ目のタブ：「やること / できた！」（可愛く温かみのあるパステルデザイン）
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

    private var completionProgress: Double {
        let total = allItems.count
        guard total > 0 else { return 0 }
        return Double(doneItems.count) / Double(total)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // 1. 達成度リング付きウェルカムカード
                    progressHeaderCard

                    // 2. パステルグラデーションの「今日のまとめ」カード
                    dailySummaryCard

                    // 3. カスタムピル切替（標準セグメントを廃止して可愛く）
                    customSegmentBar

                    // 4. リスト本体
                    if displayedItems.isEmpty {
                        emptyStateCard
                    } else {
                        LazyVStack(spacing: 14) {
                            ForEach(displayedItems) { item in
                                LogCardView(item: item, showDate: true)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(AppTheme.softBackground.ignoresSafeArea())
            .navigationTitle("やること")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    // MARK: - Subviews

    private var progressHeaderCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(AppTheme.accent.opacity(0.16), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: completionProgress)
                    .stroke(
                        AngularGradient(
                            colors: [AppTheme.accent, AppTheme.lavender, AppTheme.accent],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 9, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(duration: 0.5), value: completionProgress)

                VStack(spacing: 0) {
                    Text("\(Int(completionProgress * 100))%")
                        .font(.subheadline.bold().monospacedDigit())
                    Text("達成")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 68, height: 68)

            VStack(alignment: .leading, spacing: 6) {
                Text(todoItems.isEmpty ? "ぜんぶクリア！えらい✨" : "あと \(todoItems.count) つで完了だよ🌷")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text("できた！ \(doneItems.count) 件  ・  ぜんぶで \(allItems.count) 件")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(18)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 26))
        .shadow(color: AppTheme.accent.opacity(0.08), radius: 12, x: 0, y: 6)
    }

    private var dailySummaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(AppTheme.lavender, in: Circle())

                Text("今日のまとめ")
                    .font(.subheadline.bold())

                Spacer()

                Text("オンデバイスAI")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppTheme.cardBackground.opacity(0.8), in: Capsule())
                    .foregroundStyle(.secondary)
            }

            Text(summaryMessage)
                .font(.subheadline)
                .lineSpacing(4)
                .foregroundStyle(.primary.opacity(0.88))
        }
        .padding(18)
        .background(AppTheme.pastelGradient, in: RoundedRectangle(cornerRadius: 26))
        .overlay(
            RoundedRectangle(cornerRadius: 26)
                .stroke(AppTheme.lavender.opacity(0.25), lineWidth: 1)
        )
    }

    private var summaryMessage: String {
        if allItems.isEmpty {
            return "気になる画面やカフェ・レシートを残すと、ここに今日のふりかえりが自動でまとまります☕"
        } else if todoItems.isEmpty {
            return "今日のやることはすべて完了しています！ゆっくり休んでくださいね✨"
        } else {
            return "これからやることが \(todoItems.count) 件あります。できたものからタップしてチェックを入れていきましょう🌸"
        }
    }

    private var customSegmentBar: some View {
        HStack(spacing: 8) {
            segmentPill(
                title: "これからやること",
                emoji: "📌",
                count: todoItems.count,
                status: .todo,
                activeColor: AppTheme.accent
            )
            segmentPill(
                title: "できた！",
                emoji: "🌷",
                count: doneItems.count,
                status: .done,
                activeColor: AppTheme.mint
            )
        }
        .padding(5)
        .background(AppTheme.cardBackground, in: Capsule())
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 3)
    }

    @ViewBuilder
    private func segmentPill(
        title: String,
        emoji: String,
        count: Int,
        status: ActionStatus,
        activeColor: Color
    ) -> some View {
        let isSelected = filterStatus == status
        Button {
            withAnimation(.spring(duration: 0.25)) {
                filterStatus = status
            }
        } label: {
            HStack(spacing: 5) {
                Text(emoji)
                Text(title)
                    .font(.caption.bold())
                Text("\(count)")
                    .font(.caption2.bold().monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        isSelected ? Color.white.opacity(0.28) : Color(.secondarySystemBackground),
                        in: Capsule()
                    )
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(isSelected ? activeColor : Color.clear, in: Capsule())
            .foregroundStyle(isSelected ? .white : .secondary)
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Text(filterStatus == .todo ? "🎉" : "🌸")
                .font(.system(size: 40))

            Text(filterStatus == .todo ? "やることはぜんぶ片付きました！" : "まだ「できた！」はありません")
                .font(.headline)

            Text(
                filterStatus == .todo
                    ? "タイムラインに新しいスクショやメモを追加すると、ここに並びます。"
                    : "カードの「📌 やること」をタップすると、こちらに気持ちよく移動します。"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 28))
        .shadow(color: Color.black.opacity(0.03), radius: 10, x: 0, y: 4)
    }
}
