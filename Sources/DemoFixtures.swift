import Foundation

/// Decoded `demo-fixtures.json` (C8) — the single source of demo data, bundled into
/// the app in P1. Loaded from `Bundle.main`; falls back to empty (never fabricates
/// event/friend/price/platform values, per C8) if the resource is missing.
struct DemoFixtures: Decodable, Equatable {
    struct Ticket: Decodable, Equatable {
        let ticketId: String
        let eventName: String
        let eventDate: String
        let venue: String
        let seat: String
        let barcodeRef: String
        let transferable: Bool
    }
    struct Comp: Decodable, Equatable {
        let price: Double
        let soldAt: String
    }
    struct Friend: Decodable, Equatable {
        let name: String
        let phone: String
    }

    let ticket: Ticket
    let comps: [Comp]
    let friend: Friend
    let platforms: [String]

    static let shared: DemoFixtures = load()

    static func load() -> DemoFixtures {
        guard let url = Bundle.main.url(forResource: "demo-fixtures", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let fixtures = try? JSONDecoder().decode(DemoFixtures.self, from: data)
        else { return .empty }
        return fixtures
    }

    /// Neutral fallback — contains no demo data (C8-safe).
    static let empty = DemoFixtures(
        ticket: Ticket(ticketId: "", eventName: "", eventDate: "", venue: "", seat: "", barcodeRef: "", transferable: false),
        comps: [],
        friend: Friend(name: "", phone: ""),
        platforms: []
    )
}
