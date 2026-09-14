import SwiftUI

/// One nutrient as a circular gauge card. Fills from zero on first appear.
struct RingGauge: View {
    @Environment(AppState.self) private var state
    var nutrient: Nutrient

    @State private var shown: Double = 0

    private let ring: CGFloat = 86
    private let stroke: CGFloat = 9

    private var total: Int { state.todayTotals[nutrient] }
    private var fraction: Double { state.progress(for: nutrient) }
    private var isOver: Bool { fraction > 1 }

    private var arcColor: Color {
        if isOver { return Theme.danger }
        if fraction >= 0.85 { return Theme.warning }
        return nutrient.color
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                Image(systemName: nutrient.symbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(nutrient.color)
                Spacer(minLength: 0)
                if isOver {
                    Text("over")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.danger)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.danger.opacity(0.12), in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }
            }

            ZStack {
                Circle().stroke(nutrient.tint, lineWidth: stroke)
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(arcColor, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(state.displayValue(total, nutrient).formatted())
                        .font(Theme.numeral(22))
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .accessibilityIdentifier("dashboard.total.\(nutrient.rawValue)")
                    Text(state.unitLabel(nutrient))
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
                .padding(.horizontal, stroke + 4)
            }
            .frame(width: ring, height: ring)

            VStack(spacing: 1) {
                Text(nutrient.label)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("of \(state.formatted(state.limit(for: nutrient), nutrient))")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .card()
        .animation(Theme.gaugeSpring, value: shown)
        .animation(Theme.gaugeSpring, value: total)
        .animation(Theme.spring, value: isOver)
        .onAppear { shown = min(fraction, 1) }
        .onChange(of: fraction) { _, new in shown = min(new, 1) }
    }
}
