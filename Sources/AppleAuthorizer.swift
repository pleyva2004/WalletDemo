import AuthenticationServices
import UIKit

// MARK: - Real Sign in with Apple authorization
//
// Drives the "Confirm with Side Button" row in SiriChatView's authorization sheet. Sign in with
// Apple is the only public API that surfaces the genuine double-click-side-button + Face ID
// prompt — Apple draws and owns that sheet, so it stacks on top of ours.
//
// ponytail: singleton like SiriVoice.shared — ASAuthorizationController needs a delegate that
// outlives the SwiftUI struct that fired the request, and one shared instance is the whole fix.
// Requires the com.apple.developer.applesignin entitlement (see project.yml) and a device build.

final class AppleAuthorizer: NSObject {
    static let shared = AppleAuthorizer()

    private var completion: ((Bool) -> Void)?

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
        // .unknown here almost always means the App ID lacks the Sign In with Apple capability.
        print("Sign in with Apple failed: \(error.localizedDescription)")
        finish(false)
    }
}

extension AppleAuthorizer: ASAuthorizationControllerPresentationContextProviding {
    // A live window scene always exists by the time the sheet's confirm row can be tapped.
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        return scene.keyWindow ?? UIWindow(windowScene: scene)
    }
}
