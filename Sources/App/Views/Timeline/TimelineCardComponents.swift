import SwiftData
import SwiftUI
import UIKit

// MARK: - 大きく表示する画像

/// カードに大きく出す画像のキャッシュ（サムネイルでは粗いので、元画像を縮小して読む）
final class DisplayImageCache: @unchecked Sendable {
    static let shared = DisplayImageCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 40
    }

    func cached(_ fileName: String) -> UIImage? {
        cache.object(forKey: fileName as NSString)
    }

    func load(_ fileName: String, maxPixelSize: Int = 1400) async -> UIImage? {
        if let hit = cached(fileName) { return hit }
        let image = await Task.detached(priority: .userInitiated) {
            AppGroupStorage.shared.loadDownsampledImage(named: fileName, maxPixelSize: maxPixelSize)
        }.value
        if let image { cache.setObject(image, forKey: fileName as NSString) }
        return image
    }
}

/// 記録の画像を、縦横比を保ったまま指定の高さに収めて表示する
struct LogDisplayImage: View {
    let item: LogItem
    let maxHeight: CGFloat
    let maxWidth: CGFloat

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let shown = image ?? DisplayImageCache.shared.cached(item.imageFileName)
                ?? ThumbnailCache.shared.image(named: item.thumbnailFileName) {
                Image(uiImage: shown)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: maxWidth, maxHeight: maxHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(AppTheme.fill)
                    .frame(width: maxHeight * 0.46, height: maxHeight)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .task(id: item.imageFileName) {
            image = await DisplayImageCache.shared.load(item.imageFileName)
        }
        .accessibilityLabel("記録の画像")
    }
}

/// 画像の全体表示（ピンチで拡大）
struct LogImageViewer: View {
    @Environment(\.dismiss) private var dismiss
    let item: LogItem

    @State private var scale: CGFloat = 1
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { scale = max(1, $0.magnification) }
                            .onEnded { _ in withAnimation(.snappy) { scale = 1 } }
                    )
                    .padding(.vertical, 50)
            } else {
                ProgressView().tint(.white)
            }
        }
        .overlay(alignment: .top) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.18), in: Circle())
                }
                .accessibilityLabel("閉じる")
                Spacer()
                Text(AppFormatters.monthDayTime.string(from: item.capturedAt))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.18), in: Capsule())
            }
            .padding(.horizontal)
        }
        .task {
            image = await DisplayImageCache.shared.load(item.imageFileName, maxPixelSize: 2400)
                ?? LogItemActions.fullImage(for: item)
        }
    }
}

// MARK: - 「やること／完了」ボタン（カードの右上に固定）

struct DoneToggleChip: View {
    @Bindable var item: LogItem
    /// 緑の音声カードの上に置くとき
    var onDarkGreen: Bool = false

    var body: some View {
        let isDone = item.actionStatus == .done
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                item.actionStatus = isDone ? .todo : .done
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isDone ? "checkmark.circle" : "circle")
                Text(isDone ? "完了" : "やること")
            }
            .font(.footnote.weight(.bold))
            .padding(.leading, 7)
            .padding(.trailing, 11)
            .frame(height: 32)
            .foregroundStyle(foreground(isDone))
            .background(background(isDone), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isDone ? "完了。タップでやることに戻す" : "やること。タップで完了にする")
    }

    private func foreground(_ isDone: Bool) -> Color {
        if isDone { return onDarkGreen ? Color(red: 0.02, green: 0.33, blue: 0.25) : AppTheme.onAccent }
        return .white
    }

    private func background(_ isDone: Bool) -> Color {
        if isDone { return onDarkGreen ? .white : AppTheme.accent }
        return onDarkGreen ? .white.opacity(0.18) : .black.opacity(0.5)
    }
}

/// カードの左上に重ねるカテゴリー
struct CategoryOverlayChip: View {
    let category: LogCategory?

    var body: some View {
        Label(category?.name ?? "未分類", systemImage: category?.iconName ?? CategoryIcon.uncategorized)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(.black.opacity(0.5), in: Capsule())
    }
}

// MARK: - 2行まで表示して「続きを読む」で広げる文章

