import SwiftUI

/// Full recipe page, presented as a sheet from a result card or a saved row.
struct RecipeDetailView: View {
    let recipe: Recipe
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false

    private var palette: RecipePalette { .palette(for: recipe) }
    private var isSaved: Bool { state.savedCopy(of: recipe) != nil }
    private var kitchen: [RecipeIngredient] { recipe.ingredients.filter(recipe.isFromKitchen) }
    private var toAdd: [RecipeIngredient] { recipe.ingredients.filter { !recipe.isFromKitchen($0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                RecipeHeaderBand(recipe: recipe, palette: palette, large: true, trailingInset: 36)
                    .overlay(alignment: .topTrailing) { closeButton }
                VStack(alignment: .leading, spacing: 24) {
                    RecipeMetaRow(recipe: recipe, color: palette.accent)
                    whyCard
                    ingredientsSection
                    stepsSection
                    if !recipe.swaps.isEmpty { swapsSection }
                    nutritionSection
                }
                .padding(Theme.screenPadding)
                .padding(.bottom, 8)
            }
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom) { saveBar }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: Pieces

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 32, height: 32)
                .background(Theme.card.opacity(0.9), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .padding(.top, 10)
        .padding(.trailing, 10)
        .accessibilityLabel("Close")
    }

    private var whyCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title3)
                .foregroundStyle(Theme.brand)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                Text("Why it's kidney-friendly")
                    .font(Theme.display(18))
                    .foregroundStyle(Theme.ink)
                Text(recipe.whyKidneyFriendly)
                    .font(.body)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.brandSoft, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }

    private var ingredientsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Ingredients",
                          subtitle: "\(recipe.ingredients.count) items · serves \(recipe.servings)")
            VStack(alignment: .leading, spacing: 18) {
                if !kitchen.isEmpty {
                    ingredientGroup("From your kitchen", symbol: "checkmark.circle.fill", color: Theme.brand, items: kitchen)
                }
                if !toAdd.isEmpty {
                    ingredientGroup("You'll add", symbol: "plus.circle", color: Theme.inkSoft, items: toAdd)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private func ingredientGroup(_ title: String, symbol: String, color: Color, items: [RecipeIngredient]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(color)
                .textCase(.uppercase)
            ForEach(Array(items.enumerated()), id: \.offset) { i, ingredient in
                if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1) }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(ingredient.item.sentenceCased)
                        .font(.body)
                        .foregroundStyle(Theme.ink)
                    Spacer(minLength: 8)
                    Text(ingredient.amount)
                        .font(Theme.numeral(15, weight: .medium))
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Steps", subtitle: "About \(recipe.timeMinutes) minutes")
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)")
                            .font(Theme.display(15))
                            .foregroundStyle(Theme.brand)
                            .frame(width: 30, height: 30)
                            .background(Theme.brandSoft, in: Circle())
                        Text(step)
                            .font(.body)
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                    }
                }
            }
            .card()
        }
    }

    private var swapsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Smart swaps", subtitle: "Small changes that lower sodium, potassium or phosphorus")
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(recipe.swaps.enumerated()), id: \.offset) { _, swap in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Nutrient.potassium.color)
                            .padding(.top, 3)
                        Text(swap)
                            .font(.body)
                            .foregroundStyle(Theme.ink)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private var nutritionSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Nutrition", subtitle: "Per serving. Amber means over a meal budget (a third of your daily target).")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(RecipeNutrition.minerals) { n in
                    let value = recipe.perServing[mineral: n]
                    tile(state.formatted(value, n), label: n.label, color: n.color,
                         over: value > state.limit(for: n) / 3)
                }
                tile("\(recipe.perServing.calories)", label: "kcal", color: Theme.ink)
                tile(protein + " g", label: "Protein", color: Theme.brand)
            }
            .card()
        }
    }

    private func tile(_ value: String, label: String, color: Color, over: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(Theme.numeral(17))
                .foregroundStyle(over ? Theme.warning : color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background((over ? Theme.warning : color).opacity(0.08),
                    in: RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
    }

    private var saveBar: some View {
        PrimaryButton(title: isSaved ? "Saved" : "Save recipe",
                      systemImage: isSaved ? "heart.fill" : "heart",
                      isLoading: busy) {
            busy = true
            Task {
                await state.toggleSavedRecipe(recipe)
                busy = false
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: isSaved)
        .padding(.horizontal, Theme.screenPadding)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(Theme.paper.opacity(0.95))
    }

    private var protein: String {
        recipe.perServing.proteinG.formatted(.number.precision(.fractionLength(0...1)))
    }
}

private extension Recipe {
    /// Does this line item come from the user's own ingredient list (`uses`)?
    func isFromKitchen(_ ingredient: RecipeIngredient) -> Bool {
        let item = ingredient.item.lowercased()
        return uses.contains { used in
            let u = used.lowercased()
            return !u.isEmpty && (item.contains(u) || u.contains(item))
        }
    }
}

private extension String {
    var sentenceCased: String { prefix(1).uppercased() + dropFirst() }
}
