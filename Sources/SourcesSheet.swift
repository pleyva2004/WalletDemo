import SwiftUI

// MARK: - Sources bottom sheet

// Hosts an answer's source links in one place, styled like Siri's Sources card: the
// content floats on a Liquid Glass card (the app blurs through the transparent margins
// around it), with a centered title beside a translucent close button, then a stack of
// SourceLink rows. Grouping is pure whitespace + a three-axis type hierarchy (size,
// weight, color); the only color on the card lives in the favicons. The X, a grabber
// swipe, or a tap outside dismisses it.
//
// ponytail: superseded — iOS 26 partial sheets float, so SiriChatView draws its own
// bottom-pinned panel around SourcesSheetGlass instead. This .sheet version is unused;
// out of scope for the demo, kept only as the floating-card variant.
struct SourcesSheet: View {
    let urls: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView {
                // Tight gap inside a row, generous gap between rows: proximity alone
                // tells you where one source ends and the next begins — no dividers.
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(urls, id: \.self) { SourceLink(url: $0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Liquid Glass card — same idiom as the app's buttons/pills, scaled to a card.
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .presentationBackground(.clear) // let the glass sample the app behind it
        .environment(\.colorScheme, .dark)
    }

    // Centered nav-style title with a trailing, translucent circular dismiss button.
    private var header: some View {
        ZStack {
            Text("Sources").font(.headline)
            HStack {
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(.ultraThinMaterial))
                        .frame(width: 44, height: 44) // 44pt hit target around a 30pt circle
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }
}
