import SwiftUI

/// タイムラインの表示方法
enum TimelineStyle: String, CaseIterable, Identifiable {
    /// 一覧（時刻の線に沿った横長カード）
    case simple
    /// スクショのカードが流れる表示
    case dynamic

    var id: String { rawValue }
    var label: String {
        switch self {
        case .simple: return "シンプル"
        case .dynamic: return "ダイナミック"
        }
    }
}

/// ダイナミック表示での、上下のカードの動き方
enum TimelineMotion: String, CaseIterable, Identifiable {
    /// B 案：上下のカードが奥へ倒れ込む
    case depth
    /// D 案：左右交互に傾き、中央に来るとまっすぐになる
    case scatter

    var id: String { rawValue }
    var label: String {
        switch self {
        case .depth: return "奥行き"
        case .scatter: return "写真をまく"
        }
    }
}

/// ダイナミック表示での画像の大きさ
enum TimelineImageSize: String, CaseIterable, Identifiable {
    case small, medium, large

    var id: String { rawValue }
    var label: String {
        switch self {
        case .small: return "小"
        case .medium: return "中"
        case .large: return "大"
        }
    }

    /// 画像の高さ（pt）
    var imageHeight: CGFloat {
        switch self {
        case .small: return 260
        case .medium: return 320
        case .large: return 400
        }
    }
}

/// タイムライン表示の設定値（UserDefaults に保存）
enum TimelinePrefs {
    static let styleKey = "timeline.style"
    static let motionKey = "timeline.motion"
    static let depthAngleKey = "timeline.depthAngle"
    static let scatterAngleKey = "timeline.scatterAngle"
    static let scatterOffsetKey = "timeline.scatterOffset"
    static let neighborScaleKey = "timeline.neighborScale"
    static let neighborFadeKey = "timeline.neighborFade"
    static let snapKey = "timeline.snap"
    static let imageSizeKey = "timeline.imageSize"

    static let defaultDepthAngle: Double = 30
    static let defaultScatterAngle: Double = 6
    static let defaultScatterOffset: Double = 24
    static let defaultNeighborScale: Double = 0.85
    static let defaultNeighborFade: Double = 0.45
}

/// ビューから設定値をまとめて読むためのプロパティ
struct DynamicTimelinePrefs: DynamicProperty {
    @AppStorage(TimelinePrefs.motionKey) var motion: TimelineMotion = .depth
    @AppStorage(TimelinePrefs.depthAngleKey) var depthAngle: Double = TimelinePrefs.defaultDepthAngle
    @AppStorage(TimelinePrefs.scatterAngleKey) var scatterAngle: Double = TimelinePrefs.defaultScatterAngle
    @AppStorage(TimelinePrefs.scatterOffsetKey) var scatterOffset: Double = TimelinePrefs.defaultScatterOffset
    @AppStorage(TimelinePrefs.neighborScaleKey) var neighborScale: Double = TimelinePrefs.defaultNeighborScale
    @AppStorage(TimelinePrefs.neighborFadeKey) var neighborFade: Double = TimelinePrefs.defaultNeighborFade
    @AppStorage(TimelinePrefs.snapKey) var snap: Bool = true
    @AppStorage(TimelinePrefs.imageSizeKey) var imageSize: TimelineImageSize = .medium

    func effect(anchor: CGFloat, gap: CGFloat, reduceMotion: Bool) -> DynamicCardEffect {
        DynamicCardEffect(
            motion: motion,
            depthAngle: depthAngle,
            scatterAngle: scatterAngle,
            scatterOffset: scatterOffset,
            neighborScale: neighborScale,
            neighborFade: neighborFade,
            reduceMotion: reduceMotion,
            anchor: anchor,
            gap: gap
        )
    }

    func resetToDefaults() {
        motion = .depth
        depthAngle = TimelinePrefs.defaultDepthAngle
        scatterAngle = TimelinePrefs.defaultScatterAngle
        scatterOffset = TimelinePrefs.defaultScatterOffset
        neighborScale = TimelinePrefs.defaultNeighborScale
        neighborFade = TimelinePrefs.defaultNeighborFade
        snap = true
        imageSize = .medium
    }
}

/// 中央（基準位置）からの距離に応じて、カードの大きさ・傾き・薄さを決める
struct DynamicCardEffect: Sendable, Equatable {
    var motion: TimelineMotion
    var depthAngle: Double
    var scatterAngle: Double
    var scatterOffset: Double
    var neighborScale: Double
    var neighborFade: Double
    /// iPhone の「視差効果を減らす」がオン
    var reduceMotion: Bool
    /// カードがぴったり止まる位置（スクロール領域の上端からの距離）
    var anchor: CGFloat
    /// カード同士の間隔
    var gap: CGFloat

    struct Values {
        var scale: Double = 1
        var opacity: Double = 1
        var rotation: Double = 0
        var tilt: Double = 0
        var offsetX: Double = 0
    }

    /// - Parameters:
    ///   - minY: スクロール領域の中でのカードの上端
    ///   - height: カードの高さ
    ///   - index: 並び順（D 案で左右を交互にするため）
    func values(minY: CGFloat, height: CGFloat, index: Int) -> Values {
        let distance = Double((minY - anchor) / max(height + gap, 1))
        let amount = abs(distance)
        let k = min(amount, 1)
        guard !reduceMotion else {
            return Values(opacity: 1 - 0.3 * k)
        }
        let shrink = 1 - (1 - neighborScale) * k
        switch motion {
        case .depth:
            let clamped = max(-1.3, min(1.3, distance))
            // 通り過ぎたカード（上）は少し強めに薄くする
            let fade = distance < 0 ? min(1, neighborFade * 1.3) : neighborFade
            return Values(
                scale: shrink,
                opacity: 1 - fade * min(amount / 1.2, 1),
                tilt: -clamped * depthAngle
            )
        case .scatter:
            let side: Double = index.isMultiple(of: 2) ? -1 : 1
            let fade = distance < 0 ? min(1, neighborFade * 1.3) : neighborFade * 0.7
            return Values(
                scale: shrink,
                opacity: 1 - fade * k,
                rotation: side * scatterAngle * k,
                offsetX: side * scatterOffset * k
            )
        }
    }

    /// 左の時刻の薄さ
    func labelOpacity(minY: CGFloat) -> Double {
        let amount = Double(abs(minY - anchor) / 420)
        return 1 - 0.65 * min(amount, 1)
    }
}

/// カードにダイナミック表示の動きを付ける
struct DynamicCardMotion: ViewModifier {
    let effect: DynamicCardEffect
    let index: Int

    func body(content: Content) -> some View {
        content.visualEffect { view, proxy in
            let frame = proxy.frame(in: .scrollView)
            let v = effect.values(minY: frame.minY, height: frame.height, index: index)
            return view
                .rotation3DEffect(.degrees(v.tilt), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                .rotationEffect(.degrees(v.rotation))
                .scaleEffect(v.scale)
                .offset(x: v.offsetX)
                .opacity(v.opacity)
        }
    }
}

/// 「1枚ずつ止まる」がオンのときだけ、カードの位置で止まるスクロールにする
struct OptionalViewAlignedScroll: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.scrollTargetBehavior(.viewAligned)
        } else {
            content
        }
    }
}
