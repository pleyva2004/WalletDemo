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
    @State private var micListening = false
    // The seeded resume opens on typing dots — Siri "searches Wallet" for a beat before
    // reporting the ticket it found.
    @State private var seedPending: Bool
    @FocusState private var fieldFocused: Bool
    @Environment(\.openURL) private var openURL

    // fresh = true starts an empty "new chat"; false resumes the seeded resale conversation.
    init(fresh: Bool = false, onBack: @escaping () -> Void, onBackToMessages: @escaping () -> Void) {
        self.onBack = onBack
        self.onBackToMessages = onBackToMessages
        _messages = State(initialValue: fresh ? [] : [ChatTurn(kind: .thinking)])
        _seedPending = State(initialValue: !fresh)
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
            // Keyed to the last turn's id, not the count, so swapping the thinking dots
            // for the real reply in place still triggers a scroll.
            .onChange(of: messages.last?.id) { _, _ in
                guard let last = messages.last else { return }
                withAnimation {
                    switch last.kind {
                    case .userBubble:
                        proxy.scrollTo("bottom", anchor: .bottom)
                    case .thinking:
                        // After a user message, keep that bubble on screen with the skeleton
                        // beneath it; a skeleton with no bubble above (chat open, the beats
                        // around placing orders) pins itself to the top instead.
                        if messages.count >= 2, case .userBubble = messages[messages.count - 2].kind {
                            proxy.scrollTo(messages[messages.count - 2].id, anchor: .top)
                        } else {
                            proxy.scrollTo(last.id, anchor: .top)
                        }
                    default:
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
        .task {
            // The beat between "Ask Siri for Help" and Siri reporting what it found. The
            // seed dots are always index 0 (anything the user sends meanwhile appends after),
            // and swapping in place inside withAnimation is what arms the ticket turn's
            // entrance: streaming intro + card shimmer.
            guard seedPending else { return }
            seedPending = false
            try? await Task.sleep(for: .seconds(Double.random(in: 1.9...2.9)))
            guard let first = messages.first, case .thinking = first.kind else { return }
            withAnimation { messages[0] = ChatTurn(kind: .ticketFound) }
        }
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
        case .thinking:
            thinkingView.id(turn.id)
        case .placingOrders:
            placingOrdersView(turn).id(turn.id)
        case .ordersPlaced:
            ordersPlacedView.id(turn.id)
        }
    }

    // MARK: Thinking + placing-orders turns (loading theater)

    private var thinkingView: some View {
        ThinkingSkeletonView()
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 20)
    }

    private func placingOrdersView(_ turn: ChatTurn) -> some View {
        // The checklist resolves into another text skeleton — Siri "writes up" the report —
        // before the orders-placed turn takes its place.
        PlacingOrdersView {
            guard let idx = messages.firstIndex(where: { $0.id == turn.id }) else { return }
            let thinking = ChatTurn(kind: .thinking)
            withAnimation { messages[idx] = thinking }
            resolveThinking(thinking.id, into: .ordersPlaced)
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 20)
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
            // Streams while the card below shimmers — the words finish right as it resolves.
            StreamingText(text: "I found your event ticket. Would you like me to help you resell it?")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            SkeletonRevealView {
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
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 20)
    }

    // MARK: Plan proposal turn

    // Siri laying out the plan and asking for one approval. Page-level text like the
    // ticket-found turn (no card); the approval is the Continue with Apple button.
    private var planCardView: some View {
        let header = "Here's how I can help you resell your ticket:"
        let tapBelow = "Tap below if you'd like me to take care of this for you."
        // Each step starts speaking when the previous one finishes; a step with chips holds
        // the floor a beat longer so they can land before the next number appears.
        var stepStarts: [Double] = []
        var clock = streamDuration(header)
        for step in resalePlan {
            stepStarts.append(clock)
            clock += streamDuration(step.title)
            clock += (step.apps.isEmpty && step.platforms.isEmpty) ? 0.15 : 0.4
        }
        let tapStart = clock
        return VStack(alignment: .leading, spacing: 22) {
            StreamingText(text: header)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            // Choreography lives here, not in the shared row: planStepView only streams when
            // handed a streamFrom offset, so the auth sheet's reuse stays static.
            ForEach(Array(resalePlan.enumerated()), id: \.element.id) { index, step in
                RevealAfter(delay: stepStarts[index]) {
                    planStepView(step, streamFrom: stepStarts[index])
                }
            }

            if !planDecided {
                StreamingText(text: tapBelow, startDelay: tapStart)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                RevealAfter(delay: tapStart + streamDuration(tapBelow)) {
                    continueWithAppleButton
                }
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

    // streamFrom non-nil makes the row speak: the number fades in with the row, the title
    // streams from that offset, and the chips wait for the title to finish. nil (the auth
    // sheet) renders everything statically.
    private func planStepView(_ step: PlanStep, streamFrom: Double? = nil) -> some View {
        let chipDelay = (streamFrom ?? 0) + streamDuration(step.title)
        return HStack(alignment: .top, spacing: 10) {
            Text("\(step.number).")
                .font(.body.monospacedDigit())

            VStack(alignment: .leading, spacing: 8) {
                if let start = streamFrom {
                    StreamingText(text: step.title, startDelay: start)
                        .font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(step.title).font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !step.detail.isEmpty {
                    Text(step.detail).font(.body).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Chips share the trailing slot, so every title lines up with its number.
                // nil delay = static (the auth sheet); otherwise they wait out the title.
                if !step.apps.isEmpty {
                    RevealAfter(delay: streamFrom == nil ? nil : chipDelay) {
                        HStack(spacing: 6) { ForEach(step.apps, id: \.self) { appChip($0) } }
                    }
                }
                // ponytail: plain wrapping HStack — three short labels, no flow layout needed
                if !step.platforms.isEmpty {
                    RevealAfter(delay: streamFrom == nil ? nil : chipDelay) {
                        HStack(spacing: 6) { ForEach(step.platforms, id: \.self) { platformChip($0) } }
                    }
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
        appendReply(.placingOrders)
    }

    // MARK: Orders-placed turn

    // What Siri reports back once the real Sign in with Apple authorization goes through.
    private var ordersPlacedView: some View {
        // Badge pops first, the line speaks, then the cards land one by one after it's done.
        let lineStart = 0.2
        let cardsStart = lineStart + streamDuration(ordersLine) + 0.15
        return VStack(alignment: .leading, spacing: 14) {
            RevealAfter(delay: 0, rise: 0, scale: 0.8, animation: popSpring) {
                appleConfirmedBadge
            }
            StreamingText(text: ordersLine, startDelay: lineStart)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(placedOrders.enumerated()), id: \.element.id) { index, order in
                RevealAfter(delay: cardsStart + Double(index) * orderStaggerStep,
                            rise: 0, scale: 0.9, animation: popSpring) {
                    orderRow(order)
                }
            }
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
        // Each piece starts speaking when the previous one finishes — cumulative offsets,
        // all computable up front because the "stream" is canned.
        var starts: [Double] = []
        var clock = streamDuration(title)
        for block in body {
            starts.append(clock)
            clock += streamDuration(block.text)
        }
        return VStack(alignment: .leading, spacing: 14) {
            StreamingText(text: title)
                .font(.system(.largeTitle, design: .serif).weight(.bold))
                .padding(.top, 22)

            // ponytail: id-by-offset like PlacingOrdersView — ArticleBlock is Hashable, not
            // Identifiable, and two identical paragraphs would collide under id: \.self.
            ForEach(Array(body.enumerated()), id: \.offset) { index, block in
                RevealAfter(delay: starts[index], rise: 8, blur: 4) {
                    switch block {
                    case .paragraph(let text):
                        StreamingText(text: text, startDelay: starts[index]).font(.body)
                    case .bullet(let text):
                        bulletView(text, startDelay: starts[index])
                    }
                }
            }

            RevealAfter(delay: clock, rise: 8, blur: 4) {
                citationChip(citations: citations).padding(.top, 4)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .id(turnID)
    }

    private func bulletView(_ text: String, startDelay: Double = 0) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(Color.secondary)
                .frame(width: 5, height: 5)
                .offset(y: -3)
            StreamingText(text: text, startDelay: startDelay)
                .font(.body.weight(.semibold))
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
                            appendReply(bestMatch(for: prompt))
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
                // dictation path can be demoed without Speech permissions; one second of
                // waveform sells the listening. The withAnimation wrappers are load-bearing:
                // contentTransition only animates inside an animated transaction.
                Button {
                    guard !micListening else { return }
                    fieldFocused = false
                    withAnimation { micListening = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.0))
                        withAnimation { micListening = false }
                        appendTurn(.userBubble(micPrompt))
                        appendReply(bestMatch(for: micPrompt))
                    }
                } label: {
                    Image(systemName: micListening ? "waveform" : "mic")
                        .font(.title3.weight(.regular))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.variableColor.iterative, isActive: micListening)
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
        appendReply(bestMatch(for: trimmed))
    }

    private func appendTurn(_ kind: ChatTurn.Kind) {
        messages.append(ChatTurn(kind: kind))
    }

    // How long the blurred-paragraph skeleton holds before the real text lands.
    private func thinkingBeat() -> Double { Double.random(in: 5.1...7.8) }

    // Instant answers are the tell that the conversation is canned: park the text skeleton
    // for a beat, then swap it for the real reply in place. Every turn that renders text
    // goes through this.
    private func appendReply(_ kind: ChatTurn.Kind) {
        let thinking = ChatTurn(kind: .thinking)
        messages.append(thinking)
        resolveThinking(thinking.id, into: kind)
    }

    // Swap the parked skeleton for the real turn once the loading beat has played.
    private func resolveThinking(_ thinkingID: UUID, into kind: ChatTurn.Kind) {
        Task {
            try? await Task.sleep(for: .seconds(thinkingBeat()))
            guard let idx = messages.firstIndex(where: { $0.id == thinkingID }) else { return }
            withAnimation { messages[idx] = ChatTurn(kind: kind) }
        }
    }

    // MARK: Entrance choreography

    // Each piece of a composed turn gates itself with RevealAfter: invisible (layout space
    // already claimed, so the scrollTo(anchor: .top) pin holds still) until its scheduled
    // beat, then animated in. State-driven on purpose — child .transition modifiers do NOT
    // fire when the thing that got inserted is an ancestor turn, so delayed insertion
    // transitions silently no-op here.
    private var popSpring: Animation { .spring(response: 0.35, dampingFraction: 0.6) }

    // Order cards land 250 ms apart. Prose paces itself by word count — everything that
    // follows a StreamingText waits out its streamDuration, so the choreography stays glued
    // to the "spoken" text however long it is.
    private var orderStaggerStep: Double { 0.25 }

    // How long StreamingText takes to speak `text` — the scheduling clock for whatever
    // comes after it. Mean pace; the per-word jitter averages out across a sentence.
    private func streamDuration(_ text: String) -> Double {
        Double(text.split(separator: " ").count) * siriWordPace
    }
}

// MARK: - Loading theater (file-private)

// The silhouette of a paragraph being written: real glyphs blurred past legibility, with a
// band of light sweeping across the words until the real reply takes this turn's place.
// Two copies of the same text — a dim base and a bright one revealed only inside the moving
// band — so the sweep reads on any background (a white band over gray-on-white washed out).
// ponytail: TimelineView instead of onAppear + repeatForever — the phase comes from the
// clock, so a lazy-stack re-appear can't freeze the loop mid-sweep.
private struct ThinkingSkeletonView: View {
    // One believable line per row — separate Texts (not one wrapping paragraph) so every
    // row can run its own sweep. Blurred into a smudge, only the shape of text reads.
    private let lines = [
        "Looking through the ticket details and checking the best",
        "verified resale marketplaces for what the next step is,",
        "pulling together the current listings and prices there",
        "so everything is ready in a moment.",
    ]
    // One shared cycle, strict cascade: the top row's light launches first and crosses
    // fastest; each row below launches a beat later and crosses slower, so the sweep runs
    // top → bottom every cycle — 1st, 2nd, 3rd, 4th slowest — then repeats.
    private let cycle = 3.2
    // Row-to-row differences are barely-there fractions of a second: launches ~50ms apart,
    // crossings ~30ms apart — a slow, tight ripple, not a marching band.
    private let startLags: [Double] = [0, 0.015, 0.03, 0.045]
    private let crossDurations: [Double] = [0.35, 0.36, 0.37, 0.38]

    var body: some View {
        TimelineView(.animation) { timeline in
            let cyclePhase = (timeline.date.timeIntervalSinceReferenceDate / cycle)
                .truncatingRemainder(dividingBy: 1)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(lines.indices, id: \.self) { index in
                    let progress = min(max((cyclePhase - startLags[index]) / crossDurations[index], 0), 1)
                    shimmerLine(lines[index], phase: progress)
                }
            }
        }
    }

    private func shimmerLine(_ text: String, phase: Double) -> some View {
        ZStack(alignment: .leading) {
            lineText(text, Color(.systemGray4))
            lineText(text, Color(.systemGray))
                .mask {
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, .white, .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.4)
                            .offset(x: geo.size.width * (-0.4 + phase * 1.8))
                    }
                }
        }
    }

    private func lineText(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(color)
            .blur(radius: 4)
            .lineLimit(1)
    }
}

// One spinner-to-checkmark row per marketplace, completing ~1.2s apart; calls onDone half
// a beat after the last row so the orders-placed turn can take this turn's place.
private struct PlacingOrdersView: View {
    let onDone: () -> Void
    @State private var completed = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StreamingText(text: "Placing your orders…")
                .font(.body)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(placedOrders.enumerated()), id: \.offset) { index, order in
                    HStack(spacing: 10) {
                        ZStack {
                            if index < completed {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.body)
                                    .foregroundStyle(.green)
                                    .transition(.scale.combined(with: .opacity))
                            } else {
                                ProgressView().controlSize(.small)
                            }
                        }
                        .frame(width: 22, height: 22)
                        Text(order.platform)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(index < completed ? .primary : .secondary)
                    }
                }
            }
        }
        .task {
            for _ in placedOrders.indices {
                try? await Task.sleep(for: .seconds(2.3))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { completed += 1 }
            }
            try? await Task.sleep(for: .seconds(0.5))
            onDone()
        }
    }
}

