import SwiftUI

// MARK: - Interactive Siri chat screen (iOS 26 style)
//
// Renders a scrollable list of ChatTurns (assistant articles + user bubbles). Seeded with the
// "Reselling your World Cup ticket" answer. The + button, TextField pill, mic button, citation
// chip, and peek text are all wired — no new chrome added, same visual look throughout.

struct SiriChatView: View {
    let onBack: () -> Void
    let onBackToMessages: () -> Void

    @State private var messages: [ChatTurn]
    @State private var draft: String = ""
    @State private var showPeek: Bool
    @FocusState private var fieldFocused: Bool

    // fresh = true starts an empty "new chat"; false resumes the seeded resale conversation.
    init(fresh: Bool = false, onBack: @escaping () -> Void, onBackToMessages: @escaping () -> Void) {
        self.onBack = onBack
        self.onBackToMessages = onBackToMessages
        _messages = State(initialValue: fresh ? [] : seedMessages)
        _showPeek = State(initialValue: !fresh)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(messages) { turn in
                        turnView(turn)
                    }
                    if showPeek {
                        peekButton
                    }
                    Color.clear.frame(height: 32).id("bottom")
                }
            }
            .onChange(of: messages.count) { _ in
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { inputBar }
    }

    // MARK: Turn dispatch

    @ViewBuilder
    private func turnView(_ turn: ChatTurn) -> some View {
        switch turn.kind {
        case .userBubble(let text):
            userBubbleView(text: text, id: turn.id)
        case .assistantArticle(let title, let body, let citations):
            articleView(title: title, body: body, citations: citations, turnID: turn.id)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                messagesBackButton
                Button(action: onBack) {
                    Image(systemName: "chevron.backward")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.blue)
                        .frame(width: 38, height: 38)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Circle())
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 0)
        .padding(.bottom, 6)
    }

    // ponytail: plain text back-link, iOS style; duplicated in SiriHomeView (6 lines beats a shared file)
    private var messagesBackButton: some View {
        Button(action: onBackToMessages) {
            Text("‹ Messages")
                .font(.subheadline)
                .foregroundStyle(Color(.systemGray))
        }
        .buttonStyle(.plain)
    }

    // MARK: Article turn

    private func articleView(title: String, body: [ArticleBlock], citations: [String], turnID: UUID) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(.largeTitle, design: .serif).weight(.bold))
                .padding(.top, 22)

            ForEach(body, id: \.self) { block in
                switch block {
                case .paragraph(let text):
                    Text(text).font(.body)
                case .bullet(let text):
                    bulletView(text)
                }
            }

            citationChip(citations: citations, turnID: turnID).padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .id(turnID)
    }

    private func bulletView(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(Color.secondary)
                .frame(width: 5, height: 5)
                .offset(y: -3)
            Text(text).font(.body.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // ponytail: citation chip is per-turn so every article's chip fires its own append
    private func citationChip(citations: [String], turnID: UUID) -> some View {
        Button {
            appendTurn(.userBubble("Show sources"))
            appendTurn(sourcesAnswer(for: citations))
        } label: {
            HStack(spacing: 6) {
                Text(citations.first ?? "fifa.com").font(.footnote).foregroundStyle(.secondary)
                Text("+\(citations.count - 1)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Color(.systemGray5)))
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(Color(.systemGray6)))
        }
        .buttonStyle(.plain)
    }

    // MARK: User bubble turn

    private func userBubbleView(text: String, id: UUID) -> some View {
        HStack {
            Spacer(minLength: 60)
            Text(text)
                .font(.body)
                .foregroundStyle(Color(.label))
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.systemGray5)))
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .id(id)
    }

    // MARK: Peek button

    // ponytail: peek hides itself after tap — simplest state reduction
    private var peekButton: some View {
        Button {
            showPeek = false
            appendTurn(.userBubble(peekPrompt))
            appendTurn(bestMatch(for: peekPrompt))
        } label: {
            Text("Resale requires an active FIFA ID and typically clears in ~48 hours…")
                .font(.body).foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 28)
    }

    // MARK: Bottom input bar

    private var inputBar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 10) {
                Menu {
                    ForEach(cannedPrompts, id: \.self) { prompt in
                        Button(prompt) {
                            fieldFocused = false
                            appendTurn(.userBubble(prompt))
                            appendTurn(bestMatch(for: prompt))
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.title3.weight(.regular))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Circle())
                .overlay { Circle().strokeBorder(Color(.systemGray4), lineWidth: 1) }

                HStack {
                    TextField("Ask Siri", text: $draft)
                        .textFieldStyle(.plain)
                        .foregroundStyle(Color(.label))
                        .submitLabel(.send)
                        .focused($fieldFocused)
                        .onSubmit { submitDraft() }
                    Spacer()
                }
                .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10)
                .glassEffect(.regular, in: Capsule())
                .overlay { Capsule().strokeBorder(Color(.systemGray4), lineWidth: 1) }

                Button {
                    fieldFocused = false
                    appendTurn(.userBubble(micPrompt))
                    appendTurn(bestMatch(for: micPrompt))
                } label: {
                    Image(systemName: "mic")
                        .font(.title3.weight(.regular))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Circle())
                .overlay { Circle().strokeBorder(Color(.systemGray4), lineWidth: 1) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    // MARK: Helpers

    private func submitDraft() {
        let trimmed = draft.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        draft = ""
        appendTurn(.userBubble(trimmed))
        appendTurn(bestMatch(for: trimmed))
    }

    private func appendTurn(_ kind: ChatTurn.Kind) {
        messages.append(ChatTurn(kind: kind))
    }

    private func sourcesAnswer(for citations: [String]) -> ChatTurn.Kind {
        let urls = citations.isEmpty ? defaultCitations : citations
        let lines = urls.map { url in ArticleBlock.bullet("↗ \(url)") }
        return .assistantArticle(
            title: "Sources",
            body: [.paragraph("Here are the references behind this answer:")] + lines,
            citations: ["fifa.com"]
        )
    }
}

// MARK: - Match helper (file-private)

private func bestMatch(for prompt: String) -> ChatTurn.Kind {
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

private let seedMessages: [ChatTurn] = [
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

private let defaultCitations = [
    "fifa.com/tickets/resale",
    "fifa.com/tickets/faq",
    "fifa.com/support",
    "fifa.com/marketplace/terms",
    "fifa.com/refunds",
]

// MARK: - Canned prompts (shown in the + Menu)

private let micPrompt = "Can I get a refund instead?"
private let peekPrompt = "Resale requires an active FIFA ID — walk me through it"

private let cannedPrompts: [String] = [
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

// MARK: - Data types (file-private)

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
