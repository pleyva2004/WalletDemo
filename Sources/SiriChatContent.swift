import Foundation

// MARK: - Chat data model
//
// The vocabulary the Siri chat speaks: a conversation is [ChatTurn]; an assistant
// article's body is [ArticleBlock]. Lives here alongside the canned content it describes.

struct ChatTurn: Identifiable {
    let id = UUID()
    let kind: Kind

    enum Kind {
        case userBubble(String)
        case assistantArticle(title: String, body: [ArticleBlock], citations: [String])
        // ponytail: no payloads — one ticket, one plan in this demo, so the views read
        // `ticketMatch` / `resalePlan` / `placedOrders` directly
        case ticketFound
        case planProposal
        // Transient theater: typing dots while Siri "thinks", the progress checklist while
        // orders are "placed". Each gets replaced in the messages array by the real turn.
        case thinking
        case placingOrders
        case ordersPlaced
    }
}

enum ArticleBlock: Hashable {
    case paragraph(String)
    case bullet(String)
}

// MARK: - The ticket in question

let ticketMatch = "Argentina vs. Brazil"
let ticketDetail = "Semi-Final · Match 62 · Section 114, Row 12, Seat 7"

// MARK: - Plan proposal

// One step of the plan Siri asks permission to run. `platforms` renders as plain capsule
// chips, `apps` as SF-Symbol-plus-label chips (symbol name doubles as the label), `detail`
// as a secondary line under the title — all optional, so a plain step is just a title.
struct PlanStep: Identifiable {
    let id = UUID()
    let number: Int
    let title: String
    var detail: String = ""
    var apps: [String] = []
    var platforms: [String] = []
}

// Wordmark tiles in Resources/ (white background baked in), keyed by the platform
// names used in `resalePlan` and `placedOrders`.
let platformLogos: [String: String] = [
    "Ticketmaster": "TicketmasterLogo",
    "StubHub": "StubHubLogo",
    "Vivid Seats": "VividSeatsLogo",
]

// $400–$500 is the canonical range for the whole demo: it drives `authorizationSteps`
// (and its $360–$450 net after the 10% fee), `placedOrders`, and the "price range" answer.
// Change it here and those three have to move with it.
let resalePlan: [PlanStep] = [
    PlanStep(
        number: 1,
        title: "Connect to your accounts at verified resale marketplaces",
        platforms: ["Ticketmaster", "StubHub", "Vivid Seats"]
    ),
    PlanStep(
        number: 2,
        title: "Order your ticket be resold at market prices, $400–$500",
        apps: ["safari"]
    ),
    PlanStep(
        number: 3,
        title: "Transfer your ticket once a buyer's paid for it"
    ),
]

// The same three steps spelled out for the Continue with Apple authorization sheet —
// wordier, with the fine print Siri is asking permission for.
let authorizationSteps: [PlanStep] = [
    PlanStep(
        number: 1,
        title: "Connect to accounts related to user names Siri finds on your device or iCloud account.",
        detail: "Access to your Ticketmaster, StubHub, and Vivid Seats accounts will be linked to your Apple ID."
    ),
    PlanStep(
        number: 2,
        title: "Order your ticket be resold at suggested prices on each marketplace, currently $400–$500.",
        detail: "Argentina vs. Brazil: Semi-Final · Match 62 · Section 114, Row 12, Seat 7; 10% reseller fees paid if sold."
    ),
    PlanStep(
        number: 3,
        title: "Transfer your ticket to the buyer once the platform confirms the money's been received.",
        detail: "Resale funds are in an escrow account until the start of the event, currently $360–$450 after fees."
    ),
]

// MARK: - Match helper

// ponytail: stateless by design — it doesn't know what's already on screen, so agreeing twice
// appends a second plan card (buttonless, since `planDecided` is global to the view), and a
// fresh chat will happily produce a plan for a ticket it never mentioned. Out of scope for the
// demo: the screenshot flow answers once, in order.
func bestMatch(for prompt: String) -> ChatTurn.Kind {
    let lower = prompt.lowercased()
    // The ticket-found turn no longer has Yes/No buttons, so agreeing is what opens the plan card.
    let affirmatives = ["yes", "yeah", "yep", "sure", "ok", "okay", "do it", "sell", "resell", "list it"]
    if affirmatives.contains(where: { lower.hasPrefix($0) }) || lower.contains("resell") {
        return .planProposal
    }
    if let entry = cannedAnswers.first(where: { lower.contains($0.match) }) {
        return .assistantArticle(title: entry.title, body: entry.body, citations: entry.citations)
    }
    return .assistantArticle(
        title: "Hmm, not sure about that one",
        body: [
            .paragraph("I don't have a canned answer for that yet — try one of the suggestions from the + menu."),
        ],
        citations: ["fifa.com"]
    )
}

// MARK: - Plan outcome (appended once Sign in with Apple succeeds)

