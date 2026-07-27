import Foundation
import AuthenticationServices
import UIKit

/// P4 identity: OAuth 2.0 + PKCE account linking via `ASWebAuthenticationSession`.
///
/// The interactive consent sheet is the live runbook step; the testable core is
/// `completeLink(code:verifier:)` — exchange the code, store the issued bearer in the
/// Keychain (which the untouched C5 client then uses), and bind it via `POST /link`.
@MainActor
final class LinkAccountFlow: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published private(set) var isLinked: Bool
    @Published private(set) var lastError: String?

    var session: URLSession = .shared          // injectable for tests
    var baseURL: URL = UCPConfig.baseURL
    private let redirectURI = "resaledemo://oauth"
    private var authSession: ASWebAuthenticationSession?

    override init() {
        isLinked = KeychainStore.hasToken()
        super.init()
    }

    enum LinkError: Error { case tokenExchangeFailed, linkFailed, noCode }

    // MARK: - Live entry (runbook): branded consent sheet

    func startLinking() {
        let verifier = PKCE.makeVerifier()
        let challenge = PKCE.challenge(for: verifier)
        var comps = URLComponents(string: baseURL.absoluteString + "/oauth/authorize")!
        comps.queryItems = [
            .init(name: "response_type", value: "code"),
            .init(name: "client_id", value: "walletdemo"),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: UUID().uuidString),
        ]
        let web = ASWebAuthenticationSession(url: comps.url!, callbackURLScheme: "resaledemo") { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self else { return }
                if let callbackURL, let code = Self.code(from: callbackURL) {
                    do { try await self.completeLink(code: code, verifier: verifier) }
                    catch { self.lastError = String(describing: error) }
                } else {
                    self.lastError = error.map { String(describing: $0) } ?? "No authorization code"
                }
            }
        }
        web.presentationContextProvider = self
        authSession = web
        web.start()
    }

    // MARK: - Testable core

    /// Exchange code+verifier for a token, store it (C5 slot), then bind via /link.
    func completeLink(code: String, verifier: String) async throws {
        let token = try await exchangeToken(code: code, verifier: verifier)
        KeychainStore.store(token: token)
        try await bindLink(token: token)
        isLinked = true
        lastError = nil
    }

    func unlink() {
        KeychainStore.delete()
        isLinked = false
    }

    private func exchangeToken(code: String, verifier: String) async throws -> String {
        var req = URLRequest(url: URL(string: baseURL.absoluteString + "/oauth/token")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode([
            "grant_type": "authorization_code",
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": redirectURI,
        ])
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw LinkError.tokenExchangeFailed }
        return try JSONDecoder().decode(TokenResponse.self, from: data).access_token
    }

    private func bindLink(token: String) async throws {
        var req = URLRequest(url: URL(string: baseURL.absoluteString + "/link")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (_, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw LinkError.linkFailed }
    }

    nonisolated static func code(from url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "code" }?.value
    }

    // MARK: - Presentation (live sheet)

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}
