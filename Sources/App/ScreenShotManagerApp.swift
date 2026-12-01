import SwiftData
import SwiftUI

@main
struct ScreenShotManagerApp: App {
    private let sharedModelContainer: ModelContainer = {
        do {
            return try AppGroupStorage.makeSharedModelContainer()
        } catch {
            fatalError("Shared ModelContainer の初期化に失敗しました: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            MainTabView()
        }
        .modelContainer(sharedModelContainer)
    }
}
