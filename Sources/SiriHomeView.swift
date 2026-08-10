import SwiftUI

// MARK: - Siri "recent interactions" home (iOS 26 style)
//
// A dark, two-column staggered (masonry) grid of past-conversation cards: timestamp, bold
// title, truncated preview. Filter icon (top-right) is decorative; search (bottom-left)
// filters the cards; compose (bottom-right) and every card tap open the Siri chat.

struct SiriHomeView: View {
    let onOpenChat: () -> Void
    let onNewChat: () -> Void
    let onBackToMessages: () -> Void

    @State private var searching = false
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        ScrollView {
            masonry.padding(.horizontal, 16).padding(.top, 8)
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
    }

    // MARK: Masonry — alternating two-column split; right column nudged down for the stagger

    private var visibleCards: [SiriCard] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return cards }
        return cards.filter { $0.title.lowercased().contains(q) || $0.preview.lowercased().contains(q) }
    }

    private var masonry: some View {
        let shown = visibleCards
        let evens = shown.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element)
        let odds  = shown.enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element)
        return HStack(alignment: .top, spacing: 12) {
            column(evens)
            // ponytail: fixed offset fakes masonry — it only looks balanced for the six seeded
            // cards. Out of scope for the demo; height-balance the columns if content grows.
            column(odds).padding(.top, 44)
        }
    }

    private func column(_ items: [SiriCard]) -> some View {
        VStack(spacing: 12) {
            ForEach(items) { cardView($0) }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func cardView(_ card: SiriCard) -> some View {
        Button(action: onOpenChat) {
            VStack(alignment: .leading, spacing: 8) {
                Text(card.time).font(.caption).foregroundStyle(.secondary)
                Text(card.title).font(.title3.weight(.bold)).foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(card.preview).font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(.secondarySystemBackground)))
        }
        .buttonStyle(.plain)
    }

    // MARK: Top bar — filter icon, or the search field when searching

    private var topBar: some View {
        HStack(spacing: 10) {
            if searching {
                HStack {
                    TextField("Search", text: $searchText)
                        .textFieldStyle(.plain)
                        .foregroundStyle(Color(.label))
                        .focused($searchFocused)
                    Spacer()
                }
                .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10)
                .glassEffect(.regular, in: Capsule())
                .overlay { Capsule().strokeBorder(Color(.systemGray4), lineWidth: 1) }
                Button("Cancel") {
                    searchText = ""; searchFocused = false; searching = false
                }
                .foregroundStyle(.blue)
            } else {
                messagesBackButton
                Spacer()
                Button {} label: {   // ponytail: filter is decorative per spec
                    Image(systemName: "line.3.horizontal")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.blue)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular, in: Circle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 0)
        .padding(.bottom, 6)
    }

    // ponytail: plain text back-link, iOS style; duplicated in SiriChatView (6 lines beats a shared file)
    private var messagesBackButton: some View {
        Button(action: onBackToMessages) {
            Text("‹ Messages")
                .font(.subheadline)
                .foregroundStyle(Color(.systemGray))
        }
        .buttonStyle(.plain)
    }

    // MARK: Bottom bar — search (left) + compose (right)

    private var bottomBar: some View {
        HStack {
            glassCircleButton("magnifyingglass") {
                searching = true
                searchFocused = true
            }
            Spacer()
            glassCircleButton("square.and.pencil", action: onNewChat)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func glassCircleButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.blue)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
    }
}

// MARK: - Card model + seed (file-private)

private struct SiriCard: Identifiable {
    let id = UUID()
    let time: String
    let title: String
    let preview: String
}

// Mix of World Cup / resale cards and generic screenshot cards, newest-first.
// ponytail: every card opens the same seeded resale thread — the previews are set dressing,
// not conversations you can actually reopen. Out of scope for the demo.
private let cards: [SiriCard] = [
    .init(time: "9:51 AM", title: "Reselling Your Ticket",
          preview: "Here's the safest way to resell your face-value World Cup ticket through the FIFA marketplace."),
    .init(time: "9:48 AM", title: "Restaurant Identification",
          preview: "Based on your photos from March, it looks like you and your family ate at Emb…"),
    .init(time: "9:46 AM", title: "Cottage Cheese Pancakes Recipe",
          preview: "I've created a new note with the recipe for Cottage Cheese Pancake…"),
    .init(time: "9:40 AM", title: "Match Day Directions",
          preview: "Getting directions to MetLife Stadium for the Semi-Final — leave by 4:30 PM to beat traffic."),
    .init(time: "9:36 AM", title: "Refund vs. Resale",
          preview: "FIFA doesn't offer cash refunds for valid tickets — the resale marketplace is the supported alternative."),
    .init(time: "9:35 AM", title: "Blake Inquiry",
          preview: "Sorry, did you say Blake, Lake, Like, or Mike?"),
]
