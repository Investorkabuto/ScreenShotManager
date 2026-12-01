import SwiftData
import SwiftUI

/// ダイナミック表示：左の時刻の線に沿って、スクショのカードが上へ流れていく
///
/// - 「1枚ずつ止まる」がオンのときは、カードの上端が基準位置（上端から `anchor`）にそろって止まる。
/// - 基準位置からの距離に応じて、上下のカードを縮小・傾け・薄くする（`DynamicCardEffect`）。
/// - 基準位置に一番近いカードを `focusedID` で知らせる（見出しの日付に使う）。
struct DynamicTimelineFeed: View {
    let items: [LogItem]
    let effect: DynamicCardEffect
    let imageHeight: CGFloat
    let snap: Bool
    @Binding var focusedID: UUID?
    /// ここに ID を入れると、そのカードまでスクロールする
    @Binding var scrollRequest: UUID?

    @State private var viewerItem: LogItem?
    private let calendar = Calendar.current

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        DynamicTimelineRow(
                            item: item,
                            index: index,
                            showsDay: index == 0 || !calendar.isDate(items[index - 1].capturedAt, inSameDayAs: item.capturedAt),
                            isFirst: index == 0,
                            isLast: index == items.count - 1,
                            effect: effect,
                            imageHeight: imageHeight,
                            onOpenImage: { viewerItem = item }
                        )
                        .id(item.id)
                        .background {
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: FeedRowOffsetKey.self,
                                    value: [item.id: geo.frame(in: .named(Self.coordinateSpace)).minY]
                                )
                            }
                        }
                    }
                }
                .scrollTargetLayout()
                // 最後のカードも基準位置まで上げられるように
                .padding(.bottom, imageHeight + 200)
            }
            .coordinateSpace(name: Self.coordinateSpace)
            .contentMargins(.top, effect.anchor, for: .scrollContent)
            .modifier(OptionalViewAlignedScroll(enabled: snap))
            .scrollIndicators(.hidden)
            .onPreferenceChange(FeedRowOffsetKey.self) { offsets in
                let nearest = offsets.min { abs($0.value - effect.anchor) < abs($1.value - effect.anchor) }?.key
                if let nearest, nearest != focusedID {
                    focusedID = nearest
                }
            }
            .onChange(of: scrollRequest) { _, target in
                guard let target else { return }
                withAnimation(.snappy(duration: 0.45)) {
                    proxy.scrollTo(target, anchor: .top)
                }
                scrollRequest = nil
            }
            .fullScreenCover(item: $viewerItem) { item in
                LogImageViewer(item: item)
            }
        }
    }

    static let coordinateSpace = "dynamicTimelineFeed"
}

private struct FeedRowOffsetKey: PreferenceKey {
    static var defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

// MARK: - 1行（左の時刻＋カード）

private struct DynamicTimelineRow: View {
    let item: LogItem
    let index: Int
    let showsDay: Bool
    let isFirst: Bool
    let isLast: Bool
    let effect: DynamicCardEffect
    let imageHeight: CGFloat
    let onOpenImage: () -> Void

    private static let timeWidth: CGFloat = 52
    private static let railWidth: CGFloat = 16
    private static let dotY: CGFloat = 12

