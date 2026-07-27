import SwiftUI

/// Transfer commit screen: order summary → Face ID → transfer. Reached via the C6
/// deep link. Owns a tracker so the order stays fresh; the model pauses it mid-commit.
struct TransferView: View {
    @StateObject private var tracker: OrderTracker
    @StateObject private var model: TransferModel
    private let onSendUpdate: () -> Void
    private let onDone: () -> Void

    init(orderId: String,
         gate: BiometricGate = LABiometricGate(),
         client: UCPClient = UCPClient(),
         onSendUpdate: @escaping () -> Void = {},
         onDone: @escaping () -> Void) {
        let t = OrderTracker(client: client, orderId: orderId)
        _tracker = StateObject(wrappedValue: t)
        _model = StateObject(wrappedValue: TransferModel(orderId: orderId, gate: gate, client: client, tracker: t))
        self.onSendUpdate = onSendUpdate
        self.onDone = onDone
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    summary
                    phaseView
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
            Button(action: onDone) {
                Image(systemName: "chevron.backward").font(.body.weight(.semibold)).foregroundStyle(.blue)
                    .frame(width: 38, height: 38).contentShape(Circle())
            }
            .buttonStyle(.plain).glassEffect(.regular, in: Circle())
            Spacer()
            Text("Authorize transfer").font(.headline)
            Spacer()
            Color.clear.frame(width: 38, height: 38)
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
    }

    private var summary: some View {
        let ticket = DemoFixtures.shared.ticket
        return VStack(alignment: .leading, spacing: 6) {
            Text(ticket.eventName).font(.title3.weight(.bold))
            Text("\(ticket.venue) • \(ticket.seat)").font(.subheadline).foregroundStyle(.secondary)
            if let order = tracker.order {
                Text("\(order.platform.capitalized) • \(order.price.formatted(.currency(code: "USD")))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemBackground)))
    }

    @ViewBuilder
    private var phaseView: some View {
        switch model.phase {
        case .summary:
            authorizeButton
        case .authenticating:
            progress("Waiting for Face ID…")
        case .transferPending:
            progress("Transferring…")
        case .transferred:
            VStack(spacing: 12) {
                Label("Transferred", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(.green)
                Button(action: onSendUpdate) {
                    Label("Send update to \(DemoFixtures.shared.friend.name)", systemImage: "message.fill")
                }
                .buttonStyle(.borderedProminent)
                Button("Done", action: onDone).buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 10) {
                Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                authorizeButton
            }
        }
    }

    private var authorizeButton: some View {
        Button {
            Task { await model.authorize() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "faceid")
                Text("Authorize transfer with Face ID").fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14).foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.blue))
        }
        .buttonStyle(.plain)
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: 10) { ProgressView(); Text(text).foregroundStyle(.secondary) }
    }
}
