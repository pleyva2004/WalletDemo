import SwiftUI

// MARK: - Interactive Siri chat screen (iOS 26 style)
//
// Renders a scrollable list of ChatTurns (a plan-proposal card, assistant articles, user
// bubbles). Opens on Siri reporting the ticket it found; answering yes appends the resale
// plan, and Continue with Apple appends the listing-progress turn. The + button, TextField
// pill, mic button, citation chip, and peek text are all wired — no new chrome added, same
// visual look throughout.

struct SiriChatView: View {
    let onBack: () -> Void
    let onBackToMessages: () -> Void

    @State private var messages: [ChatTurn]
    @State private var draft: String = ""
    @State private var planDecided = false
    @State private var sourcesSheet: SourceList?
    @State private var showAuthSheet = false
    @FocusState private var fieldFocused: Bool
    @Environment(\.openURL) private var openURL

    // fresh = true starts an empty "new chat"; false resumes the seeded resale conversation.
    init(fresh: Bool = false, onBack: @escaping () -> Void, onBackToMessages: @escaping () -> Void) {
        self.onBack = onBack
        self.onBackToMessages = onBackToMessages
        _messages = State(initialValue: fresh ? [] : seedMessages)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(messages) { turn in
                        turnView(turn)
                    }
                    // Tall tail spacer so a fresh Siri turn can pin to the top of the
                    // viewport even when the reply is shorter than the screen.
                    Color.clear
                        .containerRelativeFrame(.vertical) { height, _ in height * 0.75 }
                        .id("bottom")
                }
            }
            .onChange(of: messages.count) { _, _ in
                guard let last = messages.last else { return }
                withAnimation {
                    if case .userBubble = last.kind {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    } else {
                        proxy.scrollTo(last.id, anchor: .top)
                    }
                }
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { inputBar }
        .overlay { sourcesOverlay }
        .overlay { authSheetOverlay }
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

    private var sheetSpring: Animation { .spring(response: 0.4, dampingFraction: 0.9) }

    private func dismissSources() {
        withAnimation(sheetSpring) { sourcesSheet = nil }
    }

    // MARK: Continue-with-Apple authorization sheet

    // Same bottom-pinned pattern as the sources panel: dimming scrim plus a panel flush to the
    // bottom edge. Confirm runs the plan; X and the scrim back out without approving.
    @ViewBuilder
    private var authSheetOverlay: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if showAuthSheet {
                    Color.black.opacity(0.35)
                        .onTapGesture { dismissAuthSheet() }
                        .transition(.opacity)
                    authSheet
                        .frame(maxWidth: .infinity)
                        .frame(height: geo.size.height * 0.82)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(panelShape)
                        .transition(.move(edge: .bottom))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .ignoresSafeArea()
        .allowsHitTesting(showAuthSheet)
    }

    private var authSheet: some View {
        VStack(spacing: 12) {
            ZStack {
                Text("Continue with Apple").font(.title2.weight(.semibold))
                HStack {
                    Button(action: dismissAuthSheet) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color(.systemBackground)))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)

            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 4) {
                    Text("Help reselling your ticket").font(.title3.weight(.bold))
                    Text("Authorization to complete below on your behalf")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)

                ForEach(authorizationSteps) { planStepView($0) }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(.systemBackground)))
            .padding(.horizontal, 12)

            confirmRow
        }
    }

    // The real thing: fires Sign in with Apple, so Apple's own sheet slides up over ours with the
    // double-click side button prompt. Only a genuine credential advances the flow.
    // ponytail: "iphone" + a triangle for the side-button glyph — the real one isn't an SF Symbol
    private var confirmRow: some View {
        Button {
            AppleAuthorizer.shared.authorize { authorized in
                guard authorized else { return }
                self.dismissAuthSheet()
                withAnimation { self.approvePlan() }
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: "iphone").foregroundStyle(.blue)
                Image(systemName: "arrowtriangle.left.fill").font(.caption2).foregroundStyle(.blue)
                Text("Confirm with Side Button").font(.title3.weight(.medium)).padding(.leading, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, 30)
    }

    private func dismissAuthSheet() {
        withAnimation(sheetSpring) { showAuthSheet = false }
    }

    // MARK: Turn dispatch

    @ViewBuilder
    private func turnView(_ turn: ChatTurn) -> some View {
        switch turn.kind {
        case .userBubble(let text):
            userBubbleView(text: text, id: turn.id)
        case .assistantArticle(let title, let body, let citations):
            articleView(title: title, body: body, citations: citations, turnID: turn.id)
        case .ticketFound:
            ticketFoundView.id(turn.id)
        case .planProposal:
            planCardView.id(turn.id)
        case .ordersPlaced:
            ordersPlacedView.id(turn.id)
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

    // MARK: Ticket-found turn

    // Siri confirming what it found and asking whether to resell it. No buttons — the answer
    // comes from the input bar ("Yes, help me resell it" in the + menu appends the plan).
    private var ticketFoundView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("I found your event ticket. Would you like me to help you resell it?")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                if let dest = URL(string: "shoebox://") { openURL(dest) }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    appIconRow(["WalletIcon"], size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ticketMatch).font(.body.weight(.semibold))
                        Text(ticketDetail).font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(.secondarySystemBackground)))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 20)
    }

    // MARK: Plan proposal turn

    // Siri laying out the plan and asking for one approval. Page-level text like the
    // ticket-found turn (no card); the approval is the Continue with Apple button.
    private var planCardView: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Here's how I can help you resell your ticket:")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(resalePlan) { planStepView($0) }

            if !planDecided {
                Text("Tap below if you'd like me to take care of this for you.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                continueWithAppleButton
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 20)
    }

    // ponytail: plain black button, not AuthenticationServices' SignInWithAppleButton —
    // nothing actually signs in, the tap just opens the authorization sheet.
    private var continueWithAppleButton: some View {
        Button { withAnimation(sheetSpring) { showAuthSheet = true } } label: {
            HStack(spacing: 8) {
                Image(systemName: "apple.logo").font(.body.weight(.medium))
                Text("Continue with Apple").font(.body.weight(.semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 24)
    }

    private func planStepView(_ step: PlanStep) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(step.number).")
                .font(.body.monospacedDigit())

            VStack(alignment: .leading, spacing: 8) {
                Text(step.title).font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if !step.detail.isEmpty {
                    Text(step.detail).font(.body).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Chips share the trailing slot, so every title lines up with its number.
                if !step.apps.isEmpty {
                    HStack(spacing: 6) { ForEach(step.apps, id: \.self) { appChip($0) } }
                }
                // ponytail: plain wrapping HStack — three short labels, no flow layout needed
                if !step.platforms.isEmpty {
                    HStack(spacing: 6) { ForEach(step.platforms, id: \.self) { platformChip($0) } }
                }
            }
        }
    }

    // ponytail: SF Symbol instead of a bundled Safari PNG — the symbol name doubles as the label
    private func appChip(_ symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 17, height: 17)
                .background(Circle().fill(Color.blue))
            Text(symbol.capitalized).font(.caption.weight(.medium))
        }
        .padding(.leading, 4).padding(.trailing, 10).padding(.vertical, 4)
        .background(Capsule().fill(Color(.systemGray5)))
    }

    // The bundled Wallet + Passwords PNGs ship pre-masked with black corners, so re-clip
    // them to a squircle to keep the corners from reading as dark squares on the card.
    // ponytail: UIImage(named:) — these are loose PNGs in Resources/, not an asset catalog,
    // so SwiftUI's Image("name") finds nothing and renders blank.
    // Takes an array because the card used to stack Wallet + Passwords; both call sites now
    // pass Wallet alone, which leaves PasswordsIcon.png (and match-hero.png) orphaned in
    // Resources/. Out of scope for the demo — harmless, don't prune.
    private func appIconRow(_ names: [String], size: CGFloat = 30) -> some View {
        HStack(spacing: -8) {
            ForEach(names, id: \.self) { name in
                Image(uiImage: UIImage(named: name) ?? UIImage())
                    .resizable()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                            .strokeBorder(Color(.secondarySystemBackground), lineWidth: 2)
                    }
            }
        }
    }

    private func platformChip(_ name: String) -> some View {
        Image(uiImage: UIImage(named: platformLogos[name] ?? "") ?? UIImage())
            .resizable()
            .scaledToFit()
            .frame(height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(.systemGray5), lineWidth: 1)
            }
    }

    // MARK: Plan approval

    private func approvePlan() {
        planDecided = true
        appendTurn(.ordersPlaced)
    }

    // MARK: Orders-placed turn

    // What Siri reports back once the real Sign in with Apple authorization goes through.
    private var ordersPlacedView: some View {
        VStack(alignment: .leading, spacing: 14) {
            appleConfirmedBadge
            Text(ordersLine)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(placedOrders) { orderRow($0) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 20)
    }

    private var appleConfirmedBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark")
                .font(.footnote.weight(.heavy))
                .foregroundStyle(.white)
            Text("Continued with Apple")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
        }
        .padding(.leading, 8).padding(.trailing, 14).padding(.vertical, 8)
        .background(Capsule().fill(.black))
    }

    // Same card as the ticket-found turn, with the price pinned to the trailing edge.
    // Tapping deep-links into Wallet, where the orders can be tracked.
    private func orderRow(_ order: PlacedOrder) -> some View {
        Button {
            if let dest = URL(string: "shoebox://") { openURL(dest) }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                appIconRow(["WalletIcon"], size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(order.platform).font(.title3.weight(.semibold))
                    Text(orderStatus).font(.subheadline).foregroundStyle(.secondary)
                    Text(orderDate).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(order.price).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(.secondarySystemBackground)))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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

                // ponytail: nothing is recorded — the mic replays one fixed prompt so the
                // dictation path can be demoed without Speech permissions. Out of scope.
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
// The panel content lives in SourcesSheetGlass.swift; this is just the optional that
// drives `sourcesOverlay` — non-nil means the panel is up. (Identifiable is left over
// from the .sheet(item:) version and costs nothing.)

private struct SourceList: Identifiable {
    let id = UUID()
    let urls: [String]
}

