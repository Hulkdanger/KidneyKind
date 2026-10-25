import SwiftUI

// MARK: - Backgrounds

/// Paper background with two faint colour washes. Base of every screen.
struct ScreenBackground: View {
    var body: some View {
        ZStack {
            Theme.paper
            RadialGradient(colors: [Theme.brandSoft.opacity(0.9), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 460)
            RadialGradient(colors: [Nutrient.sodium.tint, .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

extension View {
    func screenBackground() -> some View { background(ScreenBackground()) }

    /// White card with a soft shadow.
    func card(padding: CGFloat = Theme.spacing) -> some View {
        self.padding(padding)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .shadow(color: Theme.ink.opacity(0.06), radius: 14, y: 6)
    }

    func shimmer(_ active: Bool = true) -> some View { modifier(ShimmerModifier(active: active)) }

    /// Shows `AppState.toast` at the top of the screen. Attach once per tab root.
    func toastOverlay() -> some View { modifier(ToastOverlay()) }
}

// MARK: - Chips & pills

struct Chip: View {
    var text: String
    var color: Color = Theme.brand
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage).font(.caption2.weight(.bold))
            }
            Text(text)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.13), in: Capsule())
    }
}

/// Amount chip for one nutrient. Pass the already-formatted amount (`state.formatted(...)`).
struct NutrientChip: View {
    var nutrient: Nutrient
    var text: String

    var body: some View {
        Chip(text: text, color: nutrient.color, systemImage: nutrient.symbol)
    }
}

struct StatusPill: View {
    var text: String
    var color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.12), in: Capsule())
    }
}

// MARK: - Buttons

struct PrimaryButton: View {
    var title: String
    var systemImage: String? = nil
    var isLoading = false
    var isEnabled = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(.white)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(.white)
            .background(isEnabled ? Theme.brand : Theme.inkMuted,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!isEnabled || isLoading)
    }
}

/// Scales down slightly while pressed.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Text blocks

struct SectionHeader: View {
    var title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Theme.display(22)).foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One of the kidney mascots. Decorative only.
struct Kidney: View {
    enum Kind: String { case pink = "KidneyPink", red = "KidneyRed" }
    var kind: Kind
    var height: CGFloat
    var tilt: Double = 0

    var body: some View {
        Image(kind.rawValue)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .rotationEffect(.degrees(tilt))
            .accessibilityHidden(true)
    }
}

struct EmptyState: View {
    var kidney: Kidney.Kind = .pink
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            Kidney(kind: kidney, height: 96, tilt: kidney == .pink ? -6 : 6)
                .padding(.bottom, 4)
            Text(title).font(Theme.display(20)).foregroundStyle(Theme.ink)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

// MARK: - Shimmer

struct ShimmerModifier: ViewModifier {
    var active: Bool
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content.overlay {
            if active {
                GeometryReader { geo in
                    LinearGradient(colors: [.clear, .white.opacity(0.75), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 0.7)
                        .offset(x: -geo.size.width * 0.7 + phase * geo.size.width * 1.7)
                }
                .mask(content)
                .allowsHitTesting(false)
                .onAppear {
                    withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                        phase = 1
                    }
                }
            }
        }
    }
}

// MARK: - Toast

struct ToastOverlay: ViewModifier {
    @Environment(AppState.self) private var state

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let message = state.toast {
                Text(message)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.ink.opacity(0.92), in: Capsule())
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: message) {
                        try? await Task.sleep(for: .seconds(3.5))
                        if state.toast == message { state.toast = nil }
                    }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: state.toast)
    }
}
