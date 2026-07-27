@testable import WalletDemo
import XCTest

final class ResaleStateTests: XCTestCase {

    // C1 legal set — defined independently from the implementation
    private let legalEdges: Set<String> = [
        "owned→planning",
        "planning→listed",
        "listed→buyerCommitted",
        "buyerCommitted→transferPending",
        "transferPending→transferred",
        "transferred→settled"
    ]

    func testExhaustiveTransitionTable() {
        // 7×7 = 49 ordered pairs
        for from in ResaleState.allCases {
            for to in ResaleState.allCases {
                let key = "\(from.rawValue)→\(to.rawValue)"
                let expected = legalEdges.contains(key)
                let actual = ResaleState.canTransition(from: from, to: to)
                XCTAssertEqual(actual, expected,
                    "canTransition(\(from.rawValue) → \(to.rawValue)) should be \(expected)")
            }
        }
    }

    // Spot asserts — belt-and-suspenders on the most critical edges
    func testSpotAsserts() {
        XCTAssertTrue(ResaleState.canTransition(from: .owned, to: .planning))
        XCTAssertFalse(ResaleState.canTransition(from: .owned, to: .listed))
        XCTAssertFalse(ResaleState.canTransition(from: .settled, to: .owned))
        XCTAssertFalse(ResaleState.canTransition(from: .owned, to: .owned))
    }
}
