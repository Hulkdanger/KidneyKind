import SwiftUI

private enum RecipesSegment { case create, saved }

/// Recipes tab: reverse recipe maker (ingredients → three kidney-friendly cards) plus saved recipes.
struct RecipesView: View {
    @Environment(AppState.self) private var state
    @State private var segment: RecipesSegment = .create
    @State private var draft = ""
    @State private var ingredients: [String] = []
    @State private var mealType: String?
    @State private var stage: Stage = .idle
    /// Bumped on every successful generation: success haptic + re-runs the card reveal.
    @State private var generation = 0
    @State private var detail: Recipe?
    @FocusState private var fieldFocused: Bool

    private enum Stage: Equatable {
        case idle, loading, results([Recipe]), failed(AIError)
    }

    var body: some View {
        Group {
            if segment == .create { createScreen } else { savedScreen }
        }
        .screenBackground()
        .toastOverlay()
        .sheet(item: $detail) { RecipeDetailView(recipe: $0) }
        .sensoryFeedback(.impact(weight: .light), trigger: ingredients)
        .sensoryFeedback(.selection, trigger: mealType)
        .sensoryFeedback(.success, trigger: generation)
    }

    // MARK: Header (shared by both segments)

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Recipes")
                .font(Theme.screenTitle)
                .foregroundStyle(Theme.ink)
            SegmentControl(selection: $segment, savedCount: state.savedRecipes.count)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Create

