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
    }
}

enum ArticleBlock: Hashable {
    case paragraph(String)
    case bullet(String)
}

// MARK: - Match helper

func bestMatch(for prompt: String) -> ChatTurn.Kind {
    let lower = prompt.lowercased()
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

// MARK: - Seed

let seedMessages: [ChatTurn] = [
    ChatTurn(kind: .assistantArticle(
        title: "Reselling your\nWorld Cup ticket",
        body: [
            .paragraph("The FIFA Resale Marketplace lets registered ticket holders resell face-value tickets to verified buyers. If you can't make the match, this is the safest path:"),
            .bullet("List your ticket in the FIFA Ticketing app"),
            .bullet("Set a price at or below the original face value"),
            .bullet("Transfer completes 1:1 to the verified buyer"),
            .bullet("Payout arrives 5–7 days after the match"),
            .paragraph("Once resold, your original ticket is revoked and a new digital ticket is issued to the buyer — no meetups, no PDFs."),
        ],
        citations: defaultCitations
    )),
    ChatTurn(kind: .userBubble("How do I resell my\nWorld Cup ticket?")),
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
let peekPrompt = "Resale requires an active FIFA ID — walk me through it"

let cannedPrompts: [String] = [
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
        match: "walk me through",
        title: "Setting up your FIFA ID for resale",
        body: [
            .paragraph("An active FIFA ID is required before you can list or transfer a ticket. It takes about five minutes to verify."),
            .bullet("Go to fifa.com and sign in or create a free account"),
            .bullet("Navigate to My Profile → Verify Identity"),
            .bullet("Upload a government-issued ID (passport or national ID)"),
            .bullet("Verification usually completes within 1–2 hours"),
            .paragraph("Once verified, your FIFA ID is linked to every ticket in your account and you can proceed with the resale listing."),
        ],
        citations: ["fifa.com/tickets/resale", "fifa.com/support"]
    ),
]
