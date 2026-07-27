import SwiftUI

/// Renders the planner's `SellPlan` (C4) — streaming progressively during generation,
/// then the final plan. The same card serves a live generation and the canned fallback;
/// the availability gate is invisible here.
struct PlanCardView: View {
    @ObservedObject var planner: PlannerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemBackground)))
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").foregroundStyle(.tint)
            Text("Resale plan").font(.headline)
            if planner.phase == .generating { ProgressView().controlSize(.small) }
            Spacer()
            if planner.usedFallback {
                Text("offline suggestion")
                    .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Color(.systemGray5)))
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let plan = planner.plan {
            finalPlan(plan)
        } else if let partial = planner.partial {
            streaming(partial)
        } else {
            HStack(spacing: 8) { ProgressView(); Text("Generating your plan…").foregroundStyle(.secondary) }
                .padding(.vertical, 6)
        }
    }

    // Progressive render from the partially-generated snapshot.
    @ViewBuilder
    private func streaming(_ p: SellPlan.PartiallyGenerated) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let low = p.priceLow, let high = p.priceHigh {
                Text(priceRange(low, high)).font(.title3.weight(.bold))
            }
            if let names = p.platforms?.compactMap(\.name), !names.isEmpty {
                Text("Platforms: " + names.map { $0.capitalized }.joined(separator: ", "))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if let rationale = p.rationale, !rationale.isEmpty {
                Text(rationale).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func finalPlan(_ plan: SellPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(priceRange(plan.priceLow, plan.priceHigh)).font(.title2.weight(.bold))
            ForEach(Array(plan.platforms.enumerated()), id: \.offset) { index, pick in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(index + 1).").foregroundStyle(.secondary).font(.subheadline.monospacedDigit())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pick.name.capitalized).font(.subheadline.weight(.semibold))
                        Text(pick.reason).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Text(plan.rationale).font(.callout).foregroundStyle(.secondary)
            Text("“\(plan.listingCopy)”").font(.callout).italic()
        }
    }

    private func priceRange(_ low: Double, _ high: Double) -> String {
        "\(low.formatted(.currency(code: "USD")))–\(high.formatted(.currency(code: "USD")))"
    }
}
