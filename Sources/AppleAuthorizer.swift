import AuthenticationServices
import LocalAuthentication
import UIKit

// MARK: - Real Sign in with Apple authorization
//
// Drives the "Confirm with Side Button" row in SiriChatView's authorization sheet. Sign in with
// Apple is the only public API that surfaces the genuine double-click-side-button + Face ID
// prompt — Apple draws and owns that sheet, so it stacks on top of ours.
//
// ponytail: singleton like SiriVoice.shared — ASAuthorizationController needs a delegate that
// outlives the SwiftUI struct that fired the request, and one shared instance is the whole fix.
// The real sheet requires the com.apple.developer.applesignin entitlement (see project.yml),
// which free personal teams can't provision — on those builds the request fails immediately
// and we fall back to a Face ID / passcode prompt via LocalAuthentication instead.

final class AppleAuthorizer: NSObject {
    static let shared = AppleAuthorizer()

    private var completion: ((Bool) -> Void)?
    // Held for the duration of the evaluation — a deallocated LAContext cancels its own prompt.
    private var laContext: LAContext?

    /// Presents Apple's authorization sheet. Reports `true` only on a real credential; a
    /// user-cancelled request reports nothing at all, so the caller's UI stays as it was.
    func authorize(completion: @escaping (Bool) -> Void) {
        self.completion = completion
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }

    private func finish(_ authorized: Bool) {
        let report = completion
        completion = nil
        report?(authorized)
    }

    // Face ID / passcode via LocalAuthentication — needs no entitlement, so it works on
    // free-team builds where Sign in with Apple can't be provisioned. Not the double-click
    // side-button sheet, but still a genuine credential gating the plan.
    private func fallBackToDeviceOwnerAuth() {
        let context = LAContext()
        laContext = context
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            report("Device auth unavailable: \(policyError?.localizedDescription ?? "unknown")")
            finish(false)
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication,
                               localizedReason: "Authorize Siri to list your ticket for resale") { success, error in
            // The reply arrives on a private queue; the completion drives SwiftUI state.
            DispatchQueue.main.async {
                self.laContext = nil
                // Same cancel semantics as Sign in with Apple: back out, leave the sheet standing.
                if (error as? LAError)?.code == .userCancel {
                    self.completion = nil
                    return
                }
                if !success { self.report("Face ID failed: \(error?.localizedDescription ?? "unknown")") }
                self.finish(success)
            }
        }
    }

    // Failures were print-only, which is invisible on a device without Xcode attached.
    // Surface them in an alert so a dead confirm row explains itself.
    private func report(_ message: String) {
        print(message)
        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
                  let root = scene.keyWindow?.rootViewController else { return }
            let alert = UIAlertController(title: "Authorization failed", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            (root.presentedViewController ?? root).present(alert, animated: true)
        }
    }
}

extension AppleAuthorizer: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        finish(true)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        // Cancelling isn't a failure — drop the request and leave our sheet standing.
        if (error as? ASAuthorizationError)?.code == .canceled {
            completion = nil
            return
        }
        // .unknown here almost always means the App ID lacks the Sign In with Apple capability
        // (the free-team case) — fall back to Face ID / passcode so the confirm still works.
        print("Sign in with Apple failed, falling back to device auth: \(error.localizedDescription)")
        fallBackToDeviceOwnerAuth()
    }
}

extension AppleAuthorizer: ASAuthorizationControllerPresentationContextProviding {
    // A live window scene always exists by the time the sheet's confirm row can be tapped.
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        return scene.keyWindow ?? UIWindow(windowScene: scene)
    }
}
