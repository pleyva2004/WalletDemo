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
    @State private var sourcesSheet: SourceList?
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
        .overlay { sourcesOverlay }
    }

    // MARK: Sources panel (bottom-pinned container)

    // A custom bottom sheet: a full-screen dimming scrim (tap to dismiss) plus a panel
    // pinned flush to the bottom edge, sized to 37% of the screen with only its top corners
    // rounded. Replaces .sheet so the panel can span to the bottom (iOS 26 partial sheets float).
    @ViewBuilder
    private var sourcesOverlay: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if let list = sourcesSheet {
                    Color.black.opacity(0.35)
                        .onTapGesture { dismissSources() }
                        .transition(.opacity)
                    SourcesSheetGlass(urls: list.urls, onClose: dismissSources)
                        .frame(maxWidth: .infinity)
                        .frame(height: geo.size.height * 0.37)
                        .glassEffect(.regular, in: panelShape)
                        .transition(.move(edge: .bottom))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .ignoresSafeArea()
        .allowsHitTesting(sourcesSheet != nil) // let touches pass through when hidden
    }

    private var panelShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous)
    }

    private func dismissSources() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { sourcesSheet = nil }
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

            citationChip(citations: citations).padding(.top, 4)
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

    // Tapping opens the sources in a bottom sheet — the chat flow is left untouched.
    private func citationChip(citations: [String]) -> some View {
        Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                sourcesSheet = SourceList(urls: citations.isEmpty ? defaultCitations : citations)
            }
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
}

// MARK: - Sources sheet state (file-private)
//
// SourcesSheet itself lives in SourcesSheet.swift; this is just the Identifiable
// item that drives .sheet(item:).

private struct SourceList: Identifiable {
    let id = UUID()
    let urls: [String]
}