// Every order is placed the same day at the same status, so those two live here rather than
// repeating on each row.
struct PlacedOrder: Identifiable {
    let id = UUID()
    let platform: String
    let price: String
}

let ordersLine = "I've placed your Orders. You can track and manage them in Wallet."
let orderStatus = "Order placed"
let orderDate = "August 14, 2026"

let placedOrders: [PlacedOrder] = [
    PlacedOrder(platform: "Ticketmaster", price: "$400.00"),
    PlacedOrder(platform: "StubHub", price: "$450.00"),
    PlacedOrder(platform: "Vivid Seats", price: "$500.00"),
]

let defaultCitations = [
    "fifa.com/tickets/resale",
    "fifa.com/tickets/faq",
    "fifa.com/support",
    "fifa.com/marketplace/terms",
    "fifa.com/refunds",
]

// MARK: - Canned prompts (shown in the + Menu)

let micPrompt = "Can I get a refund instead?"
// ponytail: unwired on purpose — it's not in `cannedPrompts`, so the "price range" answer is
// reachable only by typing. Out of scope for the demo; the screenshot flow never opens it.
let peekPrompt = "How did you pick the $400–$500 price range?"

let cannedPrompts: [String] = [
    "Yes, help me resell it",
    micPrompt,
    "What if the buyer is a scalper?",
    "How long does payout take?",
    "Is transfer safer than resale?",
]

// MARK: - Canned answers table

// ponytail: match on first substring hit, lowercase. Add entries here to extend.
private let cannedAnswers: [(match: String, title: String, body: [ArticleBlock], citations: [String])] = [
    (
        match: "refund",
        title: "Refunds vs. resale",
        body: [
            .paragraph("FIFA's standard policy does not offer cash refunds for valid tickets — resale through the official marketplace is the supported alternative."),
            .paragraph("Exceptions apply in limited cases:"),
            .bullet("Match cancelled with no reschedule → full refund automatically"),
            .bullet("Double-charge or billing error → contact FIFA support within 14 days"),
            .bullet("Medical emergency → submit documentation to fifa.com/support"),
            .paragraph("Outside those cases, listing on the resale marketplace is the fastest path to recovering your cost."),
        ],
        citations: ["fifa.com/refunds", "fifa.com/support", "fifa.com/tickets/faq"]
    ),
    (
        match: "scalper",
        title: "Verified buyers only",
        body: [
            .paragraph("FIFA's Resale Marketplace is identity-verified: every buyer must have a confirmed FIFA ID and a real-name match. Scalping is structurally blocked."),
            .bullet("Buyers link a government-issued ID before any purchase"),
            .bullet("Ticket is non-transferable after the new issuance — re-reselling is disabled"),
            .bullet("Suspicious accounts are flagged and banned automatically"),
            .paragraph("If you receive a suspicious offer outside the official app, report it at fifa.com/support — do not accept payment outside the platform."),
        ],
        citations: ["fifa.com/marketplace/terms", "fifa.com/tickets/faq"]
    ),
    (
        match: "payout",
        title: "Payout timing",
        body: [
            .paragraph("Funds are released after the match is played, not at the moment of transfer."),
            .bullet("Transfer confirmed → funds held in escrow"),
            .bullet("Match kickoff + 24 hours → escrow released"),
            .bullet("5–7 business days → payment arrives in your linked account"),
            .paragraph("Bank processing times vary. FIFA pays via the payment method on file in your FIFA Ticketing account."),
        ],
        citations: ["fifa.com/tickets/resale", "fifa.com/tickets/faq"]
    ),
    (
        match: "transfer",
        title: "Transfer vs. resale",
        body: [
            .paragraph("Transfer and resale are two distinct flows in the FIFA Ticketing app:"),
            .bullet("Transfer: gift the ticket for free to any FIFA ID holder — fastest, no payment involved"),
            .bullet("Resale: list at face value or below through the marketplace — you get paid"),
            .paragraph("If you trust the recipient and don't need the money back, a direct transfer is simpler and clears instantly. Resale is better when you want to recoup the cost."),
        ],
        citations: ["fifa.com/tickets/resale", "fifa.com/tickets/faq"]
    ),
    (
        match: "price range",
        title: "How I priced it",
        body: [
            .paragraph("$400–$500 brackets what comparable Semi-Final seats are clearing at right now, capped at your original face value."),
            .bullet("Section 114 sits in the lower bowl behind the corner flag"),
            .bullet("Recent Row 8–16 sales in that section: $410–$490"),
            .bullet("Face value on your ticket is $500 — resale can't exceed it"),
            .paragraph("The floor is set high enough to avoid an instant lowball and low enough to clear well before kickoff. Ask me to change it and I'll relist."),
        ],
        citations: ["fifa.com/tickets/resale", "fifa.com/marketplace/terms"]
    ),
]
