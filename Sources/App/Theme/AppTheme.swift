import SwiftUI

/// アプリ全体の可愛く温かみのあるデザインテーマ（パステル・ソフトトーン）
enum AppTheme {
    /// メインアクセント（柔らかなコーラルピンク）
    static let accent = Color(red: 0.93, green: 0.45, blue: 0.56)
    /// サブアクセント（淡いラベンダー）
    static let lavender = Color(red: 0.62, green: 0.53, blue: 0.92)
    /// 完了・ポジティブ（優しいミントグリーン）
    static let mint = Color(red: 0.30, green: 0.74, blue: 0.58)
    /// 柔らかなクリーム背景（ライトモード時）
    static let softBackground = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.systemGroupedBackground
            : UIColor(red: 0.99, green: 0.97, blue: 0.97, alpha: 1.0)
    })
    /// カード背景
    static let cardBackground = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.secondarySystemGroupedBackground
            : UIColor.white
    })
    /// 淡いピンク〜ラベンダーのグラデーション
    static var pastelGradient: LinearGradient {
        LinearGradient(
            colors: [
                accent.opacity(0.14),
                lavender.opacity(0.14)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
