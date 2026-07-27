import Foundation
import Combine

/// Polls a single order every `interval` and reconciles to server state (C1:
/// "server state wins" on every poll). Terminal at `settled`. `interval` is 2s in
/// production and can be shrunk in tests. Not tied to any screen.
@MainActor
final class OrderTracker: ObservableObject {
    @Published private(set) var order: OrderObject?
    @Published private(set) var errorMessage: String?

    private let client: UCPClient
    private let orderId: String
    private let interval: UInt64          // nanoseconds
    private var pollTask: Task<Void, Never>?

    init(client: UCPClient = UCPClient(), orderId: String, intervalNanos: UInt64 = 2_000_000_000) {
        self.client = client
        self.orderId = orderId
        self.interval = intervalNanos
    }

    var state: ResaleState? { order?.state }

    func start() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let latest = try await self.client.getOrder(self.orderId)
                    self.order = latest            // server wins (C1 reconcile)
                    self.errorMessage = nil
                    if latest.state == .settled { break }
                } catch {
                    self.errorMessage = String(describing: error)
                }
                try? await Task.sleep(nanoseconds: self.interval)
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    deinit { pollTask?.cancel() }
}