    var body: some View {
        let anchor = effect.anchor
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .trailing, spacing: 0) {
                if showsDay {
                    Text(AppFormatters.monthDay.string(from: item.capturedAt))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(AppFormatters.time.string(from: item.capturedAt))
                    .font(.footnote.weight(.bold).monospacedDigit())
            }
            .frame(width: Self.timeWidth, alignment: .trailing)
            .padding(.top, showsDay ? 0 : 5)
            .visualEffect { view, proxy in
                view.opacity(effectLabelOpacity(anchor: anchor, minY: proxy.frame(in: .scrollView).minY))
            }

            Color.clear.frame(width: Self.railWidth, height: 1)

            Group {
                if item.isVoiceOnly {
                    VoiceOnlyCard(item: item)
                } else {
                    ScreenshotCard(item: item, imageHeight: imageHeight, onOpenImage: onOpenImage)
                }
            }
            .modifier(DynamicCardMotion(effect: effect, index: index))
            .frame(maxWidth: .infinity)
        }
        .padding(.trailing, 12)
        .padding(.bottom, effect.gap)
        .background(alignment: .topLeading) {
            if !(isFirst && isLast) {
                GeometryReader { geo in
                    let top: CGFloat = isFirst ? Self.dotY : 0
                    let bottom: CGFloat = isLast ? Self.dotY : geo.size.height
                    Rectangle()
                        .fill(Color(.separator))
                        .frame(width: 1.5, height: max(0, bottom - top))
                        .offset(x: Self.timeWidth + Self.railWidth / 2 - 0.75, y: top)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            Circle()
                .fill(item.actionStatus == .done ? Color(.tertiaryLabel) : AppTheme.accent)
                .frame(width: 10, height: 10)
                .background(Circle().stroke(AppTheme.background, lineWidth: 6))
                .offset(x: Self.timeWidth + Self.railWidth / 2 - 5, y: Self.dotY - 5)
                .accessibilityHidden(true)
        }
    }
}

/// visualEffect の中から呼ぶため、ビューの外に置いた計算
private func effectLabelOpacity(anchor: CGFloat, minY: CGFloat) -> Double {
    let amount = Double(abs(minY - anchor) / 420)
    return 1 - 0.65 * min(amount, 1)
}

// MARK: - スクショのカード

private struct ScreenshotCard: View {
    @Bindable var item: LogItem
    let imageHeight: CGFloat
    let onOpenImage: () -> Void

    private var cardWidth: CGFloat { max(232, imageHeight * 0.46 + 106) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Color(.tertiarySystemFill)
                LogDisplayImage(item: item, maxHeight: imageHeight, maxWidth: cardWidth - 24)
            }
            .frame(height: imageHeight + 22)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                withAnimation { item.isPinned = true }
            }
            .onTapGesture(perform: onOpenImage)
            .accessibilityAction(named: "全体を表示", onOpenImage)
            .overlay(alignment: .topLeading) {
                CategoryOverlayChip(category: item.category)
                    .padding(8)
            }
            .overlay(alignment: .topTrailing) {
                DoneToggleChip(item: item)
                    .padding(8)
            }

            VStack(alignment: .leading, spacing: 6) {
                if let audio = item.audioFileName, !audio.isEmpty {
                    AudioPlayerControl(fileName: audio, savedDuration: item.audioDuration, style: .mini)
                }
                if item.voiceMemoText.isEmpty {
                    Text("メモなし")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    if item.hasAudio {
                        Label("文字起こし", systemImage: "text.alignleft")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    ExpandableText(
                        text: item.voiceMemoText,
                        foreground: item.actionStatus == .done ? .secondary : .primary
                    )
                }
                if let place = item.placeName, !place.isEmpty {
                    Label(place, systemImage: "mappin.and.ellipse")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack {
                    Spacer()
                    LogItemActionButtons(item: item)
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .frame(width: cardWidth)
        .background(AppTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.16), radius: 16, y: 10)
    }
}

// MARK: - 声だけのメモのカード

private struct VoiceOnlyCard: View {
    @Bindable var item: LogItem

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CategoryOverlayChip(category: item.category)
                Spacer()
                DoneToggleChip(item: item, onDarkGreen: true)
            }

            Label("声だけの記録", systemImage: "mic")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.8))

            if let audio = item.audioFileName, !audio.isEmpty {
                AudioPlayerControl(fileName: audio, savedDuration: item.audioDuration, style: .large)
            }

            if !item.voiceMemoText.isEmpty {
                ExpandableText(text: item.voiceMemoText, foreground: .white, linkColor: .white)
            }

            HStack {
                Spacer()
                LogItemActionButtons(item: item, iconColor: .white.opacity(0.85))
            }
        }
        .padding(14)
        .frame(width: 280)
        .background(
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.48, blue: 0.36), Color(red: 0.02, green: 0.23, blue: 0.17)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.2), radius: 16, y: 10)
    }
}
