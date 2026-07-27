import Foundation
import FoundationModels

// MARK: - Foundation Models tools for the resale planner

/// Grounds the price range in recent comparable sales: `GET /comps` via `UCPClient`
/// (C5 bearer injected). `client` is injectable so tests can stub the network layer.
struct ComparablePricesTool: Tool {
    var client: UCPClient = UCPClient()

    let name = "getComparablePrices"
    let description = "Look up recent comparable resale prices (comps) for an event to ground the suggested price range."

    @Generable
    struct Arguments {
        @Guide(description: "The event name to fetch comparable sales for")
        var event: String
    }

    func call(arguments: Arguments) async throws -> String {
        let response = try await client.comps(event: arguments.event)
        guard !response.comps.isEmpty else { return "No comparable sales found for \(arguments.event)." }
        let lines = response.comps.map { "\($0.price.formatted(.currency(code: "USD"))) on \($0.soldAt)" }
        return "Comparable sales for \(response.event): " + lines.joined(separator: "; ") + "."
    }
}

/// Lists the resale platforms the ticket is eligible for, ranked (from fixtures.platforms).
struct PlatformEligibilityTool: Tool {
    let name = "getEligiblePlatforms"
    let description = "List the resale platforms this ticket is eligible to be listed on, in ranked order."

    @Generable
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        let platforms = DemoFixtures.shared.platforms
        guard !platforms.isEmpty else { return "No eligible platforms are configured." }
        return "Eligible platforms (ranked): " + platforms.joined(separator: ", ") + "."
    }
}
