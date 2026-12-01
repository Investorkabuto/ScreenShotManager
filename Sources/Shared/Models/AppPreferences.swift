import Foundation
import UIKit

/// アクションボタン押下時の動作モード（設定メニューからいつでも切替可能）
public enum ActionButtonBehavior: String, CaseIterable, Identifiable, Sendable {
    case screenshotWithVoice = "screenshotWithVoice" // 1案: 即スクショ＋音声メモシート
    case choiceMenu = "choiceMenu"                   // 2案: 3択メニュー表示
    case screenshotSilent = "screenshotSilent"       // 3案: スクショだけ即保存

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .screenshotWithVoice: return "即スクショ＋音声メモ"
        case .choiceMenu: return "3択メニューを表示"
        case .screenshotSilent: return "スクショだけ即保存"
        }
    }

    public var subtitle: String {
        switch self {
        case .screenshotWithVoice: return "押した瞬間にスクショを撮り、すぐ音声メモシートを開きます（おすすめ）"
        case .choiceMenu: return "スクショ / カメラ / 音声メモ の3つから選べます"
        case .screenshotSilent: return "画面を開かず、裏でそのままタイムラインへ保存します"
        }
    }
}

/// App Group で共有するユーザー設定（本体アプリ & AppIntents 間で同期）
public final class AppPreferences: Sendable {
    public static let shared = AppPreferences()

    private let defaults: UserDefaults

    private enum Keys {
        static let actionButtonBehavior = "actionButtonBehavior"
        static let faceIDLockEnabled = "faceIDLockEnabled"
        static let smartCompressionDays = "smartCompressionDays"
        static let pendingActionType = "pendingActionType"
        static let pendingImageFileName = "pendingImageFileName"
    }

    public enum PendingLaunchAction: String, Sendable {
        case quickVoiceCapture
        case choiceMenu
        case quickCamera
        case voiceOnly
    }

    private init() {
        self.defaults = UserDefaults(suiteName: AppGroupStorage.appGroupIdentifier) ?? .standard
    }

    public var actionButtonBehavior: ActionButtonBehavior {
        get {
            guard let raw = defaults.string(forKey: Keys.actionButtonBehavior),
                  let val = ActionButtonBehavior(rawValue: raw) else {
                return .screenshotWithVoice
            }
            return val
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.actionButtonBehavior)
        }
    }

    public var isFaceIDLockEnabled: Bool {
        get { defaults.bool(forKey: Keys.faceIDLockEnabled) }
        set { defaults.set(newValue, forKey: Keys.faceIDLockEnabled) }
    }

    public var smartCompressionDays: Int {
        get {
            let val = defaults.integer(forKey: Keys.smartCompressionDays)
            return val > 0 ? val : 30
        }
        set {
            defaults.set(newValue, forKey: Keys.smartCompressionDays)
        }
    }

    // MARK: - Pending Action Bridge (AppIntent -> MainApp)

    public func setPendingAction(_ action: PendingLaunchAction, tempImage: UIImage? = nil) {
        defaults.set(action.rawValue, forKey: Keys.pendingActionType)
        if let tempImage, let data = tempImage.jpegData(compressionQuality: 0.9) {
            let fileName = "pending_capture_\(UUID().uuidString).jpg"
            let url = AppGroupStorage.shared.containerURL.appendingPathComponent(fileName)
            try? data.write(to: url, options: .atomic)
            defaults.set(fileName, forKey: Keys.pendingImageFileName)
        } else {
            defaults.removeObject(forKey: Keys.pendingImageFileName)
        }
    }

    public func consumePendingAction() -> (action: PendingLaunchAction, image: UIImage?)? {
        guard let raw = defaults.string(forKey: Keys.pendingActionType),
              let action = PendingLaunchAction(rawValue: raw) else {
            return nil
        }
        defaults.removeObject(forKey: Keys.pendingActionType)

        var loadedImage: UIImage?
        if let fileName = defaults.string(forKey: Keys.pendingImageFileName) {
            defaults.removeObject(forKey: Keys.pendingImageFileName)
            let url = AppGroupStorage.shared.containerURL.appendingPathComponent(fileName)
            if let data = try? Data(contentsOf: url) {
                loadedImage = UIImage(data: data)
            }
            try? FileManager.default.removeItem(at: url)
        }
        return (action, loadedImage)
    }
}
