import AppIntents
import Foundation

// MARK: - ResaleStore

// Owns the C1 local ResaleState, survives process death via UserDefaults (key "ResaleState").
final class ResaleStore {
    static let shared = ResaleStore()
    private let key = "ResaleState"

    var state: ResaleState {
        get { ResaleState(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .owned }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    // Guarded by C1; no-op if the edge is illegal.
    func advance(to next: ResaleState) {
        if ResaleState.canTransition(from: state, to: next) { state = next }
    }
}

// MARK: - Intents

struct ListTicketForResaleIntent: AppIntent {
    static var title: LocalizedStringResource = "List Ticket for Resale"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        ResaleStore.shared.advance(to: .planning)                       // owned→planning (C1)
        UserDefaults.standard.set("siri", forKey: "FlowStep")           // cold-launch leg
        NotificationCenter.default.post(name: .showSiri, object: nil)   // warm leg
        return .result()
    }
}

struct CheckResaleStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Resale Status"

    func perform() async throws -> some IntentResult & ProvidesDialog {
        return .result(dialog: "Your ticket is currently \(ResaleStore.shared.state.rawValue).")
    }
}

// MARK: - Shortcuts

struct ResaleShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ListTicketForResaleIntent(),
            phrases: [
                "List my ticket for resale with \(.applicationName)",
                "Resell my ticket with \(.applicationName)"
            ],
            shortTitle: "List for Resale",
            systemImageName: "tag"
        )
        AppShortcut(
            intent: CheckResaleStatusIntent(),
            phrases: ["Check my resale status with \(.applicationName)"],
            shortTitle: "Resale Status",
            systemImageName: "clock"
        )
    }
}
