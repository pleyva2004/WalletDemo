import Foundation

// MARK: - C2 typed models (mirror the server responses exactly)

/// Canonical order object — the poll target and push referent (C2).
struct OrderObject: Codable, Equatable {
    let orderId: String
    let listingId: String
    let ticketId: String
    let state: ResaleState        // decodes the C1 state string
    let platform: String
    let price: Double
    let updatedAt: String
}

/// POST /listings request body (C2).
struct ListingRequest: Codable, Equatable {
    let ticketId: String
    let platform: String
    let price: Double
    let listingCopy: String
}

/// POST /listings response (C2) — order pre-created for demo simplicity.
struct ListingResponse: Codable, Equatable {
    let listingId: String
    let orderId: String
    let state: ResaleState
}

/// GET /comps response (C3/C8 comps).
struct CompsResponse: Codable, Equatable {
    let event: String
    let comps: [PriceComp]
}

struct PriceComp: Codable, Equatable {
    let price: Double
    let soldAt: String
}

/// POST /oauth/token response (C2, consumed in P4; typed here for completeness).
struct TokenResponse: Codable, Equatable {
    let access_token: String
    let token_type: String
    let expires_in: Int
}

// MARK: - Base URL config

enum UCPConfig {
    /// Simulator default targets the host loopback. Override for LAN device runs
    /// via the `UCP_BASE_URL` environment variable (see scripts/p2-verify.sh) or an
    /// optional `UCPBaseURL` Info.plist key set from an xcconfig.
    static var baseURL: URL {
        if let s = ProcessInfo.processInfo.environment["UCP_BASE_URL"], let u = URL(string: s) { return u }
        if let s = Bundle.main.object(forInfoDictionaryKey: "UCPBaseURL") as? String,
           !s.isEmpty, let u = URL(string: s) { return u }
        return URL(string: "http://127.0.0.1:8000")!
    }
}

// MARK: - Auth (C5): Keychain read, demo-mock-token fallback

enum UCPAuth {
    static let service = "com.demo.resale"
    static let account = "ucp-token"
    static let mockToken = "demo-mock-token"

    /// C5 client rule: read Keychain → if absent, use the mock token. P4 landing
    /// (real token written to Keychain) therefore changes zero lines here.
    static func bearerToken() -> String {
        readKeychainToken() ?? mockToken
    }

    static func readKeychainToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let token = String(data: data, encoding: .utf8) else { return nil }
        return token
    }
}

// MARK: - Client

/// Typed async client for the C2 surface. Bearer is injected per C5 on every
/// non-admin call. `session` is injectable so tests can stub responses (URLProtocol).
struct UCPClient {
    var baseURL: URL
    var session: URLSession
    var tokenProvider: @Sendable () -> String

    init(baseURL: URL = UCPConfig.baseURL,
         session: URLSession = .shared,
         tokenProvider: @escaping @Sendable () -> String = UCPAuth.bearerToken) {
        self.baseURL = baseURL
        self.session = session
        self.tokenProvider = tokenProvider
    }

    enum ClientError: Error, Equatable {
        case badStatus(Int)
    }

    // MARK: Endpoints

    /// POST /listings — create a resale listing from a confirmed plan.
    func createListing(_ body: ListingRequest) async throws -> ListingResponse {
        var req = authed("/listings", "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        return try JSONDecoder().decode(ListingResponse.self, from: try await run(req))
    }

    /// GET /orders/{id} — poll target.
    func getOrder(_ orderId: String) async throws -> OrderObject {
        try JSONDecoder().decode(OrderObject.self, from: try await run(authed("/orders/\(orderId)", "GET")))
    }

    /// POST /orders/{id}/transfer — commit ownership transfer. Ungated in P2
    /// (the Face ID gate arrives in P5).
    func transfer(orderId: String) async throws -> OrderObject {
        try JSONDecoder().decode(OrderObject.self, from: try await run(authed("/orders/\(orderId)/transfer", "POST")))
    }

    /// GET /comps?event= — 5–8 sale comps.
    func comps(event: String) async throws -> CompsResponse {
        let q = event.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? event
        var req = authed("/comps?event=\(q)", "GET")
        req.httpMethod = "GET"
        return try JSONDecoder().decode(CompsResponse.self, from: try await run(req))
    }

    // MARK: Plumbing

    private func url(_ path: String) -> URL {
        URL(string: baseURL.absoluteString + path) ?? baseURL
    }

    private func authed(_ path: String, _ method: String) -> URLRequest {
        var req = URLRequest(url: url(path))
        req.httpMethod = method
        req.setValue("Bearer \(tokenProvider())", forHTTPHeaderField: "Authorization")
        return req
    }

    private func run(_ req: URLRequest) async throws -> Data {
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
        guard (200..<300).contains(code) else { throw ClientError.badStatus(code) }
        return data
    }
}
