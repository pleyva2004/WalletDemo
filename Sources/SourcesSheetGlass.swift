import SwiftUI

// MARK: - Sources panel content

// The sources panel body: a centered "Sources" title + close button over a scrollable
// stack of SourceLink rows. Rendered inside SiriChatView's bottom-pinned container, which
// supplies the panel's glass background, geometry, and dismissal (via onClose).
struct SourcesSheetGlass: View {
    let urls: [String]
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(urls, id: \.self) { SourceLink(url: $0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    // Centered nav-style title with a trailing, translucent circular dismiss button.
    private var header: some View {
        ZStack {
            Text("Sources").font(.headline)
            HStack {
                Spacer()
                Button(action: onClose) {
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
