@testable import WalletDemo
import XCTest

private struct MockGate: BiometricGate {
    let result: Bool
    func authenticate(reason: String) async -> Bool { result }
}

final class TransferTests: XCTestCase {

    override func setUp() { super.setUp(); StubURLProtocol.reset() }

    private func stubbedClient() -> UCPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return UCPClient(baseURL: URL(string: "http://127.0.0.1:8000")!,
                         session: URLSession(configuration: config),
                         tokenProvider: { "demo-mock-token" })
    }

    private func orderJSON(_ state: String) -> String {
        let f = DemoFixtures.shared
        let platform = f.platforms.first ?? ""
        let price = f.comps.first?.price ?? 0
        return #"{"orderId":"ord_demo_001","listingId":"lst_demo_001","ticketId":"\#(f.ticket.ticketId)","state":"\#(state)","platform":"\#(platform)","price":\#(price),"updatedAt":"2026-07-26T16:40:00-07:00"}"#
    }

    // MARK: Deep-link router (C6)

    func testRouterValidReadyGoesToTransfer() {
        let url = URL(string: "resaledemo://order/ord_demo_001/transfer")!
        XCTAssertEqual(DeepLinkRouter.route(for: url) { _ in .buyerCommitted }, .transfer(orderId: "ord_demo_001"))
    }
    func testRouterBelowThresholdGoesToTracking() {
        let url = URL(string: "resaledemo://order/ord_demo_001/transfer")!
        XCTAssertEqual(DeepLinkRouter.route(for: url) { _ in .listed }, .tracking(orderId: "ord_demo_001"))
    }
    func testRouterUnknownOrderGoesToTracking() {
        let url = URL(string: "resaledemo://order/ord_demo_001/transfer")!
        XCTAssertEqual(DeepLinkRouter.route(for: url) { _ in nil }, .tracking(orderId: "ord_demo_001"))
    }
    func testRouterMalformedIsIgnored() {
        let lookup: (String) -> ResaleState? = { _ in .buyerCommitted }
        XCTAssertEqual(DeepLinkRouter.route(for: URL(string: "resaledemo://order/ord_demo_001")!, orderState: lookup), .ignore)
        XCTAssertEqual(DeepLinkRouter.route(for: URL(string: "resaledemo://oauth?code=x")!, orderState: lookup), .ignore)
        XCTAssertEqual(DeepLinkRouter.route(for: URL(string: "https://example.com/order/x/transfer")!, orderState: lookup), .ignore)
        // transferred is also ≥ buyerCommitted → still routes to transfer
        XCTAssertEqual(DeepLinkRouter.route(for: URL(string: "resaledemo://order/ord_demo_001/transfer")!) { _ in .transferred }, .transfer(orderId: "ord_demo_001"))
    }

    // MARK: Transfer flow (Face ID gate + POST)

    @MainActor
    func testGateSuccessReachesPOSTAndTransfers() async {
        StubURLProtocol.stub("POST", "/orders/ord_demo_001/transfer", status: 200, json: orderJSON("transferred"))
        let model = TransferModel(orderId: "ord_demo_001", gate: MockGate(result: true), client: stubbedClient())
        await model.authorize()
        XCTAssertEqual(model.phase, .transferred)
        XCTAssertTrue(StubURLProtocol.requestedKeys.contains("POST /orders/ord_demo_001/transfer"))
    }

    @MainActor
    func testGateFailureNeverPOSTs() async {
        StubURLProtocol.stub("POST", "/orders/ord_demo_001/transfer", status: 200, json: orderJSON("transferred"))
        let model = TransferModel(orderId: "ord_demo_001", gate: MockGate(result: false), client: stubbedClient())
        await model.authorize()
        if case .failed = model.phase {} else { XCTFail("expected .failed on gate failure") }
        XCTAssertFalse(StubURLProtocol.requestedKeys.contains("POST /orders/ord_demo_001/transfer"))
    }

    @MainActor
    func testTransfer409LeavesFailedNoTransferred() async {
        StubURLProtocol.stub("POST", "/orders/ord_demo_001/transfer", status: 409, json: #"{"detail":"Cannot transfer"}"#)
        let model = TransferModel(orderId: "ord_demo_001", gate: MockGate(result: true), client: stubbedClient())
        await model.authorize()
        if case .failed = model.phase {} else { XCTFail("expected .failed on 409") }
        XCTAssertNotEqual(model.phase, .transferred)
    }

    // MARK: Polling pause protects app-local state

    @MainActor
    func testPauseProtectsStateFromPollClobber() async {
        StubURLProtocol.stub("GET", "/orders/ord_demo_001", status: 200, json: orderJSON("buyerCommitted"))
        let tracker = OrderTracker(client: stubbedClient(), orderId: "ord_demo_001")
        await tracker.refreshOnce()
        XCTAssertEqual(tracker.state, .buyerCommitted)

        tracker.pause()
        // A poll now WOULD return a different state — pause must prevent the clobber.
        StubURLProtocol.stub("GET", "/orders/ord_demo_001", status: 200, json: orderJSON("settled"))
        await tracker.refreshOnce()
        XCTAssertEqual(tracker.state, .buyerCommitted, "paused tracker must not clobber app-local state")

        tracker.resume()
        await tracker.refreshOnce()
        XCTAssertEqual(tracker.state, .settled, "resumed tracker reconciles to server state")
    }
}
