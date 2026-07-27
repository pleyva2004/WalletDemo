import SwiftUI

// MARK: - Mock Siri chat screen (iOS 26 style)
//
// Static answer card for reselling the fixture event ticket — serif title, article
// body with bullets, citation chip, user bubble, and a Liquid Glass "Ask Siri" input
// pill that content scrolls behind. Not a real Siri UI; no input wired.

struct SiriChatView: View {
    let onBack: () -> Void
    var onListForResale: (SellPlan) -> Void = { _ in }

    @StateObject private var planner = PlannerModel()
    @StateObject private var linkFlow = LinkAccountFlow()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                article
                PlanCardView(planner: planner)
                listCTA
                userBubble
                peek
                Color.clear.frame(height: 32)
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { inputBar }
        .task { await planner.generate() }
    }

    // MARK: Top bar (just the back button)

    private var topBar: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.backward")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.blue)
                    .frame(width: 38, height: 38)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular, in: Circle())
            Spacer()
            linkButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    // P4: minimal "Link marketplace account" entry point + linked-state indicator.
    private var linkButton: some View {
        Button { linkFlow.startLinking() } label: {
            HStack(spacing: 5) {
                Image(systemName: linkFlow.isLinked ? "checkmark.seal.fill" : "person.crop.circle.badge.plus")
                Text(linkFlow.isLinked ? "Linked" : "Link account")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(linkFlow.isLinked ? .green : .blue)
            .padding(.horizontal, 10).padding(.vertical, 7)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular, in: Capsule())
    }

    // MARK: Article body

    private var article: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Reselling your ticket")
                .font(.system(.largeTitle, design: .serif).weight(.bold))
                .padding(.top, 22)

            Text("The resale marketplace lets registered ticket holders resell face-value tickets to verified buyers. If you can't make \(DemoFixtures.shared.ticket.eventName), this is the safest path:")
                .font(.body)

            VStack(alignment: .leading, spacing: 8) {
                bullet("List your ticket on \(DemoFixtures.shared.platforms.first?.capitalized ?? "the marketplace")")
                bullet("Set a price at or below the original face value")
                bullet("Transfer completes 1:1 to the verified buyer")
                bullet("Payout arrives 5–7 days after the event")
            }

            Text("Once resold, your original ticket is revoked and a new digital ticket is issued to the buyer — no meetups, no PDFs.")
                .font(.body)

            citation.padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    // Plan → commerce handoff CTA: submits the generated (or fallback) SellPlan (C4).
    private var listCTA: some View {
        Button {
            if let plan = planner.plan { onListForResale(plan) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "tag.fill")
                Text("List my ticket for resale").fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(planner.plan == nil ? Color.gray : Color.blue))
        }
        .buttonStyle(.plain)
        .disabled(planner.plan == nil)
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(Color.secondary)
                .frame(width: 5, height: 5)
                .offset(y: -3)
            Text(text).font(.body.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var citation: some View {
        HStack(spacing: 6) {
            Text("\(DemoFixtures.shared.platforms.first ?? "marketplace").com").font(.footnote).foregroundStyle(.secondary)
            Text("+4").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(Color(.systemGray5)))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(Color(.systemGray6)))
    }

    // MARK: Trailing user bubble

    private var userBubble: some View {
        HStack {
            Spacer(minLength: 60)
            Text("How do I resell my ticket?")
                .font(.body)
                .foregroundStyle(Color(.label))
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.systemGray5)))
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    // ponytail: one-line peek at the "next" Siri answer scrolling under the input pill
    private var peek: some View {
        Text("Resale requires an active account and typically clears in ~48 hours…")
            .font(.body).foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 20)
            .padding(.top, 28)
    }

    // MARK: Bottom input bar (Liquid Glass)

    private var inputBar: some View {
        HStack(spacing: 10) {
            Button {} label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular, in: Circle())

            HStack {
                Text("Ask Siri").foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10)
            .glassEffect(.regular, in: Capsule())

            Button {} label: {
                Image(systemName: "mic")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular, in: Circle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
