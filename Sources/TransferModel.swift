import Foundation

/// Drives the transfer commit: Face ID gate → app-local `transferPending` → POST → reconcile.
///
/// While the POST is in flight the injected `OrderTracker` is paused, so a poll can't
/// clobber the app-local `transferPending` back to the server's `buyerCommitted` (P5).
@MainActor
final class TransferModel: ObservableObject {
    enum Phase: Equatable {
        case summary
        case authenticating
        case transferPending
        case transferred
        case failed(String)
    }

    @Published private(set) var phase: Phase = .summary

    let orderId: String
    private let gate: BiometricGate
    private let client: UCPClient
    private let tracker: OrderTracker?
    private let passLibrary: PassLibrary

    init(orderId: String,
         gate: BiometricGate = LABiometricGate(),
         client: UCPClient = UCPClient(),
         tracker: OrderTracker? = nil,
         passLibrary: PassLibrary = WalletPassLibrary()) {
        self.orderId = orderId
        self.gate = gate
        self.client = client
        self.tracker = tracker
        self.passLibrary = passLibrary
    }

    /// C1: buyerCommitted → (Face ID) → transferPending (app-local) → POST /transfer → transferred.
    func authorize() async {
        phase = .authenticating
        guard await gate.authenticate(reason: "Authorize the ticket transfer") else {
            phase = .failed("Face ID authentication failed")   // no state change; polling untouched
            return
        }

        tracker?.pause()                    // guard the app-local state during the commit
        defer { tracker?.resume() }         // always resume polling
        phase = .transferPending            // C1 app-local

        do {
            let order = try await client.transfer(orderId: orderId)   // POST /orders/{id}/transfer
            if order.state == .transferred {
                if let variant = PassSwap.variant(from: .transferPending, to: .transferred) {
                    let outcome = passLibrary.swap(to: variant)       // swap point 2 (C7)
                    #if DEBUG
                    if case .loggedOnly = outcome { DemoEventBus.shared.passSwap(variant) }
                    #endif
                }
                phase = .transferred
            } else {
                phase = .failed("Unexpected state: \(order.state.rawValue)")
            }
        } catch {
            phase = .failed(message(for: error))   // 4xx/5xx → stays, no transferred
        }
    }

    private func message(for error: Error) -> String {
        if case UCPClient.ClientError.badStatus(let code) = error { return "Transfer rejected (HTTP \(code))" }
        return String(describing: error)
    }
}
