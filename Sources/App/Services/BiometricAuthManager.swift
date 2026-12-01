import LocalAuthentication
import Observation
import SwiftUI

/// Face ID / Touch ID アプリロック管理
@MainActor
@Observable
final class BiometricAuthManager {
    var isUnlocked: Bool = true
    var authError: String?

    init() {
        if AppPreferences.shared.isFaceIDLockEnabled {
            isUnlocked = false
        }
    }

    func lockIfNeeded() {
        if AppPreferences.shared.isFaceIDLockEnabled {
            isUnlocked = false
        }
    }

    func authenticate() async {
        guard AppPreferences.shared.isFaceIDLockEnabled else {
            isUnlocked = true
            return
        }

        let context = LAContext()
        var error: NSError?

        let policy: LAPolicy = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            ? .deviceOwnerAuthenticationWithBiometrics
            : .deviceOwnerAuthentication

        do {
            let success = try await context.evaluatePolicy(
                policy,
                localizedReason: "ScreenShotManager のロックを解除します"
            )
            isUnlocked = success
            authError = nil
        } catch {
            authError = "認証できませんでした。もう一度お試しください。"
            isUnlocked = false
        }
    }
}
