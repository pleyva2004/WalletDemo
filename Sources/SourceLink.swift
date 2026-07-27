import SwiftUI

// MARK: - Source link

// One deep-link source, self-contained: a favicon + domain (quiet, gray, small) over
// a bold white title (loud, large), on a shared leading rail — favicon and title align
// while the domain is inset by the favicon's width. Tapping anywhere on the row opens
// the source URL. SourcesSheet hosts a stack of these.
struct SourceLink: View {
    let url: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if let dest = URL(string: "https://\(url)") { openURL(dest) }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    favicon
                    Text(domain).font(.caption).foregroundStyle(.white)
                }
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true) // wrap freely, never truncate
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.black, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // ponytail: real favicon via DuckDuckGo's icon service so color lives only in the
    // favicon (per the reference); gray globe while loading or on failure.
    private var favicon: some View {
        AsyncImage(url: URL(string: "https://icons.duckduckgo.com/ip3/\(domain).ico")) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: "globe").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(width: 16, height: 16)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private var domain: String {
        url.split(separator: "/").first.map(String.init) ?? url
    }

    // ponytail: small editorial-title map for the known fifa sources; fall back to a
    // prettified last path component for anything else.
    private var title: String {
        if let t = sourceTitles[url] { return t }
        let last = url.split(separator: "/").last.map(String.init) ?? url
        return last.replacingOccurrences(of: "-", with: " ").capitalized
    }
}

private let sourceTitles: [String: String] = [
    "fifa.com/tickets/resale": "FIFA Resale Marketplace",
    "fifa.com/tickets/faq": "Tickets — Frequently Asked Questions",
    "fifa.com/support": "FIFA Support Center",
    "fifa.com/marketplace/terms": "Resale Marketplace Terms",
    "fifa.com/refunds": "Refund Policy",
    "fifa.com": "FIFA Official Site",
]
