import SwiftData
import SwiftUI

/// ボトムバー 4タブ構成（タイムライン / やること / カレンダー / 設定）
/// アクションボタン起動（AppIntent）の自動シート表示 ＆ Face ID ロックを統合管理
struct MainTabView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Query private var allItems: [LogItem]

    @State private var selectedTab: AppTab = .timeline
    @State private var timelineTargetDate: Date = Date()
    @State private var biometricAuth = BiometricAuthManager()

    // Action Button (AppIntent) からの自動起動シート状態
    @State private var pendingQuickCaptureImage: UIImage?
    @State private var pendingMenuImage: UIImage?
    @State private var showActionMenuSheet = false
    @State private var showPendingCamera = false
    @State private var capturedFromPendingCamera: UIImage?
    @State private var showPendingVoiceOnly = false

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
        ZStack {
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

            if !biometricAuth.isUnlocked {
                lockOverlayView
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                handlePendingActionIfAny()
                if !biometricAuth.isUnlocked {
                    Task { await biometricAuth.authenticate() }
                }
            } else if newPhase == .background {
                biometricAuth.lockIfNeeded()
            }
        }
        .onAppear {
            handlePendingActionIfAny()
            if !biometricAuth.isUnlocked {
                Task { await biometricAuth.authenticate() }
            }
        }
        // 1案: 即スクショ＋音声メモ
        .sheet(isPresented: Binding(
            get: { pendingQuickCaptureImage != nil },
            set: { if !$0 { pendingQuickCaptureImage = nil } }
        )) {
            if let img = pendingQuickCaptureImage {
                QuickCaptureSheet(capturedImage: img, sourceType: .screenshot)
            }
        }
        // 2案: 3択メニューシート
        .sheet(isPresented: $showActionMenuSheet) {
            ActionButtonMenuSheet(
                capturedScreenshot: pendingMenuImage,
                onSelectScreenshotVoice: { img in
                    pendingQuickCaptureImage = img
                },
                onSelectQuickCamera: {
                    showPendingCamera = true
                },
                onSelectVoiceOnly: {
                    showPendingVoiceOnly = true
                }
            )
        }
        // カメラ起動
        .sheet(isPresented: $showPendingCamera) {
            CameraPickerView { image in
                capturedFromPendingCamera = image
            }
        }
        .sheet(isPresented: Binding(
            get: { capturedFromPendingCamera != nil },
            set: { if !$0 { capturedFromPendingCamera = nil } }
        )) {
            if let img = capturedFromPendingCamera {
                QuickCaptureSheet(capturedImage: img, sourceType: .camera)
            }
        }
        // 音声メモのみ（既存の VoiceMemoSheet を起動）
        .sheet(isPresented: $showPendingVoiceOnly) {
            VoiceMemoSheet { savedDate in
                timelineTargetDate = savedDate
                selectedTab = .timeline
            }
        }
    }

    private func handlePendingActionIfAny() {
        guard let pending = AppPreferences.shared.consumePendingAction() else { return }
        switch pending.action {
        case .quickVoiceCapture:
            pendingQuickCaptureImage = pending.image
        case .choiceMenu:
            pendingMenuImage = pending.image
            showActionMenuSheet = true
        case .quickCamera:
            showPendingCamera = true
        case .voiceOnly:
            showPendingVoiceOnly = true
        }
    }

    private var lockOverlayView: some View {
        VStack(spacing: 18) {
            Image(systemName: "faceid")
                .font(.system(size: 52))
                .foregroundStyle(AppTheme.accent)
            Text("ロックされています")
                .font(.title3.bold())
            if let err = biometricAuth.authError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                Task { await biometricAuth.authenticate() }
            } label: {
                Text("Face ID でロック解除")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(AppTheme.accent, in: Capsule())
                    .foregroundStyle(AppTheme.onAccent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.background.ignoresSafeArea())
    }
}
