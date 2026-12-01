import SwiftUI
import UIKit

/// アプリ全体のデザインテーマ（システムのグレー系 ＋ エメラルドグリーン1色）
///
/// 色はすべてここで定義し、各画面では `Color.accentColor` や `.green` を直接使わない。
enum AppTheme {
    /// アクセント（エメラルドグリーン）。ライトは白背景で読める濃さ、ダークは明るめ。
    static let accent = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 47 / 255, green: 209 / 255, blue: 161 / 255, alpha: 1)   // #2FD1A1
            : UIColor(red: 0 / 255, green: 145 / 255, blue: 107 / 255, alpha: 1)    // #00916B
    })

    /// アクセント色の上に載せる文字・アイコンの色
    static let onAccent = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0 / 255, green: 38 / 255, blue: 27 / 255, alpha: 1)      // #00261B
            : UIColor.white
    })

    /// アクセントの薄い背景（選択中の行・完了バッジなど）
    static let accentSoft = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 47 / 255, green: 209 / 255, blue: 161 / 255, alpha: 0.16)
            : UIColor(red: 0 / 255, green: 145 / 255, blue: 107 / 255, alpha: 0.12)
    })

    /// 画面の背景
    static let background = Color(.systemGroupedBackground)
    /// カードの背景
    static let card = Color(.secondarySystemGroupedBackground)
    /// 控えめな塗り（ボタン背景・プレースホルダーなど）
    static let fill = Color(.tertiarySystemFill)

    /// ピン留めの星
    static let pin = Color.orange

    static let cardCornerRadius: CGFloat = 14
}

/// 何度も使う日付フォーマッタ（毎回生成しない）
enum AppFormatters {
    private static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = format
        return f
    }

    /// 10:24
    static let time = make("HH:mm")
    /// 12/1
    static let monthDay = make("M/d")
    /// 12/1 10:24
    static let monthDayTime = make("M/d HH:mm")
    /// 12月1日（火）
    static let dayTitle = make("M月d日（E）")
    /// 火
    static let weekday = make("E")
    /// 1
    static let dayNumber = make("d")
    /// 2026年12月
    static let month = make("yyyy年M月")
}
