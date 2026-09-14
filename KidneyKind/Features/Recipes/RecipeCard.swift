import SwiftUI

// MARK: - Palette

/// Three soft header washes. Chosen by card position (r1/r2/r3) so a recipe keeps its colour once saved.
struct RecipePalette {
    let start: Color
    let end: Color
    let accent: Color

    static let all: [RecipePalette] = [
        RecipePalette(start: Theme.brand.opacity(0.24), end: Theme.brandSoft.opacity(0.45), accent: Theme.brand),
        RecipePalette(start: Nutrient.potassium.color.opacity(0.24), end: Nutrient.potassium.color.opacity(0.06),
                      accent: Nutrient.potassium.color),
        RecipePalette(start: Nutrient.caffeine.color.opacity(0.22), end: Nutrient.caffeine.color.opacity(0.05),
                      accent: Nutrient.caffeine.color),
    ]

    static func at(_ index: Int) -> RecipePalette {
        all[((index % all.count) + all.count) % all.count]
    }

    /// "r1" → 0, "r2" → 1, "r3" → 2; anything else hashes the title so the colour is stable.
    static func palette(for recipe: Recipe) -> RecipePalette {
        if let n = Int(recipe.id.filter(\.isNumber)), n > 0 { return at(n - 1) }
        return at(recipe.title.unicodeScalars.reduce(0) { $0 + Int($1.value) })
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [start, end], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension RecipeNutrition {
    static let minerals: [Nutrient] = [.sodium, .potassium, .phosphorus]

    /// Per-serving milligrams for one of the three tracked minerals (0 for fluid/caffeine).
    subscript(mineral n: Nutrient) -> Int {
        switch n {
        case .sodium: sodiumMg
        case .potassium: potassiumMg
        case .phosphorus: phosphorusMg
        default: 0
        }
    }
}

extension AppState {
    /// Save or unsave, with a toast on failure. Shared by the card heart and the detail button.
    func toggleSavedRecipe(_ recipe: Recipe) async {
        do {
            if let saved = savedCopy(of: recipe) {
                try await unsave(saved)
            } else {
                try await save(recipe)
            }
        } catch {
            toast = "Couldn't update your saved recipes. Check your connection."
        }
    }
}

// MARK: - Header band (the "little graphic")

struct RecipeHeaderBand: View {
    let recipe: Recipe
    let palette: RecipePalette
    var large = false
    /// Space kept clear on the trailing edge for an overlaid button.
    var trailingInset: CGFloat = 0

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Theme.card)
                    .shadow(color: Theme.ink.opacity(0.10), radius: 8, y: 3)
                Text(recipe.emoji.isEmpty ? "🍽️" : recipe.emoji)
                    .font(.system(size: large ? 52 : 44))
            }
            .frame(width: large ? 88 : 76, height: large ? 88 : 76)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title)
                    .font(Theme.display(large ? 26 : 22))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(recipe.tagline)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2)
            }
            .padding(.trailing, trailingInset)
            Spacer(minLength: 0)
        }
        .padding(large ? 20 : 16)
        .padding(.top, large ? 10 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topTrailing) {
                palette.gradient
                Circle()
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 14)
                    .frame(width: 150, height: 150)
                    .offset(x: 40, y: -60)
            }
        }
        .clipped()
    }
}

// MARK: - Meta chips

struct RecipeMetaRow: View {
    let recipe: Recipe
    var color: Color = Theme.brand

    var body: some View {
        HStack(spacing: 8) {
            Chip(text: "\(recipe.timeMinutes) min", color: color, systemImage: "clock")
            Chip(text: recipe.servings == 1 ? "1 serving" : "\(recipe.servings) servings",
                 color: color, systemImage: "person.2")
            Chip(text: recipe.difficulty.capitalized, color: color, systemImage: difficultySymbol)
        }
    }

