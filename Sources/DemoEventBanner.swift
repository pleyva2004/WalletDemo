#if DEBUG
import SwiftUI

/// Debug-only sink that surfaces seam "log-only" events — which have no visible effect on
/// the Simulator (unsigned passes, `canSendText()==false`) — as an on-screen banner.
/// The seams themselves are unchanged; this is just a new sink. Compiled out of release.
@MainActor
final class DemoEventBus: ObservableObject {
    static let shared = DemoEventBus()

    @Published private(set) var message: String?
    private var clearTask: Task<Void, Never>?

    func post(_ message: String) {
        self.message = message
        clearTask?.cancel()
        clearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            self?.message = nil
        }
    }

    func passSwap(_ variant: PassVariant) { post(DemoEventText.passSwap(variant)) }
    func composeWouldSend(to friendName: String) { post(DemoEventText.composeWouldSend(to: friendName)) }

    func clear() { clearTask?.cancel(); message = nil }
}

/// Banner copy (pure — unit-tested).
enum DemoEventText {
    static func passSwap(_ variant: PassVariant) -> String { "Wallet: swap → \(variant.rawValue)" }
    static func composeWouldSend(to friendName: String) -> String { "Messages: would compose to \(friendName)" }
}

struct DemoEventBanner: View {
    @ObservedObject private var bus = DemoEventBus.shared

    var body: some View {
        if let message = bus.message {
            Text(message)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Capsule().fill(.black.opacity(0.82)))
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
#endif
