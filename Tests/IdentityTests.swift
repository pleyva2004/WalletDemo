@testable import WalletDemo
import XCTest

final class IdentityTests: XCTestCase {

    override func setUp() {
        super.setUp()
        KeychainStore.delete()
        StubURLProtocol.reset()
    }
    override func tearDown() {
        KeychainStore.delete()
        super.tearDown()
    }

    // MARK: PKCE (RFC 7636)

    // Appendix B test vector.
    func testPKCEChallengeMatchesRFCVector() {
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        XCTAssertEqual(PKCE.challenge(for: verifier), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testPKCEVerifierLengthAndCharset() {
        let verifier = PKCE.makeVerifier()
        XCTAssertGreaterThanOrEqual(verifier.count, 43)
        XCTAssertLessThanOrEqual(verifier.count, 128)
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        XCTAssertNil(verifier.rangeOfCharacter(from: allowed.inverted))
        // no base64url padding leaks into the challenge
        XCTAssertFalse(PKCE.challenge(for: verifier).contains("="))
    }

    // MARK: Keychain round-trip

    func testKeychainStoreReadDelete() {
        XCTAssertNil(KeychainStore.read())
        XCTAssertTrue(KeychainStore.store(token: "tok-123"))
        XCTAssertEqual(KeychainStore.read(), "tok-123")
        XCTAssertTrue(KeychainStore.store(token: "tok-456"))   // replace
        XCTAssertEqual(KeychainStore.read(), "tok-456")
        XCTAssertTrue(KeychainStore.delete())
        XCTAssertNil(KeychainStore.read())
        XCTAssertFalse(KeychainStore.hasToken())
    }

    // MARK: C5 fallback rule (proven through the UNTOUCHED UCPClient)

    func testC5FallbackSequence() async {
        StubURLProtocol.stub("GET", "/orders/ord_demo_001", status: 200, json: orderJSON("listed"))
        // Default tokenProvider = UCPAuth.bearerToken → reads Keychain, falls back to mock.
        let client = UCPClient(baseURL: URL(string: "http://127.0.0.1:8000")!, session: stubbedSession())

        KeychainStore.store(token: "issued-abc123")
        _ = try? await client.getOrder("ord_demo_001")
        XCTAssertEqual(StubURLProtocol.lastAuthHeader, "Bearer issued-abc123")   // Keychain token wins

        KeychainStore.delete()
        _ = try? await client.getOrder("ord_demo_001")
        XCTAssertEqual(StubURLProtocol.lastAuthHeader, "Bearer demo-mock-token") // C5 fallback
    }

    // MARK: LinkAccountFlow core (exchange → Keychain → /link), stubbed

    @MainActor
    func testCompleteLinkStoresTokenAndBinds() async throws {
        StubURLProtocol.stub("POST", "/oauth/token", status: 200,
            json: #"{"access_token":"issued-xyz","token_type":"Bearer","expires_in":3600}"#)
        StubURLProtocol.stub("POST", "/link", status: 200, json: #"{"linked":true,"account":"acct_demo_001"}"#)

        let flow = LinkAccountFlow()
        flow.session = stubbedSession()
        flow.baseURL = URL(string: "http://127.0.0.1:8000")!

        try await flow.completeLink(code: "demo_auth_code", verifier: PKCE.makeVerifier())

        XCTAssertTrue(flow.isLinked)
        XCTAssertEqual(KeychainStore.read(), "issued-xyz")          // stored in the C5 slot
        XCTAssertEqual(StubURLProtocol.lastAuthHeader, "Bearer issued-xyz")  // /link carried the issued token
        XCTAssertTrue(StubURLProtocol.requestedKeys.contains("POST /oauth/token"))
        XCTAssertTrue(StubURLProtocol.requestedKeys.contains("POST /link"))
    }

    func testCodeExtractionFromCallback() {
        let url = URL(string: "resaledemo://oauth?code=abc123&state=xyz")!
        XCTAssertEqual(LinkAccountFlow.code(from: url), "abc123")
    }

    // MARK: helpers

    private func stubbedSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }

    private func orderJSON(_ state: String) -> String {
        let f = DemoFixtures.shared
        let platform = f.platforms.first ?? ""
        let price = f.comps.first?.price ?? 0
        return #"{"orderId":"ord_demo_001","listingId":"lst_demo_001","ticketId":"\#(f.ticket.ticketId)","state":"\#(state)","platform":"\#(platform)","price":\#(price),"updatedAt":"2026-07-26T16:40:00-07:00"}"#
    }
}
