import Foundation

/// Listing creation + Wallet pass swap. Swap point 1 (C7): owned/planning → listed,
/// fired on the 201 from POST /listings — wired here, not on the generic reconcile path.
enum ListingService {
    @MainActor
    @discardableResult
    static func createAndSwap(plan: SellPlan,
                              ticketId: String,
                              client: UCPClient = UCPClient(),
                              passLibrary: PassLibrary = WalletPassLibrary()) async -> String? {
        let request = ListingRequest.from(plan: plan, ticketId: ticketId)
        guard let response = try? await client.createListing(request), response.state == .listed else {
            return nil
        }
        if let variant = PassSwap.variant(from: .planning, to: .listed) {
            passLibrary.swap(to: variant)   // swap point 1
        }
        return response.orderId
    }
}
