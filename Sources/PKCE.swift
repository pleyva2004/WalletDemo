import Foundation
import CryptoKit

/// PKCE (RFC 7636, S256). `CryptoKit` supplies SHA-256 — required by the S256 method
/// mandated in the P4 spec (this is the one framework used beyond CLAUDE.md's original
/// allowed list; flagged in the P4 exit report).
enum PKCE {
    /// Unreserved characters per RFC 7636 §4.1: ALPHA / DIGIT / "-" / "." / "_" / "~".
    private static let unreserved = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// A high-entropy verifier, 43–128 chars (default 64), drawn from the unreserved set.
    static func makeVerifier(length: Int = 64) -> String {
        let clamped = min(max(length, 43), 128)
        var bytes = [UInt8](repeating: 0, count: clamped)
        _ = SecRandomCopyBytes(kSecRandomDefault, clamped, &bytes)
        return String(bytes.map { unreserved[Int($0) % unreserved.count] })
    }

    /// code_challenge = BASE64URL-NOPAD( SHA256( ASCII(code_verifier) ) ).
    static func challenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URLNoPad(Data(digest))
    }

    static func base64URLNoPad(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
