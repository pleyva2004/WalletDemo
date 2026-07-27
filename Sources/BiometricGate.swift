import Foundation
import LocalAuthentication

/// Face ID / biometric gate behind a protocol so tests can inject success/failure.
protocol BiometricGate: Sendable {
    func authenticate(reason: String) async -> Bool
}

/// Real gate. Policy stays `.deviceOwnerAuthenticationWithBiometrics` (P5).
struct LABiometricGate: BiometricGate {
    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return false
        }
        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
