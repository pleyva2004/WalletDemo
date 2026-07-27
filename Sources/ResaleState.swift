import Foundation

enum ResaleState: String, Codable, CaseIterable {
    case owned, planning, listed, buyerCommitted, transferPending, transferred, settled

    // C1 legal edges (exactly 6). Everything else is illegal.
    static func canTransition(from: ResaleState, to: ResaleState) -> Bool {
        switch (from, to) {
        case (.owned, .planning),
             (.planning, .listed),
             (.listed, .buyerCommitted),
             (.buyerCommitted, .transferPending),
             (.transferPending, .transferred),
             (.transferred, .settled):
            return true
        default:
            return false
        }
    }
}