    private var difficultySymbol: String {
        switch recipe.difficulty.lowercased() {
        case "hard": "dial.high"
        case "medium": "dial.medium"
        default: "dial.low"
        }
    }
}

// MARK: - Nutrition bars

/// Sodium / potassium / phosphorus per serving against a meal budget (a third of the daily target).
struct RecipeNutritionBars: View {
    let nutrition: RecipeNutrition
    @Environment(AppState.self) private var state
    @State private var filled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Per serving")
                    .font(.caption.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.inkMuted)
                    .textCase(.uppercase)
                Spacer()
                Text("\(nutrition.calories) kcal · \(protein) g protein")
                    .font(.caption)
                    .foregroundStyle(Theme.inkMuted)
            }
            ForEach(RecipeNutrition.minerals) { n in
                let value = nutrition[mineral: n]
                let ratio = Double(value) / max(Double(state.limit(for: n)) / 3, 1)
                let over = ratio > 1
                VStack(spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: n.symbol)
                            .font(.caption2)
                            .foregroundStyle(n.color)
                            .frame(width: 16)
                        Text(n.label)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text(state.formatted(value, n))
                            .font(Theme.numeral(14))
                            .foregroundStyle(over ? Theme.warning : Theme.inkSoft)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(n.tint)
                            Capsule()
                                .fill(over ? Theme.warning : n.color)
                                .frame(width: filled ? geo.size.width * min(ratio, 1) : 0)
                        }
                    }
                    .frame(height: 6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(n.label) \(state.formatted(value, n)), \(Int(ratio * 100)) percent of a meal budget")
            }
        }
        .onAppear {
            withAnimation(Theme.gaugeSpring.delay(0.2)) { filled = true }
        }
    }

    private var protein: String {
        nutrition.proteinG.formatted(.number.precision(.fractionLength(0...1)))
    }
}

// MARK: - Heart

struct RecipeHeart: View {
    let recipe: Recipe
    @Environment(AppState.self) private var state
    @State private var busy = false

    private var isSaved: Bool { state.savedCopy(of: recipe) != nil }

    var body: some View {
        Button {
            guard !busy else { return }
            busy = true
            Task {
                await state.toggleSavedRecipe(recipe)
                busy = false
            }
        } label: {
            Image(systemName: isSaved ? "heart.fill" : "heart")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isSaved ? Theme.danger : Theme.ink)
                .symbolEffect(.bounce, value: isSaved)
                .frame(width: 44, height: 44)
                .background(Theme.card.opacity(0.92), in: Circle())
                .shadow(color: Theme.ink.opacity(0.10), radius: 6, y: 2)
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .sensoryFeedback(.impact(weight: .medium), trigger: isSaved)
        .accessibilityLabel(isSaved ? "Remove from saved recipes" : "Save recipe")
    }
}

// MARK: - Card

struct RecipeCard: View {
    let recipe: Recipe
    let index: Int
    let ingredientCount: Int
    let open: () -> Void

    private var palette: RecipePalette { RecipePalette.at(index) }
    private let shape = RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                RecipeHeaderBand(recipe: recipe, palette: palette, trailingInset: 40)
                VStack(alignment: .leading, spacing: 12) {
                    RecipeMetaRow(recipe: recipe, color: palette.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Uses \(recipe.uses.count) of your \(ingredientCount) ingredients")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                        if !recipe.adds.isEmpty {
                            Text("+ " + recipe.adds.joined(separator: ", "))
                                .font(.footnote)
                                .foregroundStyle(Theme.inkMuted)
                        }
                    }
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                    RecipeNutritionBars(nutrition: recipe.perServing)
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(shape)
            .shadow(color: Theme.ink.opacity(0.06), radius: 14, y: 6)
            .contentShape(shape)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("recipes.card.\(recipe.id)")
        .overlay(alignment: .topTrailing) {
            RecipeHeart(recipe: recipe).padding(10)
        }
    }
}