struct ExpandableText: View {
    let text: String
    var lineLimit: Int = 2
    var foreground: Color = .primary
    var linkColor: Color = AppTheme.accent

    @State private var isExpanded = false

    /// 2行に収まりそうな長さ（カード幅でおよそ34文字）を超えたら「続きを読む」を出す
    private var isLong: Bool { text.count > 34 || text.contains("\n") }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(foreground)
                .lineLimit(isExpanded ? nil : lineLimit)
                .fixedSize(horizontal: false, vertical: true)
            if isLong {
                Button(isExpanded ? "閉じる" : "続きを読む") {
                    withAnimation(.snappy(duration: 0.2)) { isExpanded.toggle() }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(linkColor)
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 録音の再生

/// 波形（再生済みの部分を濃く表示）
struct WaveformView: View {
    let samples: [Float]
    let progress: Double
    let playedColor: Color
    let restColor: Color
    var barCount: Int = 48

    var body: some View {
        GeometryReader { geo in
            let levels = samples.isEmpty ? Array(repeating: Float(0.25), count: barCount) : samples
            let playedBars = Int((Double(levels.count) * progress).rounded(.down))
            HStack(alignment: .center, spacing: 1.5) {
                ForEach(levels.indices, id: \.self) { index in
                    Capsule()
                        .fill(index < playedBars ? playedColor : restColor)
                        .frame(height: max(3, geo.size.height * CGFloat(0.15 + 0.85 * levels[index])))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// 録音の再生バー
struct AudioPlayerControl: View {
    enum Style { case mini, large }

    let fileName: String
    let savedDuration: Double?
    var style: Style = .mini

    @State private var samples: [Float] = []
    private var playback: AudioPlaybackController { AudioPlaybackController.shared }

    var body: some View {
        let isCurrent = playback.isCurrent(fileName)
        let isPlaying = isCurrent && playback.isPlaying
        let total = isCurrent && playback.duration > 0 ? playback.duration : (savedDuration ?? 0)
        let elapsed = isCurrent ? playback.currentTime : 0
        let progress = total > 0 ? elapsed / total : 0

        Group {
            switch style {
            case .mini:
                HStack(spacing: 8) {
                    playButton(isPlaying: isPlaying, size: 32, fill: AppTheme.accent, icon: AppTheme.onAccent)
                    WaveformView(samples: samples, progress: progress, playedColor: AppTheme.accent, restColor: AppTheme.accent.opacity(0.35))
                        .frame(height: 22)
                    Text("\(formatAudioTime(elapsed)) / \(formatAudioTime(total))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    rateButton(color: AppTheme.accent, bordered: false)
                }
                .padding(.leading, 6)
                .padding(.trailing, 8)
                .padding(.vertical, 6)
                .background(AppTheme.accentSoft, in: RoundedRectangle(cornerRadius: 14))
            case .large:
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        playButton(isPlaying: isPlaying, size: 54, fill: .white, icon: Color(red: 0.02, green: 0.33, blue: 0.25))
                        WaveformView(samples: samples, progress: progress, playedColor: .white, restColor: .white.opacity(0.35))
                            .frame(height: 46)
                    }
                    HStack {
                        Text("\(formatAudioTime(elapsed)) / \(formatAudioTime(total))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.85))
                        Spacer()
                        rateButton(color: .white, bordered: true)
                    }
                }
            }
        }
        .task(id: fileName) {
            samples = await AudioWaveform.samples(for: fileName)
        }
    }

    private func playButton(isPlaying: Bool, size: CGFloat, fill: Color, icon: Color) -> some View {
        Button {
            playback.toggle(fileName: fileName)
        } label: {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(icon)
                .frame(width: size, height: size)
                .background(fill, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPlaying ? "一時停止" : "録音を再生")
    }

    private func rateButton(color: Color, bordered: Bool) -> some View {
        Button {
            playback.cycleRate()
        } label: {
            Text(String(format: "%.1f×", playback.rate))
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .padding(.horizontal, bordered ? 8 : 0)
                .padding(.vertical, bordered ? 2 : 0)
                .overlay {
                    if bordered {
                        RoundedRectangle(cornerRadius: 8).strokeBorder(color.opacity(0.5))
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("再生速度 \(String(format: "%.1f", playback.rate)) 倍")
    }
}
