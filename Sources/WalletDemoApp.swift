import SwiftUI

@main
struct WalletDemoApp: App {
    enum Screen { case messages, siri, siriHome }

    // `-FlowStep siri`/`siriHome` jumps straight to a mock screen (for screenshots);
    // default is the Messages thread.
    @State private var screen: Screen = {
        switch UserDefaults.standard.string(forKey: "FlowStep") {
        case "siri": return .siri
        case "siriHome", "home": return .siriHome
        default: return .messages
        }
    }()

    // Compose on the Siri home opens an empty chat; cards/Messages resume the seeded thread.
    // ponytail: the empty chat has no ticket-found turn, so it can still be talked into a
    // resale plan out of nowhere. Out of scope — it exists to screenshot the blank state.
    @State private var siriFresh = false

    var body: some Scene {
        WindowGroup {
            Group {
                switch screen {
                case .messages:
                    MessagesThreadView {
                        siriFresh = false
                        withAnimation(.easeInOut(duration: 0.35)) { screen = .siri }
                    }
                case .siriHome:
                    SiriHomeView(onOpenChat: {
                        siriFresh = false
                        withAnimation(.easeInOut(duration: 0.35)) { screen = .siri }
                    }, onNewChat: {
                        siriFresh = true
                        withAnimation(.easeInOut(duration: 0.35)) { screen = .siri }
                    }, onBackToMessages: {
                        withAnimation(.easeInOut(duration: 0.35)) { screen = .messages }
                    })
                case .siri:
                    SiriChatView(fresh: siriFresh, onBack: {
                        withAnimation(.easeInOut(duration: 0.35)) { screen = .siriHome }
                    }, onBackToMessages: {
                        withAnimation(.easeInOut(duration: 0.35)) { screen = .messages }
                    })
                }
            }
            .transition(.opacity)
            
        }
    }
}
