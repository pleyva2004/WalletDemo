#if DEBUG
import Foundation

/// Debug-build-only demo controls. Not compiled into release.
enum DebugActions {
    /// Reset to step 0: clear the Keychain token, force local state → owned, swap the pass → owned.
    /// (Server-side reset is a server restart — the in-memory store reseeds from fixtures.)
    @MainActor
    @discardableResult
    static func resetDemo(store: ResaleStore = .shared,
                          passLibrary: PassLibrary = WalletPassLibrary()) -> PassSwapOutcome {
        KeychainStore.delete()
        store.state = .owned                     // hard reset — intentionally bypasses the C1 guard
        return passLibrary.swap(to: .owned)
    }

    /// Push-flake insurance: the canonical transfer deep link, fed through the SAME
    /// `DeepLinkRouter` path as a real URL open. It bypasses only notification delivery —
    /// `simulate-buyer` still drives the server transition and the ≥ buyerCommitted
    /// precondition still applies unchanged.
    static let transferDeepLink = URL(string: "resaledemo://order/ord_demo_001/transfer")!
}
#endif
