import SwiftUI

extension Notification.Name {
    static let showSiri = Notification.Name("ShowSiri")
}

@main
struct WalletDemoApp: App {
    enum Screen { case messages, siri, tracking }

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
                        // C4 handoff: the generated (or fallback) SellPlan is the only surface into P2.
                        Task { @MainActor in
                            let req = ListingRequest.from(plan: plan,
                                                          ticketId: DemoFixtures.shared.ticket.ticketId)
                            if let resp = try? await UCPClient().createListing(req) {
                                trackedOrderId = resp.orderId
                            }
                            withAnimation(.easeInOut(duration: 0.35)) { screen = .tracking }
                        }
                    })
                case .tracking:
                    OrderTrackingView(
                        tracker: OrderTracker(orderId: trackedOrderId),
                        onBack: { withAnimation(.easeInOut(duration: 0.35)) { screen = .siri } }
                    )
                }
            }
            .transition(.opacity)
            .onReceive(NotificationCenter.default.publisher(for: .showSiri)) { _ in
                withAnimation(.easeInOut(duration: 0.35)) { screen = .siri }
            }
        }
    }
}
