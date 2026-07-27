import SwiftUI

extension Notification.Name {
    static let showSiri = Notification.Name("ShowSiri")
}

@main
struct WalletDemoApp: App {
    enum Screen { case messages, siri }

    // `-FlowStep siri` jumps straight to the Siri chat mock (for screenshots);
    // default is the Messages thread.
    @State private var screen: Screen =
        UserDefaults.standard.string(forKey: "FlowStep") == "siri" ? .siri : .messages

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
                    })
                }
            }
            .transition(.opacity)
            .onReceive(NotificationCenter.default.publisher(for: .showSiri)) { _ in
                withAnimation(.easeInOut(duration: 0.35)) { screen = .siri }
            }
        }
    }
}