// Holds content invisible — layout space already claimed — until `delay` seconds after its
// first appearance, then animates it in. This is the stagger workhorse: state-driven because
// child .transition modifiers don't fire when the inserted thing is an ancestor turn.
// A nil delay renders statically (the auth sheet's reuse of planStepView).
// ponytail: same replay guard as StreamingText — once revealed, lazy-stack re-appears skip
// the wait entirely.
private struct RevealAfter<Content: View>: View {
    let delay: Double?
    var rise: CGFloat = 10
    var scale: CGFloat = 1
    var blur: CGFloat = 0
    var animation: Animation = .spring(response: 0.4, dampingFraction: 0.85)
    @ViewBuilder let content: Content

    @State private var revealed = false

    private var shown: Bool { revealed || delay == nil }

    var body: some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown ? 0 : blur)
            .scaleEffect(shown ? 1 : scale)
            .offset(y: shown ? 0 : rise)
            .task {
                guard let delay, !revealed else { return }
                try? await Task.sleep(for: .seconds(delay))
                withAnimation(animation) { revealed = true }
            }
    }
}

// Skeleton-then-reveal for the seeded Wallet ticket card. That turn ships in seedMessages,
// so it's on screen at first render — insertion transitions can never fire — which is why
// this one runs on @State instead: ~0.8s of .redacted placeholder with one highlight sweep,
// then a crossfade to the real card. .disabled(true) keeps the Wallet deep link dead until
// it resolves.
// ponytail: `guard !resolved`, not a parent-owned flag — LazyVStack keeps this row's @State
// alive offscreen, but .task re-fires on every re-appear and would replay the shimmer.
private struct SkeletonRevealView<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var resolved = false
    @State private var shimmerX: CGFloat = -0.4

    var body: some View {
        // ZStack, not Group: both branches exist briefly during the crossfade, and inside the
        // turn's VStack a Group would stack them vertically for that frame.
        ZStack {
            if resolved {
                content
            } else {
                content
                    .disabled(true)
                    .redacted(reason: .placeholder)
                    .overlay { shimmer }
            }
        }
        .task {
            guard !resolved else { return }
            withAnimation(.linear(duration: 0.8)) { shimmerX = 1.05 }
            try? await Task.sleep(for: .seconds(0.8))
            withAnimation(.easeOut(duration: 0.3)) { resolved = true }
        }
    }

    // One left-to-right highlight pass, clipped to the card's corner radius.
    private var shimmer: some View {
        GeometryReader { geo in
            LinearGradient(colors: [.clear, .white.opacity(0.5), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.35)
                .offset(x: geo.size.width * shimmerX)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .allowsHitTesting(false)
    }
}

// MARK: - Token streaming (file-private)

// Mean seconds per word for Siri prose; StreamingText jitters ±30% around it so the
// cadence reads as generation, not a metronome. streamDuration uses the same number to
// schedule whatever follows the text.
private let siriWordPace = 0.101

// Word-by-word reveal for canned Siri text — the LLM-token-streaming look. The full string
// sits invisible underneath so the row claims its final height up front: no reflow while
// words land, and the scrollTo(anchor: .top) pin holds still.
// ponytail: same replay guard idea as SkeletonRevealView — .task refires on every
// lazy-stack re-appear, so a non-zero `shown` snaps straight to the end.
private struct StreamingText: View {
    let text: String
    var startDelay: Double = 0

    @State private var shown = 0

    private var words: [Substring] { text.split(separator: " ") }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(text).opacity(0)
            Text(words.prefix(shown).joined(separator: " "))
        }
        .task {
            guard shown == 0 else { shown = words.count; return }
            try? await Task.sleep(for: .seconds(startDelay))
            for index in words.indices {
                if Task.isCancelled { break }
                shown = index + 1
                try? await Task.sleep(for: .seconds(siriWordPace * Double.random(in: 0.7...1.3)))
            }
            shown = words.count
        }
    }
}

// ponytail: view-side accessor so streamDuration can price a block without SiriChatContent
// growing animation concerns.
private extension ArticleBlock {
    var text: String {
        switch self {
        case .paragraph(let text), .bullet(let text): return text
        }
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

