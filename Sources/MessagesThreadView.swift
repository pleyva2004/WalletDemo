import SwiftUI

// MARK: - Mock iMessage thread for the World Cup ticket
//
// A scripted conversation in which the user shares the match ticket. Styled like iMessage
// (gray received bubbles, blue sent bubbles, tails, header, input bar). The Siri-glow
// received bubble surfaces an "Ask Siri" action that opens the mock Siri chat screen.

struct MessagesThreadView: View {
    private let onAskSiri: () -> Void

    init(onAskSiri: @escaping () -> Void = {}) {
        self.onAskSiri = onAskSiri
    }

    var body: some View {
        VStack(spacing: 0) {
            ContactHeader(name: "Sam Rivera", initials: "SR")
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    Text("iMessage • Yesterday 8:42 PM")
                        .font(.caption2).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)

                    ForEach(script) { msg in
                        switch msg.kind {
                        case .received:
                            if msg.siri {
                                SiriActionBubble(text: msg.text, tail: msg.tail, onAskSiri: onAskSiri)
                            } else {
                                BubbleRow(isSent: false, tail: msg.tail) { TextBubble(text: msg.text, isSent: false, tail: msg.tail) }
                            }
                        case .sent:
                            BubbleRow(isSent: true, tail: msg.tail) { TextBubble(text: msg.text, isSent: true, tail: msg.tail) }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            InputBar()
        }
    }

    // The scripted thread. `tail` marks the last bubble of each consecutive run.
    private var script: [Message] {
        [
            .init(.received, "Hey… I'm so sorry but I can't make the match tomorrow 😞", tail: true),
            .init(.sent, "wait, are you sure?", tail: true),
            .init(.received, "Unfortunately yes — you should try reselling it.", tail: true, siri: true),
        ]
    }
}

// MARK: - Message model

private struct Message: Identifiable {
    enum Kind { case received, sent }
    let id = UUID()
    let kind: Kind
    let text: String
    let tail: Bool
    let siri: Bool   // Siri-surfaced: glow the bubble + show the "Ask Siri" action
    init(_ kind: Kind, _ text: String = "", tail: Bool = false, siri: Bool = false) {
        self.kind = kind; self.text = text; self.tail = tail; self.siri = siri
    }
}

// MARK: - Bubble layout

private struct BubbleRow<Content: View>: View {
    let isSent: Bool
    let tail: Bool
    @ViewBuilder var content: Content

    var body: some View {
        HStack {
            if isSent { Spacer(minLength: 60) }
            content
            if !isSent { Spacer(minLength: 60) }
        }
        .padding(isSent ? .trailing : .leading, tail ? 18 : 28)
        .padding(isSent ? .leading : .trailing, 28)
        .padding(.vertical, 1)
    }
}

private struct TextBubble: View {
    let text: String
    let isSent: Bool
    var tail: Bool = false

    var body: some View {
        Text(text)
            .font(.body)
            .foregroundStyle(isSent ? .white : Color(.label))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(BubbleBackground(isSent: isSent, tail: tail,
                                         color: isSent ? Color(red: 0.04, green: 0.52, blue: 1.0) : Color(.systemGray5)))
    }
}

// iMessage bubble background: a rounded rect plus a bottom-corner tail built from a colored
// nub carved by a background-colored circle — no thin-sliver path artifacts (the old leak).
private struct BubbleBackground: View {
    let isSent: Bool
    let tail: Bool
    let color: Color

    var body: some View {
        ZStack(alignment: isSent ? .bottomTrailing : .bottomLeading) {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(color)
            if tail {
                Circle().fill(color)
                    .frame(width: 16, height: 16)
                    .offset(x: isSent ? 6 : -6, y: 1)
                Circle().fill(Color(.systemBackground))
                    .frame(width: 18, height: 18)
                    .offset(x: isSent ? 13 : -13, y: 5)
            }
        }
    }
}

// A Siri-surfaced received bubble: rainbow glow + a contextual "Ask Siri" action,
// and Siri speaks the actionable phrase aloud when it appears.
private struct SiriActionBubble: View {
    let text: String
    let tail: Bool
    let onAskSiri: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            BubbleRow(isSent: false, tail: tail) {
                TextBubble(text: text, isSent: false, tail: tail)
            }
            Button(action: onAskSiri) {
                HStack(spacing: 6) {
                    // ponytail: UIImage(named:) — loose PNG in Resources/, not an asset catalog.
                    Image(uiImage: UIImage(named: "SiriIcon") ?? UIImage())
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 18, height: UIFont.preferredFont(forTextStyle: .footnote).lineHeight)
                    Text("Ask Siri for Help")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(.systemGray5)))
            }
            .buttonStyle(.plain)
            .padding(.leading, 24)
        }
        .onAppear { SiriVoice.shared.speak("try reselling it") }
    }
}

// MARK: - Chrome: contact header + input bar

private struct ContactHeader: View {
    let name: String
    let initials: String

    var body: some View {
        ZStack {
            VStack(spacing: 4) {
                Circle().fill(Color(.systemGray3))
                    .frame(width: 44, height: 44)
                    .overlay(Text(initials).font(.headline).foregroundStyle(.white))
                HStack(spacing: 3) {
                    Text(name).font(.caption.weight(.semibold))
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(.secondary)
            }
            HStack {
                glassCircleButton("chevron.backward")
                Spacer()
                glassCircleButton("video")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    // Liquid Glass circular control (iOS 26), matching Messages' floating back / FaceTime buttons.
    private func glassCircleButton(_ symbol: String) -> some View {
        Button {} label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.blue)
                .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular, in: Circle())
    }
}

private struct InputBar: View {
    var body: some View {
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
                Text("iMessage").foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "waveform").foregroundStyle(.secondary)
            }
            .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10)
            .glassEffect(.regular, in: Capsule())
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }
}
