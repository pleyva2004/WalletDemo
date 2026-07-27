@testable import WalletDemo
import XCTest

final class PlannerTests: XCTestCase {

    // C4 handoff mapping: a SellPlan maps to the right POST /listings fields.
    func testHandoffMapping() {
        let f = DemoFixtures.shared
        let low = f.comps.map(\.price).min() ?? 0
        let high = f.comps.map(\.price).max() ?? 0
        let plan = SellPlan(
            priceLow: low,
            priceHigh: high,
            platforms: f.platforms.map { PlatformPick(name: $0, reason: "reason") },
            rationale: "rationale",
            listingCopy: "listing copy")
        let req = ListingRequest.from(plan: plan, ticketId: f.ticket.ticketId)

        XCTAssertEqual(req.ticketId, f.ticket.ticketId)
        XCTAssertEqual(req.platform, plan.platforms.first?.name)   // platforms.first.name
        XCTAssertEqual(req.platform, f.platforms.first)            // fixture-derived, not hardcoded
        XCTAssertEqual(req.listingCopy, "listing copy")
        XCTAssertGreaterThanOrEqual(req.price, low)                // price within [low, high]
        XCTAssertLessThanOrEqual(req.price, high)
    }

    // Availability gate → canned fallback (forced via debug flag), rendered and submittable.
    @MainActor
    func testForcedFallbackIsSubmittable() async throws {
        UserDefaults.standard.set(true, forKey: "ForceCannedPlan")
        defer { UserDefaults.standard.removeObject(forKey: "ForceCannedPlan") }

        let planner = PlannerModel()
        await planner.generate()

        XCTAssertTrue(planner.usedFallback)
        XCTAssertEqual(planner.phase, .fallback)
        let plan = try XCTUnwrap(planner.plan)

        // The fallback plan flows through the identical C4 handoff.
        let req = ListingRequest.from(plan: plan, ticketId: DemoFixtures.shared.ticket.ticketId)
        XCTAssertFalse(req.platform.isEmpty)
        XCTAssertTrue(DemoFixtures.shared.platforms.contains(req.platform))
        XCTAssertGreaterThan(req.price, 0)
    }

    // ComparablePricesTool network layer (URLProtocol-stubbed): shape, bearer, decode.
    func testComparablePricesToolFetchesCompsWithBearer() async throws {
        StubURLProtocol.reset()
        let f = DemoFixtures.shared
        let comps = f.comps.prefix(2)
            .map { #"{"price":\#($0.price),"soldAt":"\#($0.soldAt)"}"# }
            .joined(separator: ",")
        StubURLProtocol.stub("GET", "/comps", status: 200,
            json: #"{"event":"\#(f.ticket.eventName)","comps":[\#(comps)]}"#)

        let tool = ComparablePricesTool(client: stubbedToolClient())
        let output = try await tool.call(arguments: .init(event: f.ticket.eventName))

        XCTAssertTrue(output.contains("Comparable sales"))
        XCTAssertEqual(StubURLProtocol.lastAuthHeader, "Bearer demo-mock-token")
        XCTAssertTrue(StubURLProtocol.requestedKeys.contains("GET /comps"))
    }

    func testPlatformEligibilityToolListsFixturePlatforms() async throws {
        let output = try await PlatformEligibilityTool().call(arguments: .init())
        for platform in DemoFixtures.shared.platforms {
            XCTAssertTrue(output.contains(platform), "expected \(platform) in tool output")
        }
    }

    private func stubbedToolClient() -> UCPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return UCPClient(baseURL: URL(string: "http://127.0.0.1:8000")!,
                         session: URLSession(configuration: config),
                         tokenProvider: { "demo-mock-token" })
    }
}
