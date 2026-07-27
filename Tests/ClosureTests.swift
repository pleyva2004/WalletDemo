@testable import WalletDemo
import XCTest

private struct AlwaysGate: BiometricGate {
    let ok: Bool
    func authenticate(reason: String) async -> Bool { ok }
}

private final class FakePassLibrary: PassLibrary, @unchecked Sendable {
    private(set) var swaps: [PassVariant] = []
    let outcome: PassSwapOutcome
    init(outcome: PassSwapOutcome = .swapped(.listed)) { self.outcome = outcome }
    func swap(to variant: PassVariant) -> PassSwapOutcome { swaps.append(variant); return outcome }
}

private final class FakeComposer: MessageComposing {
    let canSendResult: Bool
    var presented: ComposePayload?
    init(canSend: Bool) { canSendResult = canSend }
    func canSend() -> Bool { canSendResult }
    func present(_ payload: ComposePayload) { presented = payload }
}

final class ClosureTests: XCTestCase {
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
        return #"{"orderId":"ord_demo_001","listingId":"lst_demo_001","ticketId":"\#(f.ticket.ticketId)","state":"\#(state)","platform":"\#(f.platforms.first ?? "")","price":\#(f.comps.first?.price ?? 0),"updatedAt":"2026-07-26T16:40:00-07:00"}"#
    }

    // MARK: Swap decision — exactly the two C7 transitions (parameterized over the C1 table)

    func testSwapOnlyAtTwoTransitions() {
        for from in ResaleState.allCases {
            for to in ResaleState.allCases {
                let variant = PassSwap.variant(from: from, to: to)
                switch (from, to) {
                case (.planning, .listed):               XCTAssertEqual(variant, .listed)
                case (.transferPending, .transferred):   XCTAssertEqual(variant, .transferred)
                default:                                 XCTAssertNil(variant, "no swap on \(from.rawValue)→\(to.rawValue)")
                }
            }
        }
    }

    // MARK: Swap point 1 — listing 201 → listed

    @MainActor
    func testListingSwapsToListed() async {
        StubURLProtocol.stub("POST", "/listings", status: 201, json: #"{"listingId":"lst_demo_001","orderId":"ord_demo_001","state":"listed"}"#)
        let fake = FakePassLibrary()
        let orderId = await ListingService.createAndSwap(plan: cannedFallbackPlan,
                                                         ticketId: DemoFixtures.shared.ticket.ticketId,
                                                         client: stubbedClient(), passLibrary: fake)
        XCTAssertEqual(orderId, "ord_demo_001")
        XCTAssertEqual(fake.swaps, [.listed])
    }

    // MARK: Swap point 2 — transfer success → transferred; none on gate failure / 409

    @MainActor
    func testTransferSuccessSwapsToTransferred() async {
        StubURLProtocol.stub("POST", "/orders/ord_demo_001/transfer", status: 200, json: orderJSON("transferred"))
        let fake = FakePassLibrary(outcome: .swapped(.transferred))
        let model = TransferModel(orderId: "ord_demo_001", gate: AlwaysGate(ok: true), client: stubbedClient(), passLibrary: fake)
        await model.authorize()
        XCTAssertEqual(model.phase, .transferred)
        XCTAssertEqual(fake.swaps, [.transferred])
    }
    @MainActor
    func testNoSwapOnGateFailure() async {
        let fake = FakePassLibrary()
        let model = TransferModel(orderId: "ord_demo_001", gate: AlwaysGate(ok: false), client: stubbedClient(), passLibrary: fake)
        await model.authorize()
        XCTAssertTrue(fake.swaps.isEmpty)
    }
    @MainActor
    func testNoSwapOn409() async {
        StubURLProtocol.stub("POST", "/orders/ord_demo_001/transfer", status: 409, json: #"{"detail":"no"}"#)
        let fake = FakePassLibrary()
        let model = TransferModel(orderId: "ord_demo_001", gate: AlwaysGate(ok: true), client: stubbedClient(), passLibrary: fake)
        await model.authorize()
        XCTAssertTrue(fake.swaps.isEmpty)
    }

    // MARK: Serial-match guard (refuses mismatch; log-only when unavailable/unsigned)

    func testSerialMatchGuard() {
        let expected = DemoFixtures.shared.ticket.ticketId
        XCTAssertEqual(PassSwapLogic.outcome(variant: .listed, available: true, loadedSerial: expected, expectedSerial: expected), .swapped(.listed))
        XCTAssertEqual(PassSwapLogic.outcome(variant: .listed, available: true, loadedSerial: "wrong", expectedSerial: expected), .refusedSerialMismatch)
        XCTAssertEqual(PassSwapLogic.outcome(variant: .listed, available: false, loadedSerial: nil, expectedSerial: expected), .loggedOnly(.listed))
        XCTAssertEqual(PassSwapLogic.outcome(variant: .transferred, available: true, loadedSerial: nil, expectedSerial: expected), .loggedOnly(.transferred))
    }

    // Bundled .pkpass are unsigned placeholders → real lib degrades to log-only, no crash.
    func testWalletPassLibraryLogsOnlyForUnsigned() {
        XCTAssertEqual(WalletPassLibrary().swap(to: .listed), .loggedOnly(.listed))
    }

    // MARK: Compose (fixtures recipient + interpolated body) and intent routing

    func testComposePayloadFromFixtures() {
        let p = UpdateMessage.payload()
        XCTAssertEqual(p.recipient, DemoFixtures.shared.friend.phone)
        XCTAssertTrue(p.body.contains(DemoFixtures.shared.friend.name))
        XCTAssertTrue(p.body.contains(DemoFixtures.shared.ticket.eventName))
    }

    @MainActor
    func testComposeRouterUsesSeam() {
        let sendable = FakeComposer(canSend: true)
        AppComposeRouter.presentUpdate(using: sendable)
        XCTAssertEqual(sendable.presented, UpdateMessage.payload())

        let blocked = FakeComposer(canSend: false)
        AppComposeRouter.presentUpdate(using: blocked)
        XCTAssertNil(blocked.presented)   // guarded by canSendText
    }

    @MainActor
    func testSendUpdateIntentRoutesToComposePath() async throws {
        var received = false
        let token = NotificationCenter.default.addObserver(forName: .presentUpdateCompose, object: nil, queue: .main) { _ in received = true }
        defer { NotificationCenter.default.removeObserver(token) }
        _ = try await SendUpdateIntent().perform()
        XCTAssertTrue(received)
    }
}
