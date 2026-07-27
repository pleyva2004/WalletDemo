import Foundation

enum TransferRoute: Equatable {
    case transfer(orderId: String)
    case tracking(orderId: String)
    case ignore
}

/// Routes the C6 deep link `resaledemo://order/{orderId}/transfer`.
/// Precondition (C6): order state ≥ `buyerCommitted` → transfer screen; otherwise the
/// tracking screen. Unknown order → tracking; malformed URL → ignore.
enum DeepLinkRouter {
    static func orderId(from url: URL) -> String? {
        guard url.scheme == "resaledemo", url.host == "order" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }   // ["{orderId}", "transfer"]
        guard parts.count == 2, parts[1] == "transfer" else { return nil }
        return parts[0]
    }

    static func route(for url: URL, orderState: (String) -> ResaleState?) -> TransferRoute {
        guard let id = orderId(from: url) else { return .ignore }
        guard let state = orderState(id) else { return .tracking(orderId: id) }   // unknown order
        return meetsTransferPrecondition(state) ? .transfer(orderId: id) : .tracking(orderId: id)
    }

    /// C6 router precondition: order state at or beyond `buyerCommitted`.
    static func meetsTransferPrecondition(_ state: ResaleState) -> Bool {
        rank(state) >= rank(.buyerCommitted)
    }

    private static func rank(_ state: ResaleState) -> Int {
        ResaleState.allCases.firstIndex(of: state) ?? 0
    }
}
