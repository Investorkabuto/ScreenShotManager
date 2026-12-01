import SwiftData
import SwiftUI

@main
struct ScreenShotManagerApp: App {
    private let sharedModelContainer: ModelContainer

    init() {
        do {
            sharedModelContainer = try AppGroupStorage.makeSharedModelContainer()
        } catch {
            fatalError("Shared ModelContainer の初期化に失敗しました: \(error)")
        }
        // 初回起動時の初期カテゴリー登録と、旧バージョンのカテゴリー名からの移行
        CategoryStore.prepare(in: ModelContext(sharedModelContainer))
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .tint(AppTheme.accent)
        }
        .modelContainer(sharedModelContainer)
    }
}
