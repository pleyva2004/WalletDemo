import AppIntents
import Foundation

extension Notification.Name {
    static let presentUpdateCompose = Notification.Name("PresentUpdateCompose")
}

/// Opens the prefilled "your ticket was transferred" message for the buyer/friend.
/// Small and real — routes through the same `AppComposeRouter` path as the in-app CTA.
///
/// It deliberately does NOT auto-send: there is no public API to send an SMS without a
/// human tap (`MFMessageComposeViewController` requires the user to press Send), which is
/// consistent with the demo's human-authorizes design.
struct SendUpdateIntent: AppIntent {
    static var title: LocalizedStringResource = "Send Ticket Update"
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .presentUpdateCompose, object: nil)
        return .result()
    }
}
