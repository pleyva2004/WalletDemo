import Foundation
import FoundationModels

// MARK: - C4 SellPlan (planner → commerce handoff)
//
// The @Generable structs the Foundation Models session produces. Verbatim from C4.

@Generable
struct SellPlan {
    @Guide(description: "Low end of suggested resale price, USD")
    var priceLow: Double
    @Guide(description: "High end of suggested resale price, USD")
    var priceHigh: Double
    var platforms: [PlatformPick]   // ranked
    var rationale: String
    var listingCopy: String
}

@Generable
struct PlatformPick {
    var name: String                // must match a server platform id: "ticketmaster" | "stubhub" | "vividseats"
    var reason: String
}

/// Canned **fallback payload** — flows through the *same* plan card and the *same*
/// C4 handoff when Apple Intelligence is unavailable or the `ForceCannedPlan` debug
/// flag is set. It is NOT the plan source when the model is available (P3 generates
/// that). Derived from fixtures — no hardcoded demo values (C8).
let cannedFallbackPlan: SellPlan = {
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
