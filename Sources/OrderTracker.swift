import Foundation
import Combine

/// Polls a single order every `interval` and reconciles to server state (C1:
/// "server state wins" on every poll). Terminal at `settled`.
///
/// `pause()`/`resume()` gate the loop so an in-flight transfer's app-local
/// `transferPending` isn't clobbered back to the server's `buyerCommitted` (P5).
@MainActor
final class OrderTracker: ObservableObject {
    @Published private(set) var order: OrderObject?
    @Published private(set) var errorMessage: String?
    @Published private(set) var isPaused = false

    private let client: UCPClient
    private let orderId: String
    private let interval: UInt64
    private var pollTask: Task<Void, Never>?

    init(client: UCPClient = UCPClient(), orderId: String, intervalNanos: UInt64 = 2_000_000_000) {
        self.client = client
        self.orderId = orderId
        self.interval = intervalNanos
    }

    var state: ResaleState? { order?.state }

    /// One reconcile tick. No-op while paused (protects app-local transfer state).
    func refreshOnce() async {
        guard !isPaused else { return }
        do {
            order = try await client.getOrder(orderId)   // server wins (C1 reconcile)
            errorMessage = nil
        } catch {
            errorMessage = String(describing: error)
        }
    }

    func start() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refreshOnce()
                if self.order?.state == .settled { break }
                try? await Task.sleep(nanoseconds: self.interval)
            }
        }
    }

    func pause() { isPaused = true }
    func resume() { isPaused = false }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    deinit { pollTask?.cancel() }
}
