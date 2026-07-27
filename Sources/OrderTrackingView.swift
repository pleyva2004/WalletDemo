import SwiftUI

/// Order-tracking screen bound to the C1 state machine. Observes an `OrderTracker`
/// that polls every 2s; the stepper highlights the current server-owned state.
struct OrderTrackingView: View {
    @StateObject private var tracker: OrderTracker
    private let onBack: () -> Void

    init(tracker: OrderTracker, onBack: @escaping () -> Void) {
        _tracker = StateObject(wrappedValue: tracker)
        self.onBack = onBack
    }

    // Server-visible C1 progression (app-local transferPending is folded in).
    private let steps: [(state: ResaleState, label: String)] = [
        (.listed, "Listed for resale"),
        (.buyerCommitted, "Buyer committed"),
        (.transferred, "Transferred"),
        (.settled, "Settled"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    statusCard
                    stepper
                    if let err = tracker.errorMessage { errorRow(err) }
                }
                .padding(20)
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .onAppear { tracker.start() }
        .onDisappear { tracker.stop() }
    }

    private var header: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.backward")
                    .font(.body.weight(.semibold)).foregroundStyle(.blue)
                    .frame(width: 38, height: 38).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular, in: Circle())
            Spacer()
            Text("Order").font(.headline)
            Spacer()
            Color.clear.frame(width: 38, height: 38)
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(currentLabel).font(.title2.weight(.bold))
            if let o = tracker.order {
                Text("\(o.platform.capitalized) • \(o.price.formatted(.currency(code: "USD")))")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("Order \(o.orderId)").font(.caption).foregroundStyle(.tertiary)
            } else {
                Text("Contacting marketplace…").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemBackground)))
    }

    private var stepper: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(steps.indices, id: \.self) { i in
                let step = steps[i]
                HStack(spacing: 12) {
                    Circle()
                        .fill(isReached(step.state) ? Color.green : Color(.systemGray4))
                        .frame(width: 12, height: 12)
                    Text(step.label)
                        .font(.body.weight(isCurrent(step.state) ? .semibold : .regular))
                        .foregroundStyle(isReached(step.state) ? .primary : .secondary)
                    Spacer()
                    if isCurrent(step.state) {
                        Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.blue)
                    }
                }
            }
        }
    }

    private func errorRow(_ err: String) -> some View {
        Text(err).font(.caption).foregroundStyle(.red).lineLimit(2)
    }

    // MARK: - C1 helpers

    private var currentLabel: String {
        switch tracker.order?.state {
        case .listed: return "Listed for resale"
        case .buyerCommitted: return "Buyer committed"
        case .transferPending: return "Transfer pending"
        case .transferred: return "Transferred"
        case .settled: return "Settled"
        default: return "Preparing…"
        }
    }

    private func rank(_ state: ResaleState) -> Int {
        ResaleState.allCases.firstIndex(of: state) ?? 0
    }
    private func isReached(_ s: ResaleState) -> Bool {
        guard let current = tracker.order?.state else { return false }
        return rank(current) >= rank(s)
    }
    private func isCurrent(_ s: ResaleState) -> Bool {
        tracker.order?.state == s
    }
}
