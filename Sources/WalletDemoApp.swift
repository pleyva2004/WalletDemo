import SwiftUI

extension Notification.Name {
    static let showSiri = Notification.Name("ShowSiri")
}

@main
struct WalletDemoApp: App {
    enum Screen { case messages, siri, tracking, transfer }

    // `-FlowStep siri` jumps straight to the Siri chat mock (for screenshots);
    // default is the Messages thread.
    @State private var screen: Screen =
        UserDefaults.standard.string(forKey: "FlowStep") == "siri" ? .siri : .messages

    // Canonical demo order; updated with the POST /listings response when a listing is created.
    @State private var trackedOrderId = "ord_demo_001"

    var body: some Scene {
        WindowGroup {
            Group {
                switch screen {
                case .messages:
                    MessagesThreadView {
                        withAnimation(.easeInOut(duration: 0.35)) { screen = .siri }
                    }
                case .siri:
                    SiriChatView(onBack: {
                        withAnimation(.easeInOut(duration: 0.35)) { screen = .messages }
                    }, onListForResale: { plan in
                        // C4 handoff → create listing → swap Wallet owned→listed (swap point 1).
                        Task { @MainActor in
                            if let orderId = await ListingService.createAndSwap(
                                plan: plan, ticketId: DemoFixtures.shared.ticket.ticketId) {
                                trackedOrderId = orderId
                            }
                            withAnimation(.easeInOut(duration: 0.35)) { screen = .tracking }
                        }
                    })
                case .tracking:
                    OrderTrackingView(
                        tracker: OrderTracker(orderId: trackedOrderId),
                        onBack: { withAnimation(.easeInOut(duration: 0.35)) { screen = .siri } }
                    )
                case .transfer:
                    TransferView(
                        orderId: trackedOrderId,
                        onSendUpdate: { AppComposeRouter.presentUpdate() },
                        onDone: { withAnimation(.easeInOut(duration: 0.35)) { screen = .tracking } }
                    )
                }
            }
            .transition(.opacity)
            .onReceive(NotificationCenter.default.publisher(for: .showSiri)) { _ in
                withAnimation(.easeInOut(duration: 0.35)) { screen = .siri }
            }
            .onReceive(NotificationCenter.default.publisher(for: .presentUpdateCompose)) { _ in
                AppComposeRouter.presentUpdate()   // SendUpdateIntent → same compose path
            }
            .onOpenURL { url in handleDeepLink(url) }
            #if DEBUG
            .overlay(alignment: .top) { DemoEventBanner() }
            .overlay(alignment: .bottom) { debugBar }
            #endif
        }
    }

    // C6 deep link: resaledemo://order/{id}/transfer → transfer screen if state ≥ buyerCommitted, else tracking.
    private func handleDeepLink(_ url: URL) {
        guard let id = DeepLinkRouter.orderId(from: url) else { return }
        Task { @MainActor in
            let order = try? await UCPClient().getOrder(id)   // best-effort state for the precondition
            switch DeepLinkRouter.route(for: url, orderState: { _ in order?.state }) {
            case .transfer(let orderId):
                trackedOrderId = orderId
                withAnimation(.easeInOut(duration: 0.35)) { screen = .transfer }
            case .tracking(let orderId):
                trackedOrderId = orderId
                withAnimation(.easeInOut(duration: 0.35)) { screen = .tracking }
            case .ignore:
                break
            }
        }
    }

    #if DEBUG
    // Debug-build-only demo controls (reset to step 0; push-flake-insurance transfer trigger).
    @ViewBuilder private var debugBar: some View {
        HStack(spacing: 10) {
            Button("Reset") {
                DebugActions.resetDemo()
                withAnimation(.easeInOut(duration: 0.35)) { screen = .messages }
            }
            Button("Trigger transfer") { handleDeepLink(DebugActions.transferDeepLink) }
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.bottom, 4)
    }
    #endif
}
