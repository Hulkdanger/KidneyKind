import SwiftUI

// MARK: - Wave

/// One sine wave filled down to the bottom of its rect. `phase` is the animatable drift.
struct Wave: Shape {
    var phase: Double
    /// How many full sine cycles fit across the width.
    var cycles: CGFloat
    var amplitude: CGFloat

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let baseline = rect.minY + amplitude
        func y(at x: CGFloat) -> CGFloat {
            let t = rect.width > 0 ? (x - rect.minX) / rect.width : 0
            return baseline + sin(t * .pi * 2 * cycles + phase) * amplitude
        }
        path.move(to: CGPoint(x: rect.minX, y: y(at: rect.minX)))
        var x = rect.minX
        while x < rect.maxX {
            path.addLine(to: CGPoint(x: x, y: y(at: x)))
            x += 4
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: y(at: rect.maxX)))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Hero

/// Today's fluid, over a liquid fill of two drifting waves.
struct FluidHero: View {
    @Environment(AppState.self) private var state

    @State private var filled = false

    private let height: CGFloat = 206

    private var total: Int { state.todayTotals[.fluid] }
    private var fraction: Double { state.progress(for: .fluid) }
    private var isCeiling: Bool { state.isCeiling(.fluid) }

    /// Liquid never fully disappears — a sliver reads as "empty glass", not "broken card".
    /// Floor stays above the wave amplitude so the crest never inverts the path.
    private var liquidHeight: CGFloat {
        filled ? max(height * min(fraction, 1), 12) : 12
    }

    private var status: (text: String, color: Color) {
        if isCeiling {
            if fraction > 1 { return ("Over limit", Theme.danger) }
            if fraction >= 0.85 { return ("Near limit", Theme.warning) }
            return ("Under limit", Theme.success)
        }
        if fraction >= 1 { return ("Goal reached", Theme.success) }
        if fraction >= 0.5 { return ("On track", Theme.brand) }
        return ("Keep sipping", Theme.brand)
    }

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
            .fill(Theme.card)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) { liquid }
            .overlay(alignment: .top) { scrim }
            .overlay(alignment: .topLeading) { content }
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .shadow(color: Theme.ink.opacity(0.06), radius: 14, y: 6)
            .onAppear { filled = true }
    }

    /// Wave drift comes from a clock, not a state animation, so it never freezes after tab switches.
    private var liquid: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let phase = (t.truncatingRemainder(dividingBy: 4) / 4) * .pi * 2
            ZStack(alignment: .bottom) {
                Wave(phase: phase, cycles: 1.5, amplitude: 8)
                    .fill(Nutrient.fluid.color.opacity(0.22))
                Wave(phase: -phase + .pi / 3, cycles: 2.4, amplitude: 5)
                    .fill(Nutrient.fluid.color.opacity(0.42))
            }
        }
        .frame(height: liquidHeight)
        .animation(Theme.gaugeSpring, value: liquidHeight)
        .allowsHitTesting(false)
    }

    /// Keeps the copy readable once the liquid climbs past it.
    private var scrim: some View {
        LinearGradient(
            colors: [Theme.card.opacity(0.92), Theme.card.opacity(0.72), Theme.card.opacity(0)],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: height * 0.66)
        .allowsHitTesting(false)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: Nutrient.fluid.symbol)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Nutrient.fluid.color)
                Text("Fluid today")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 8)
                StatusPill(text: status.text, color: status.color)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(state.displayValue(total, .fluid).formatted())
                    .font(Theme.numeral(44))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("dashboard.total.fluid")
                Text(state.unitLabel(.fluid))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
            .animation(Theme.gaugeSpring, value: total)

            Text("of \(state.formatted(state.limit(for: .fluid), .fluid)) \(isCeiling ? "limit" : "goal")")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(20)
    }
}
