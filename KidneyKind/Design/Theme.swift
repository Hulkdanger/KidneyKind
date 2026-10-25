import SwiftUI

/// Design tokens. Direction: "refined clinical journal" — light kidney-red paper, warm rose ink,
/// one accent per nutrient. New York serif for display, SF Rounded digits for live numbers.
enum Theme {
    // Surfaces
    static let paper = Color(hex: 0xF5D9D5)
    static let paperDeep = Color(hex: 0xEDC5C0)
    static let card = Color(hex: 0xFFF9F8)
    static let hairline = Color(hex: 0xE4BBB6)

    // Ink
    static let ink = Color(hex: 0x3B1E20)
    static let inkSoft = Color(hex: 0x6B4A4C)
    static let inkMuted = Color(hex: 0x977779)

    // Brand
    static let brand = Color(hex: 0xC9474B)
    static let brandDeep = Color(hex: 0x9B3336)
    static let brandSoft = Color(hex: 0xF3C5C1)

    // Semantic
    static let success = Color(hex: 0x2F8F5B)
    static let warning = Color(hex: 0xD98E1F)
    static let danger = Color(hex: 0x9E1B2A)

    // Type
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
    static func numeral(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
    static let screenTitle = display(30)
    static let cardTitle = Font.system(.headline, weight: .semibold)
    static let body = Font.system(.body)
    static let caption = Font.system(.caption, weight: .medium)

    // Layout
    static let spacing: CGFloat = 16
    static let radius: CGFloat = 22
    static let radiusSmall: CGFloat = 12
    static let screenPadding: CGFloat = 20

    // Motion
    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.8)
    static let gaugeSpring = Animation.spring(response: 0.9, dampingFraction: 0.85)
}

extension Nutrient {
    var color: Color {
        switch self {
        case .fluid: Color(hex: 0xE2607A)
        case .sodium: Color(hex: 0xE0674B)
        case .potassium: Color(hex: 0x5E8C3A)
        case .phosphorus: Color(hex: 0x7B5EA7)
        case .caffeine: Color(hex: 0x9A6B2F)
        }
    }

    /// Soft background tint for chips and gauge tracks.
    var tint: Color { color.opacity(0.14) }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
