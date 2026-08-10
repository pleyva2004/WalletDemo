import SwiftUI

// MARK: - Glassmorphic card

// A reusable "glassmorphism" container: a frosted translucent blur behind the content,
// a hairline light rim, and a soft drop shadow for depth. This is the CSS-style
// frosted-card look — deliberately distinct from the app's native Liquid Glass
// (.glassEffect), so the two can be compared side by side.
//
// ponytail: nothing in the demo flow uses this — the shipped screens all went with
// .glassEffect. Kept as the side-by-side reference; out of scope, don't wire it up.
struct GlassmorphicCard<Content: View>: View {
    var cornerRadius: CGFloat = 26
    private let content: Content

    init(cornerRadius: CGFloat = 26, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        content
            .background(.ultraThinMaterial, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 1)) // rim-light
            .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }
}
