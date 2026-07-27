@testable import WalletDemo
import XCTest

// MARK: - URLProtocol stub replaying canonical C2 responses (no live server needed)

final class StubURLProtocol: URLProtocol {
    struct Stub { let status: Int; let body: Data }

    static var stubs: [String: Stub] = [:]           // key: "METHOD path" (no query)
    static var lastAuthHeader: String?
    static var requestedKeys: [String] = []

    static func reset() { stubs = [:]; lastAuthHeader = nil; requestedKeys = [] }
    static func stub(_ method: String, _ path: String, status: Int, json: String) {
        stubs["\(method) \(path)"] = Stub(status: status, body: Data(json.utf8))
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let method = request.httpMethod ?? "GET"
        let path = request.url?.path ?? ""
        StubURLProtocol.lastAuthHeader = request.value(forHTTPHeaderField: "Authorization")
        StubURLProtocol.requestedKeys.append("\(method) \(path)")
        let stub = StubURLProtocol.stubs["\(method) \(path)"] ?? Stub(status: 404, body: Data("{}".utf8))
        let resp = HTTPURLResponse(url: request.url!, statusCode: stub.status,
                                   httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private func stubbedClient() -> UCPClient {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return UCPClient(baseURL: URL(string: "http://127.0.0.1:8000")!,
                     session: URLSession(configuration: config),
                     tokenProvider: { "demo-mock-token" })
}

// MARK: - Tests (C8: demo-governed values are read from fixtures, never hardcoded)

final class UCPClientTests: XCTestCase {
    override func setUp() { super.setUp(); StubURLProtocol.reset() }

    func testCreateListingDecodesAndSendsBearer() async throws {
        // Listing response carries only contract IDs + state — no demo data.
        StubURLProtocol.stub("POST", "/listings", status: 201,
            json: #"{"listingId":"lst_demo_001","orderId":"ord_demo_001","state":"listed"}"#)
        let req = ListingRequest.from(plan: cannedFallbackPlan, ticketId: DemoFixtures.shared.ticket.ticketId)
        let resp = try await stubbedClient().createListing(req)
        XCTAssertEqual(resp.orderId, "ord_demo_001")
        XCTAssertEqual(resp.state, .listed)
        XCTAssertEqual(StubURLProtocol.lastAuthHeader, "Bearer demo-mock-token")
    }

    func testGetOrderDecodesAllFields() async throws {
        StubURLProtocol.stub("GET", "/orders/ord_demo_001", status: 200, json: orderJSON(state: "buyerCommitted"))
        let o = try await stubbedClient().getOrder("ord_demo_001")
        XCTAssertEqual(o.orderId, "ord_demo_001")
        XCTAssertEqual(o.ticketId, DemoFixtures.shared.ticket.ticketId)
        XCTAssertEqual(o.state, .buyerCommitted)
        XCTAssertEqual(StubURLProtocol.lastAuthHeader, "Bearer demo-mock-token")
    }

    func testCompsDecodesAndSendsBearer() async throws {
        let f = DemoFixtures.shared
        let comps = f.comps.prefix(2)
            .map { #"{"price":\#($0.price),"soldAt":"\#($0.soldAt)"}"# }
            .joined(separator: ",")
        StubURLProtocol.stub("GET", "/comps", status: 200,
            json: #"{"event":"\#(f.ticket.eventName)","comps":[\#(comps)]}"#)
        let r = try await stubbedClient().comps(event: f.ticket.eventName)
        XCTAssertEqual(r.comps.count, 2)
        XCTAssertEqual(r.comps.first?.price, f.comps.first?.price)
        XCTAssertEqual(StubURLProtocol.lastAuthHeader, "Bearer demo-mock-token")
    }

    func testTransferDecodes() async throws {
        StubURLProtocol.stub("POST", "/orders/ord_demo_001/transfer", status: 200, json: orderJSON(state: "transferred"))
        let o = try await stubbedClient().transfer(orderId: "ord_demo_001")
        XCTAssertEqual(o.state, .transferred)
        XCTAssertEqual(StubURLProtocol.lastAuthHeader, "Bearer demo-mock-token")
    }

    func testBadStatusThrows() async {
        StubURLProtocol.stub("GET", "/orders/nope", status: 404, json: #"{"detail":"Order not found"}"#)
        do {
            _ = try await stubbedClient().getOrder("nope")
            XCTFail("expected a thrown error")
        } catch {
            XCTAssertEqual(error as? UCPClient.ClientError, .badStatus(404))
        }
    }

    /// Full listed → buyerCommitted flow through the polling tracker (fast interval).
    @MainActor
    func testTrackerListedThenBuyerCommitted() async throws {
        StubURLProtocol.stub("GET", "/orders/ord_demo_001", status: 200, json: orderJSON(state: "listed"))
        let tracker = OrderTracker(client: stubbedClient(), orderId: "ord_demo_001", intervalNanos: 10_000_000)
        tracker.start()
        try await waitUntil { tracker.state == .listed }
        // Simulate admin simulate-buyer moving the server state.
        StubURLProtocol.stub("GET", "/orders/ord_demo_001", status: 200, json: orderJSON(state: "buyerCommitted"))
        try await waitUntil { tracker.state == .buyerCommitted }
        tracker.stop()
        XCTAssertEqual(tracker.state, .buyerCommitted)
    }

    // MARK: helpers

    private func orderJSON(state: String) -> String {
        let f = DemoFixtures.shared
        let platform = f.platforms.first ?? ""
        let price = f.comps.first?.price ?? 0
        return #"{"orderId":"ord_demo_001","listingId":"lst_demo_001","ticketId":"\#(f.ticket.ticketId)","state":"\#(state)","platform":"\#(platform)","price":\#(price),"updatedAt":"2026-07-26T16:40:00-07:00"}"#
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 2.0, _ condition: @escaping () -> Bool) async throws {
        let start = Date()
        while !condition() {
            if Date().timeIntervalSince(start) > timeout { return XCTFail("timeout waiting for condition") }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}
