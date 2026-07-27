#if DEBUG
@testable import WalletDemo
import XCTest

private final class RecordingPassLibrary: PassLibrary, @unchecked Sendable {
    private(set) var swaps: [PassVariant] = []
    func swap(to variant: PassVariant) -> PassSwapOutcome { swaps.append(variant); return .loggedOnly(variant) }
}

final class DebugActionsTests: XCTestCase {
    @MainActor
    override func tearDown() {
        KeychainStore.delete()
        ResaleStore.shared.state = .owned
        super.tearDown()
    }

    // Reset restores owned state + owned pass + empty Keychain.
    @MainActor
    func testResetRestoresStep0() {
        KeychainStore.store(token: "stale-token")
        ResaleStore.shared.state = .listed
        let fake = RecordingPassLibrary()

        DebugActions.resetDemo(store: .shared, passLibrary: fake)

        XCTAssertNil(KeychainStore.read())
        XCTAssertEqual(ResaleStore.shared.state, .owned)
        XCTAssertEqual(fake.swaps, [.owned])
    }

    // Trigger routes identically to a real URL open (same DeepLinkRouter, same precondition).
    func testTriggerRoutesLikeRealURL() {
        XCTAssertEqual(DebugActions.transferDeepLink, URL(string: "resaledemo://order/ord_demo_001/transfer"))
        XCTAssertEqual(DeepLinkRouter.orderId(from: DebugActions.transferDeepLink), "ord_demo_001")
        XCTAssertEqual(DeepLinkRouter.route(for: DebugActions.transferDeepLink) { _ in .buyerCommitted },
                       .transfer(orderId: "ord_demo_001"))
        // The ≥ buyerCommitted precondition still applies unchanged.
        XCTAssertEqual(DeepLinkRouter.route(for: DebugActions.transferDeepLink) { _ in .listed },
                       .tracking(orderId: "ord_demo_001"))
    }
}
#endif
