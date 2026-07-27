import Foundation
import MessageUI
import UIKit

struct ComposePayload: Equatable {
    let recipient: String
    let body: String
}

/// The message body TEMPLATE lives in code; the data (friend, event) comes from
/// fixtures (C8) — so changing the event/friend stays a one-file edit.
enum UpdateMessage {
    static func payload(from fixtures: DemoFixtures = .shared) -> ComposePayload {
        let friend = fixtures.friend
        let body = "Hi \(friend.name), I've transferred your ticket to \(fixtures.ticket.eventName) — "
                 + "it'll show up in your Wallet shortly. See you there!"
        return ComposePayload(recipient: friend.phone, body: body)
    }
}

/// Compose seam (like BiometricGate) so tests inject a fake.
protocol MessageComposing {
    func canSend() -> Bool
    func present(_ payload: ComposePayload)
}

/// Single entry point both the transfer CTA and `SendUpdateIntent` route through.
enum AppComposeRouter {
    @MainActor
    static func presentUpdate(using composer: MessageComposing = SystemMessageComposer.shared) {
        let payload = UpdateMessage.payload()
        guard composer.canSend() else {
            print("Messages(log-only): canSendText() is false — would compose to \(payload.recipient)")
            #if DEBUG
            DemoEventBus.shared.composeWouldSend(to: DemoFixtures.shared.friend.name)
            #endif
            return
        }
        composer.present(payload)
    }
}

/// Real composer. `canSendText()` is false on the Simulator → log-only there.
@MainActor
final class SystemMessageComposer: NSObject, MessageComposing, MFMessageComposeViewControllerDelegate {
    static let shared = SystemMessageComposer()

    func canSend() -> Bool { MFMessageComposeViewController.canSendText() }

    func present(_ payload: ComposePayload) {
        let vc = MFMessageComposeViewController()
        vc.recipients = [payload.recipient]
        vc.body = payload.body
        vc.messageComposeDelegate = self
        Self.topViewController()?.present(vc, animated: true)
    }

    nonisolated func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                                  didFinishWith result: MessageComposeResult) {
        controller.dismiss(animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
