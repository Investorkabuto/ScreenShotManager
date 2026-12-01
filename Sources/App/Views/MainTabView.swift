import SwiftData
import SwiftUI

/// ボトムバー 4タブ構成（タイムライン / やること / カレンダー / 設定）
struct MainTabView: View {
    @Query private var allItems: [LogItem]
    @State private var selectedTab: AppTab = .timeline
    @State private var timelineTargetDate: Date = Date()

    enum AppTab: Hashable {
        case timeline
        case todo
        case calendar
        case settings
    }

    private var todoCount: Int {
        allItems.filter { $0.actionStatus == .todo }.count
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            TimelineView(selectedDate: $timelineTargetDate)
                .tabItem {
                    Label("タイムライン", systemImage: "clock.fill")
                }
                .tag(AppTab.timeline)

            TodoView()
                .tabItem {
                    Label("やること", systemImage: "pin.fill")
                }
                .badge(todoCount > 0 ? todoCount : 0)
                .tag(AppTab.todo)

            CalendarTabView { pickedDate in
                timelineTargetDate = pickedDate
                selectedTab = .timeline
            }
            .tabItem {
                Label("カレンダー", systemImage: "calendar")
            }
            .tag(AppTab.calendar)

            SettingsView()
                .tabItem {
                    Label("設定", systemImage: "gearshape.fill")
                }
                .tag(AppTab.settings)
        }
        .tint(AppTheme.accent)
    }
}
