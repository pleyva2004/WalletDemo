#if DEBUG
@testable import WalletDemo
import XCTest

private final class LoggedOnlyPassLibrary: PassLibrary, @unchecked Sendable {
    func swap(to variant: PassVariant) -> PassSwapOutcome { .loggedOnly(variant) }
}
private struct BlockedComposer: MessageComposing {
    func canSend() -> Bool { false }
    func present(_ payload: ComposePayload) {}
}
private struct AlwaysOKGate: BiometricGate {
    func authenticate(reason: String) async -> Bool { true }
}

final class DemoBannerTests: XCTestCase {
    @MainActor override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        DemoEventBus.shared.clear()
    }

    private func stubbedClient() -> UCPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return UCPClient(baseURL: URL(string: "http://127.0.0.1:8000")!,
                         session: URLSession(configuration: config), tokenProvider: { "demo-mock-token" })
    }
    private func orderJSON(_ state: String) -> String {
        let f = DemoFixtures.shared
        return #"{"orderId":"ord_demo_001","listingId":"lst_demo_001","ticketId":"\#(f.ticket.ticketId)","state":"\#(state)","platform":"\#(f.platforms.first ?? "")","price":\#(f.comps.first?.price ?? 0),"updatedAt":"2026-07-26T16:40:00-07:00"}"#
    }

    // Banner copy per seam event.
    func testBannerText() {
        XCTAssertEqual(DemoEventText.passSwap(.listed), "Wallet: swap → ticket-listed")
        XCTAssertEqual(DemoEventText.passSwap(.transferred), "Wallet: swap → ticket-transferred")
        XCTAssertEqual(DemoEventText.composeWouldSend(to: "Sam Rivera"), "Messages: would compose to Sam Rivera")
    }

    // Swap point 1 log-only → banner.
    @MainActor
    func testListingLogOnlySwapPostsBanner() async {
        StubURLProtocol.stub("POST", "/listings", status: 201, json: #"{"listingId":"lst_demo_001","orderId":"ord_demo_001","state":"listed"}"#)
        _ = await ListingService.createAndSwap(plan: cannedFallbackPlan, ticketId: DemoFixtures.shared.ticket.ticketId,
                                               client: stubbedClient(), passLibrary: LoggedOnlyPassLibrary())
        XCTAssertEqual(DemoEventBus.shared.message, "Wallet: swap → ticket-listed")
    }

    // Swap point 2 log-only → banner.
    @MainActor
    func testTransferLogOnlySwapPostsBanner() async {
        StubURLProtocol.stub("POST", "/orders/ord_demo_001/transfer", status: 200, json: orderJSON("transferred"))
        let model = TransferModel(orderId: "ord_demo_001", gate: AlwaysOKGate(),
                                  client: stubbedClient(), passLibrary: LoggedOnlyPassLibrary())
        await model.authorize()
        XCTAssertEqual(DemoEventBus.shared.message, "Wallet: swap → ticket-transferred")
    }

    // Compose canSendText-false → banner.
    @MainActor
    func testComposeCanSendFalsePostsBanner() {
        AppComposeRouter.presentUpdate(using: BlockedComposer())
        XCTAssertEqual(DemoEventBus.shared.message, "Messages: would compose to \(DemoFixtures.shared.friend.name)")
    }
}
#endif
