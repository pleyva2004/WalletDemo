import Foundation

// MARK: - C4 SellPlan (planner → commerce handoff)
//
// Plain structs in P2. In P3 these become `@Generable` (FoundationModels) and the
// values below are produced by the planning session instead of the constant.

struct SellPlan {
    var priceLow: Double
    var priceHigh: Double
    var platforms: [PlatformPick]   // ranked
    var rationale: String
    var listingCopy: String
}

struct PlatformPick {
    var name: String                // must match a server platform id
    var reason: String
}

/// Fixture-derived stand-in for the planner's output. Price range comes from the
/// comps cluster and platforms from the fixtures (no hardcoded demo values, per C8).
///
/// replaced in P3 (C4): the Foundation Models session produces this SellPlan.
let demoSellPlan: SellPlan = {
    let f = DemoFixtures.shared
    let prices = f.comps.map(\.price).sorted()
    let low = prices.first ?? 0
    let high = prices.last ?? 0
    let picks = f.platforms.enumerated().map { index, name in
        PlatformPick(name: name,
                     reason: index == 0 ? "Best recent comp liquidity for this event"
                                        : "Alternate verified marketplace")
    }
    return SellPlan(
        priceLow: low,
        priceHigh: high,
        platforms: picks,
        rationale: "Recent comparable sales cleared \(low.formatted(.currency(code: "USD")))–\(high.formatted(.currency(code: "USD"))); list mid-range for a quick, safe sale.",
        listingCopy: "Face-value resale for \(f.ticket.eventName) — can't attend. Verified 1:1 transfer to the buyer."
    )
}()

extension ListingRequest {
    /// Builds the POST /listings body from a plan (C4 handoff): `platforms.first.name`
    /// + a confirmed price within `[priceLow, priceHigh]` + `listingCopy`.
    static func from(plan: SellPlan, ticketId: String) -> ListingRequest {
        let mid = ((plan.priceLow + plan.priceHigh) / 2 * 100).rounded() / 100
        let platform = plan.platforms.first?.name ?? DemoFixtures.shared.platforms.first ?? ""
        return ListingRequest(ticketId: ticketId, platform: platform, price: mid, listingCopy: plan.listingCopy)
    }
}