    private var createScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header.padding(.horizontal, Theme.screenPadding)
                kitchenSection.padding(.horizontal, Theme.screenPadding)
                pantrySection
                mealSection.padding(.horizontal, Theme.screenPadding)
                actionSection.padding(.horizontal, Theme.screenPadding)
                if case let .results(recipes) = stage {
                    resultsSection(recipes).padding(.horizontal, Theme.screenPadding)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 32)
            .animation(Theme.spring, value: stage)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var kitchenSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "What's in your kitchen?",
                          subtitle: "Add a few ingredients and we'll turn them into three kidney-friendly meals.")
            inputRow
            if !ingredients.isEmpty {
                ChipFlow(hSpacing: 8, vSpacing: 2) {
                    ForEach(ingredients, id: \.self) { name in
                        IngredientChipView(name: name) { remove(name) }
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                Text("Tap an ingredient to remove it.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .animation(Theme.spring, value: ingredients)
    }

    private var inputRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "basket")
                    .foregroundStyle(Theme.inkMuted)
                TextField("Add an ingredient", text: $draft)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    .focused($fieldFocused)
                    .onSubmit { add(draft) }
                    .accessibilityIdentifier("recipes.ingredientField")
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(fieldFocused ? Theme.brand : Theme.hairline, lineWidth: fieldFocused ? 1.5 : 1)
            }

            Button { add(draft) } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(canAdd ? Theme.brand : Theme.inkMuted,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(!canAdd)
            .accessibilityLabel("Add ingredient")
            .accessibilityIdentifier("recipes.add")
        }
        .animation(.easeInOut(duration: 0.2), value: fieldFocused)
    }

    private var pantrySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pantry ideas")
                .font(Theme.display(18))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, Theme.screenPadding)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(IngredientData.pantryIdeas, id: \.self) { name in
                        SelectChip(title: name, emoji: IngredientData.emoji(for: name), selected: has(name)) {
                            toggle(name)
                        }
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
                .animation(Theme.spring, value: ingredients)
            }
        }
    }

    private var mealSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Meal")
                .font(Theme.display(18))
                .foregroundStyle(Theme.ink)
            ChipFlow(hSpacing: 8, vSpacing: 2) {
                ForEach(IngredientData.mealTypes) { meal in
                    SelectChip(title: meal.label, systemImage: meal.symbol, selected: mealType == meal.value) {
                        mealType = meal.value
                    }
                }
            }
            .animation(Theme.spring, value: mealType)
        }
    }

    @ViewBuilder private var actionSection: some View {
        switch stage {
        case .loading:
            LoadingCard()
                .transition(.scale(scale: 0.96).combined(with: .opacity))
        case .failed(let error):
            VStack(spacing: 12) {
                ErrorCard(error: error, retry: generate)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                generateButton
            }
        default:
            generateButton
        }
    }

    private var generateButton: some View {
        PrimaryButton(title: "Create recipes", systemImage: "sparkles",
                      isEnabled: !ingredients.isEmpty, action: generate)
            .accessibilityIdentifier("recipes.generate")
    }

    private func resultsSection(_ recipes: [Recipe]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                SectionHeader(title: recipes.count == 3 ? "Three ideas for you" : "Ideas for you",
                              subtitle: "Bars show each serving against a meal budget — a third of your daily targets.")
                Button("Start over", action: startOver)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.brand)
            }
            ForEach(Array(recipes.enumerated()), id: \.element.id) { i, recipe in
                RecipeCard(recipe: recipe, index: i, ingredientCount: ingredients.count) { detail = recipe }
                    .modifier(Reveal(index: i))
            }
            Text("Estimates only. Follow the targets your care team gave you.")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
                .frame(maxWidth: .infinity)
        }
        .id(generation)
    }

    // MARK: Saved

    private var savedScreen: some View {
        List {
            header
                .listRowInsets(EdgeInsets(top: 8, leading: Theme.screenPadding, bottom: 8, trailing: Theme.screenPadding))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            if state.savedRecipes.isEmpty {
                EmptyState(systemImage: "heart", title: "No saved recipes yet",
                           message: "Tap the heart on any recipe to keep it here.")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(state.savedRecipes) { saved in
                    Button { detail = saved.recipe } label: { SavedRecipeRow(saved: saved) }
                        .buttonStyle(PressableButtonStyle())
                        .listRowInsets(EdgeInsets(top: 6, leading: Theme.screenPadding, bottom: 6, trailing: Theme.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { remove(saved) } label: {
                                Label("Remove", systemImage: "heart.slash")
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .animation(Theme.spring, value: state.savedRecipes)
        .refreshable { await state.refresh() }
    }

    // MARK: Actions

    private var canAdd: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func has(_ name: String) -> Bool {
        ingredients.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    private func toggle(_ name: String) {
        if has(name) { remove(name) } else { add(name) }
    }

    private func add(_ raw: String) {
        let name = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !name.isEmpty else { return }
        draft = ""
        fieldFocused = false
        if has(name) {
            state.toast = "“\(name)” is already on your list."
            return
        }
        guard ingredients.count < 30 else {
            state.toast = "That's plenty — 30 ingredients is the limit."
            return
        }
        ingredients.append(name)
    }

    private func remove(_ name: String) {
        ingredients.removeAll { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    private func startOver() {
        withAnimation(Theme.spring) {
            ingredients = []
            mealType = nil
            stage = .idle
        }
    }

    private func generate() {
        guard !ingredients.isEmpty else { return }
        fieldFocused = false
        withAnimation(Theme.spring) { stage = .loading }
        Task {
            do {
                let recipes = try await state.generateRecipes(ingredients: ingredients, mealType: mealType)
                guard !recipes.isEmpty else { throw AIError.upstream("no recipes came back. Try a different mix.") }
                generation += 1
                withAnimation(Theme.spring) { stage = .results(recipes) }
            } catch let error as AIError {
                if error == .unauthorized {
                    state.toast = error.userMessage
                    withAnimation(Theme.spring) { stage = .idle }
                } else {
                    withAnimation(Theme.spring) { stage = .failed(error) }
                }
            } catch {
                withAnimation(Theme.spring) { stage = .failed(.network(error.localizedDescription)) }
            }
        }
    }

    private func remove(_ saved: SavedRecipe) {
        Task {
            do { try await state.unsave(saved) } catch { state.toast = "Couldn't remove that recipe." }
        }
    }
}

// MARK: - Segment control

private struct SegmentControl: View {
    @Binding var selection: RecipesSegment
    var savedCount: Int
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach([RecipesSegment.create, .saved], id: \.self) { seg in
                Button {
                    withAnimation(Theme.spring) { selection = seg }
                } label: {
                    HStack(spacing: 6) {
                        Text(seg == .create ? "Create" : "Saved")
                        if seg == .saved, savedCount > 0 {
                            Text("\(savedCount)")
                                .font(Theme.numeral(12))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.brand.opacity(0.12), in: Capsule())
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selection == seg ? Theme.ink : Theme.inkSoft)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background {
                        if selection == seg {
                            Capsule()
                                .fill(Theme.card)
                                .shadow(color: Theme.ink.opacity(0.08), radius: 6, y: 2)
                                .matchedGeometryEffect(id: "thumb", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == seg ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.paperDeep, in: Capsule())
    }
}

// MARK: - Chips

/// Added ingredient: emoji + name; tap removes.
private struct IngredientChipView: View {
    let name: String
    let remove: () -> Void

    var body: some View {
        Button(action: remove) {
            HStack(spacing: 6) {
                Text(IngredientData.emoji(for: name)).font(.system(size: 16))
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.brandDeep)
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.brand.opacity(0.7))
            }
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .padding(.vertical, 8)
            .background(Theme.brandSoft, in: Capsule())
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("Remove \(name)")
    }
}

/// Toggle chip for pantry ideas and meal types.
private struct SelectChip: View {
    let title: String
    var emoji: String? = nil
    var systemImage: String? = nil
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let emoji { Text(emoji).font(.system(size: 15)) }
                if let systemImage { Image(systemName: systemImage).font(.caption.weight(.semibold)) }
                Text(title).font(.subheadline.weight(.semibold))
                if selected, emoji != nil { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
            }
            .foregroundStyle(selected ? .white : Theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(selected ? Theme.brand : Theme.card, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? .clear : Theme.hairline, lineWidth: 1))
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Wrapping row of chips.
private struct ChipFlow: Layout {
    var hSpacing: CGFloat = 8
    var vSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, frame) in arrange(width: bounds.width, subviews).frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                              proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + vSpacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + hSpacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - hSpacing)
        }
        return (CGSize(width: width.isFinite ? width : maxX, height: y + rowHeight), frames)
    }
}

// MARK: - Loading, errors, reveal

private struct LoadingCard: View {
    private static let phases = [
        "Reading your ingredients…", "Checking sodium…", "Balancing potassium & phosphorus…", "Plating up…",
    ]
    private static let step = 1.5
    @State private var start = Date.now

    var body: some View {
        TimelineView(.periodic(from: start, by: Self.step)) { context in
            let i = Int(context.date.timeIntervalSince(start) / Self.step) % Self.phases.count
            VStack(spacing: 14) {
                Image(systemName: "fork.knife")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Theme.brand)
                    .symbolEffect(.pulse)
                Text("Cooking up ideas")
                    .font(Theme.display(20))
                    .foregroundStyle(Theme.ink)
                ZStack {
                    Text(Self.phases[i])
                        .id(i)
                        .transition(.push(from: .bottom).combined(with: .opacity))
                }
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .frame(height: 22)
                HStack(spacing: 6) {
                    ForEach(0..<Self.phases.count, id: \.self) { d in
                        Capsule()
                            .fill(d == i ? Theme.brand : Theme.hairline)
                            .frame(width: d == i ? 18 : 6, height: 6)
                    }
                }
            }
            .animation(Theme.spring, value: i)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .card()
        }
    }
}

private struct ErrorCard: View {
    let error: AIError
    let retry: () -> Void

    private var notConfigured: Bool { error == .notConfigured }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: notConfigured ? "key.horizontal" : "exclamationmark.triangle")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.warning)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 8) {
                Text(notConfigured ? "Almost ready" : "Couldn't create recipes")
                    .font(Theme.display(18))
                    .foregroundStyle(Theme.ink)
                Text(notConfigured
                     ? "Recipes need the AI key. Once it's added, tap Create recipes again."
                     : error.userMessage)
                    .font(.body)
                    .foregroundStyle(Theme.inkSoft)
                Button("Retry", action: retry)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.warning)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.warning.opacity(0.10), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
            .strokeBorder(Theme.warning.opacity(0.25), lineWidth: 1))
    }
}

/// Staggered slide-up reveal, 80 ms per card.
private struct Reveal: ViewModifier {
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 28)
            .onAppear {
                withAnimation(Theme.spring.delay(Double(index) * 0.08)) { shown = true }
            }
    }
}

// MARK: - Saved row

private struct SavedRecipeRow: View {
    let saved: SavedRecipe

    private var recipe: Recipe { saved.recipe }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(RecipePalette.palette(for: recipe).gradient)
                Text(recipe.emoji.isEmpty ? "🍽️" : recipe.emoji).font(.system(size: 26))
            }
            .frame(width: 54, height: 54)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title)
                    .font(Theme.display(17))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(recipe.tagline)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    ForEach(RecipeNutrition.minerals) { n in
                        HStack(spacing: 4) {
                            Circle().fill(n.color).frame(width: 6, height: 6)
                            Text("\(recipe.perServing[mineral: n]) mg")
                                .font(Theme.numeral(12, weight: .medium))
                                .foregroundStyle(Theme.inkSoft)
                        }
                        .accessibilityLabel("\(n.label) \(recipe.perServing[mineral: n]) milligrams")
                    }
                    Spacer(minLength: 0)
                    if let date = saved.createdAt {
                        Text(date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption)
                            .foregroundStyle(Theme.inkMuted)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }
}
