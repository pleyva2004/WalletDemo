import Foundation
import PassKit

/// C7 pass variants — filename stems of the bundled `.pkpass` resources.
enum PassVariant: String, Equatable, CaseIterable {
    case owned = "ticket-owned"
    case listed = "ticket-listed"
    case transferred = "ticket-transferred"

    /// C7 state → variant map.
    static func forState(_ state: ResaleState) -> PassVariant {
        switch state {
        case .owned, .planning: return .owned
        case .listed, .buyerCommitted, .transferPending: return .listed
        case .transferred, .settled: return .transferred
        }
    }
}

enum PassSwapOutcome: Equatable {
    case swapped(PassVariant)
    case loggedOnly(PassVariant)      // unavailable / missing / unsigned — never a crash
    case refusedSerialMismatch
}

/// The ONLY two C7 swap transitions (C7 "swap points: listed and transferred only").
/// Everything else returns nil — the generic reconciliation path never swaps.
enum PassSwap {
    static func variant(from: ResaleState, to: ResaleState) -> PassVariant? {
        switch (from, to) {
        case (.planning, .listed): return .listed
        case (.transferPending, .transferred): return .transferred
        default: return nil
        }
    }
}

/// Pure decision (unit-tested without a real pass): availability + loaded serial → outcome.
enum PassSwapLogic {
    static func outcome(variant: PassVariant, available: Bool,
                        loadedSerial: String?, expectedSerial: String) -> PassSwapOutcome {
        guard available, let serial = loadedSerial else { return .loggedOnly(variant) }
        return serial == expectedSerial ? .swapped(variant) : .refusedSerialMismatch
    }
}

/// Seam (same pattern as BiometricGate) so tests inject a fake.
protocol PassLibrary: Sendable {
    @discardableResult
    func swap(to variant: PassVariant) -> PassSwapOutcome
}

/// Real Wallet impl. Guards `PKPassLibrary` availability; missing/unsigned bundles
/// (`PKPass(data:)` throws on unsigned) degrade to log-only, never a crash. Serial must
/// equal the fixture ticketId before a real swap.
struct WalletPassLibrary: PassLibrary {
    @discardableResult
    func swap(to variant: PassVariant) -> PassSwapOutcome {
        let expectedSerial = DemoFixtures.shared.ticket.ticketId
        let available = PKPassLibrary.isPassLibraryAvailable()
        let pass: PKPass? = {
            guard available,
                  let url = Bundle.main.url(forResource: variant.rawValue, withExtension: "pkpass"),
                  let data = try? Data(contentsOf: url) else { return nil }
            return try? PKPass(data: data)      // nil on unsigned
        }()
        let outcome = PassSwapLogic.outcome(variant: variant, available: available,
                                            loadedSerial: pass?.serialNumber, expectedSerial: expectedSerial)
        switch outcome {
        case .swapped(let v):
            if let pass { PKPassLibrary().replacePass(with: pass) }
            print("PassLibrary: swapped Wallet to \(v.rawValue).pkpass")
        case .loggedOnly(let v):
            print("PassLibrary(log-only): would swap Wallet to \(v.rawValue).pkpass (unsigned/unavailable)")
        case .refusedSerialMismatch:
            print("PassLibrary: refused swap to \(variant.rawValue) — serialNumber != \(expectedSerial)")
        }
        return outcome
    }
}
