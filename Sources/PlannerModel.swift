import Foundation
import FoundationModels

/// Drives the Foundation Models planning session and the availability gate.
///
/// Availability gate (C4/P3): if `SystemLanguageModel` is unavailable OR the
/// `ForceCannedPlan` debug flag is set, the canned fallback plan flows through the
/// *identical* card + handoff path as a real generation — so the demo never dead-ends.
@MainActor
final class PlannerModel: ObservableObject {
    enum Phase: Equatable { case idle, generating, done, fallback }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var partial: SellPlan.PartiallyGenerated?   // progressive stream
    @Published private(set) var plan: SellPlan?                         // final — feeds the C4 handoff
    @Published private(set) var usedFallback = false

    private let ticket: DemoFixtures.Ticket

    init(ticket: DemoFixtures.Ticket = DemoFixtures.shared.ticket) {
        self.ticket = ticket
    }

    var isModelAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    func generate() async {
        let forceCanned = UserDefaults.standard.bool(forKey: "ForceCannedPlan")
        guard isModelAvailable, !forceCanned else { useFallback(); return }

        phase = .generating
        do {
            let session = LanguageModelSession(
                tools: [ComparablePricesTool(), PlatformEligibilityTool()],
                instructions: Self.instructions
            )
            let stream = session.streamResponse(to: Self.prompt(for: ticket), generating: SellPlan.self)
            var lastRaw: GeneratedContent?
            for try await snapshot in stream {
                partial = snapshot.content          // render progressively in the card
                lastRaw = snapshot.rawContent
            }
            if let raw = lastRaw { plan = try SellPlan(raw) }   // concrete plan for the handoff
            phase = .done
        } catch {
            // Any generation/tool failure degrades to the same canned fallback.
            useFallback()
        }
    }

    private func useFallback() {
        usedFallback = true
        partial = nil
        plan = cannedFallbackPlan
        phase = .fallback
    }

    // MARK: - Prompt

    static let instructions = """
    You are a ticket resale advisor. The user can no longer attend an event and wants to resell \
    their ticket safely at a fair price. Produce a concise resale plan. Call getComparablePrices to \
    ground the price range in recent sales, and getEligiblePlatforms to pick ranked platforms. Price \
    at or below face value for a quick, fair sale. Every platform name MUST be one of the eligible \
    platform ids returned by the tool.
    """

    static func prompt(for ticket: DemoFixtures.Ticket) -> String {
        """
        Ticket: \(ticket.eventName) at \(ticket.venue) on \(ticket.eventDate), seat \(ticket.seat).
        Produce a SellPlan: a suggested resale price range, ranked platforms each with a short reason, \
        an overall rationale, and buyer-facing listing copy.
        """
    }
}
