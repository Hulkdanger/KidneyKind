import Foundation

// MARK: - Nutrients

/// The five things KidneyKind tracks. Fluid is stored in millilitres, everything else in milligrams.
enum Nutrient: String, CaseIterable, Identifiable, Codable, Sendable {
    case fluid, sodium, potassium, phosphorus, caffeine

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fluid: "Fluid"
        case .sodium: "Sodium"
        case .potassium: "Potassium"
        case .phosphorus: "Phosphorus"
        case .caffeine: "Caffeine"
        }
    }

    /// Short tag for dense chips.
    var tag: String {
        switch self {
        case .fluid: "H₂O"
        case .sodium: "Na"
        case .potassium: "K"
        case .phosphorus: "P"
        case .caffeine: "Caf"
        }
    }

    /// Storage unit.
    var unit: String { self == .fluid ? "ml" : "mg" }

    /// SF Symbol.
    var symbol: String {
        switch self {
        case .fluid: "drop.fill"
        case .sodium: "circle.grid.3x3.fill"
        case .potassium: "leaf.fill"
        case .phosphorus: "atom"
        case .caffeine: "cup.and.saucer.fill"
        }
    }

    enum Defaults {
        static let fluidGoalMl = 2000
        static let sodiumLimitMg = 2000
        static let potassiumLimitMg = 2000
        static let phosphorusLimitMg = 1000
        static let caffeineLimitMg = 200
    }

    /// Daily target from the profile, or the app default when there is no profile yet.
    func limit(in profile: Profile?) -> Int {
        switch self {
        case .fluid: profile?.fluidGoalMl ?? Defaults.fluidGoalMl
        case .sodium: profile?.sodiumLimitMg ?? Defaults.sodiumLimitMg
        case .potassium: profile?.potassiumLimitMg ?? Defaults.potassiumLimitMg
        case .phosphorus: profile?.phosphorusLimitMg ?? Defaults.phosphorusLimitMg
        case .caffeine: profile?.caffeineLimitMg ?? Defaults.caffeineLimitMg
        }
    }

    /// `true` when the target is a ceiling to stay under. Fluid is a goal to reach
    /// unless the user is on a fluid restriction.
    func isCeiling(in profile: Profile?) -> Bool {
        self == .fluid ? (profile?.fluidRestricted ?? false) : true
    }
}

// MARK: - Profile (table: profiles)

struct Profile: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var displayName: String?
    var fluidGoalMl: Int = Nutrient.Defaults.fluidGoalMl
    var sodiumLimitMg: Int = Nutrient.Defaults.sodiumLimitMg
    var potassiumLimitMg: Int = Nutrient.Defaults.potassiumLimitMg
    var phosphorusLimitMg: Int = Nutrient.Defaults.phosphorusLimitMg
    var caffeineLimitMg: Int = Nutrient.Defaults.caffeineLimitMg
    var fluidRestricted: Bool = false
    var createdAt: Date?
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case fluidGoalMl = "fluid_goal_ml"
        case sodiumLimitMg = "sodium_limit_mg"
        case potassiumLimitMg = "potassium_limit_mg"
        case phosphorusLimitMg = "phosphorus_limit_mg"
        case caffeineLimitMg = "caffeine_limit_mg"
        case fluidRestricted = "fluid_restricted"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    /// Read/write a daily target by nutrient (for goal editors).
    subscript(limit nutrient: Nutrient) -> Int {
        get { nutrient.limit(in: self) }
        set {
            switch nutrient {
            case .fluid: fluidGoalMl = newValue
            case .sodium: sodiumLimitMg = newValue
            case .potassium: potassiumLimitMg = newValue
            case .phosphorus: phosphorusLimitMg = newValue
            case .caffeine: caffeineLimitMg = newValue
            }
        }
    }
}

/// Editable subset sent on update. `displayName` nil is sent as null so it can be cleared.
struct ProfileUpdate: Encodable, Sendable {
    var displayName: String?
    var fluidGoalMl: Int
    var sodiumLimitMg: Int
    var potassiumLimitMg: Int
    var phosphorusLimitMg: Int
    var caffeineLimitMg: Int
    var fluidRestricted: Bool

    init(_ p: Profile) {
        displayName = p.displayName?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        fluidGoalMl = p.fluidGoalMl
        sodiumLimitMg = p.sodiumLimitMg
        potassiumLimitMg = p.potassiumLimitMg
        phosphorusLimitMg = p.phosphorusLimitMg
        caffeineLimitMg = p.caffeineLimitMg
        fluidRestricted = p.fluidRestricted
    }

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case fluidGoalMl = "fluid_goal_ml"
        case sodiumLimitMg = "sodium_limit_mg"
        case potassiumLimitMg = "potassium_limit_mg"
        case phosphorusLimitMg = "phosphorus_limit_mg"
        case caffeineLimitMg = "caffeine_limit_mg"
        case fluidRestricted = "fluid_restricted"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(displayName, forKey: .displayName)
        try c.encode(fluidGoalMl, forKey: .fluidGoalMl)
        try c.encode(sodiumLimitMg, forKey: .sodiumLimitMg)
        try c.encode(potassiumLimitMg, forKey: .potassiumLimitMg)
        try c.encode(phosphorusLimitMg, forKey: .phosphorusLimitMg)
        try c.encode(caffeineLimitMg, forKey: .caffeineLimitMg)
        try c.encode(fluidRestricted, forKey: .fluidRestricted)
    }
}

// MARK: - Log entries (table: log_entries)

enum EntryStatus: String, Codable, Sendable {
    /// Saved; waiting for the AI to fill in numbers.
    case pending
    /// Numbers filled in.
    case done
    /// AI failed; `aiNote` explains. Tap to retry.
    case failed
}

/// One food/drink item the AI identified inside an entry.
struct LogItem: Codable, Equatable, Hashable, Sendable {
    var name: String
    var quantity: String
    var fluidMl: Int
    var sodiumMg: Int
    var potassiumMg: Int
    var phosphorusMg: Int
    var caffeineMg: Int

    enum CodingKeys: String, CodingKey {
        case name, quantity
        case fluidMl = "fluid_ml"
        case sodiumMg = "sodium_mg"
        case potassiumMg = "potassium_mg"
        case phosphorusMg = "phosphorus_mg"
        case caffeineMg = "caffeine_mg"
    }

    subscript(nutrient: Nutrient) -> Int {
        switch nutrient {
        case .fluid: fluidMl
        case .sodium: sodiumMg
        case .potassium: potassiumMg
        case .phosphorus: phosphorusMg
        case .caffeine: caffeineMg
        }
    }
}

struct LogEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: UUID
    var userId: UUID
    var rawText: String
    var loggedAt: Date
    var status: EntryStatus
    var fluidMl: Int
    var sodiumMg: Int
    var potassiumMg: Int
    var phosphorusMg: Int
    var caffeineMg: Int
    var items: [LogItem]
    var aiNote: String?
    var createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, status, items
        case userId = "user_id"
        case rawText = "raw_text"
        case loggedAt = "logged_at"
        case fluidMl = "fluid_ml"
        case sodiumMg = "sodium_mg"
        case potassiumMg = "potassium_mg"
        case phosphorusMg = "phosphorus_mg"
        case caffeineMg = "caffeine_mg"
        case aiNote = "ai_note"
        case createdAt = "created_at"
    }

    subscript(nutrient: Nutrient) -> Int {
        switch nutrient {
        case .fluid: fluidMl
        case .sodium: sodiumMg
        case .potassium: potassiumMg
        case .phosphorus: phosphorusMg
        case .caffeine: caffeineMg
        }
    }

    /// Nutrients with a non-zero amount, in canonical order. This is what chips show.
    var nonZeroNutrients: [Nutrient] { Nutrient.allCases.filter { self[$0] > 0 } }
}

/// Row shape for inserting a fresh entry. `user_id` and `status` come from DB defaults.
struct NewLogEntry: Encodable, Sendable {
    var rawText: String
    var loggedAt: String   // ISO-8601 with zone

    enum CodingKeys: String, CodingKey {
        case rawText = "raw_text"
        case loggedAt = "logged_at"
    }
}

/// What the `ai` edge function returns for action "parse-log".
struct ParseResult: Codable, Equatable, Sendable {
    var items: [LogItem]
    var fluidMl: Int
    var sodiumMg: Int
    var potassiumMg: Int
    var phosphorusMg: Int
    var caffeineMg: Int
    var note: String?
    var confidence: String?

    enum CodingKeys: String, CodingKey {
        case items, note, confidence
        case fluidMl = "fluid_ml"
        case sodiumMg = "sodium_mg"
        case potassiumMg = "potassium_mg"
        case phosphorusMg = "phosphorus_mg"
        case caffeineMg = "caffeine_mg"
    }
}

/// Totals for one calendar day.
struct DayTotals: Equatable, Sendable {
    var date: Date
    private var values: [Nutrient: Int]

    init(date: Date, entries: [LogEntry]) {
        self.date = date
        var v: [Nutrient: Int] = [:]
        for n in Nutrient.allCases { v[n] = entries.reduce(0) { $0 + $1[n] } }
        values = v
    }

    subscript(nutrient: Nutrient) -> Int { values[nutrient] ?? 0 }
    var isEmpty: Bool { values.values.allSatisfy { $0 == 0 } }
}

/// Entries of one calendar day, for sectioned lists.
struct DayGroup: Identifiable, Equatable, Sendable {
    var date: Date
    var entries: [LogEntry]
    var id: Date { date }
}

// MARK: - Recipes (edge function "generate-recipes"; table: saved_recipes)

struct RecipeNutrition: Codable, Equatable, Hashable, Sendable {
    var sodiumMg: Int
    var potassiumMg: Int
    var phosphorusMg: Int
    var calories: Int
    var proteinG: Double

    enum CodingKeys: String, CodingKey {
        case calories
        case sodiumMg = "sodium_mg"
        case potassiumMg = "potassium_mg"
        case phosphorusMg = "phosphorus_mg"
        case proteinG = "protein_g"
    }
}

struct RecipeIngredient: Codable, Equatable, Hashable, Sendable {
    var item: String
    var amount: String
}

struct Recipe: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var tagline: String
    var emoji: String
    var timeMinutes: Int
    var servings: Int
    /// "easy" | "medium" | "hard"
    var difficulty: String
    /// Ingredients from the user's list that this recipe uses.
    var uses: [String]
    /// Extra pantry items the recipe needs.
    var adds: [String]
    var perServing: RecipeNutrition
    var whyKidneyFriendly: String
    var ingredients: [RecipeIngredient]
    var steps: [String]
    var swaps: [String]

    enum CodingKeys: String, CodingKey {
        case id, title, tagline, emoji, servings, difficulty, uses, adds, ingredients, steps, swaps
        case timeMinutes = "time_minutes"
        case perServing = "per_serving"
        case whyKidneyFriendly = "why_kidney_friendly"
    }
}

struct SavedRecipe: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: UUID
    var userId: UUID
    var title: String
    var recipe: Recipe
    var createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, title, recipe
        case userId = "user_id"
        case createdAt = "created_at"
    }
}

struct NewSavedRecipe: Encodable, Sendable {
    var title: String
    var recipe: Recipe
}

// MARK: - Edge function requests

struct ParseRequest: Encodable, Sendable {
    var action = "parse-log"
    var text: String
}

struct RecipesRequest: Encodable, Sendable {
    var action = "generate-recipes"
    var ingredients: [String]
    var mealType: String?

    enum CodingKeys: String, CodingKey {
        case action, ingredients
        case mealType = "meal_type"
    }
}

struct RecipesResponse: Decodable, Sendable {
    var recipes: [Recipe]
}

/// Errors from the AI edge function, already turned into something a person can read.
enum AIError: LocalizedError, Equatable {
    case notConfigured
    case unauthorized
    case unparseable
    case upstream(String)
    case network(String)

    var errorDescription: String? { userMessage }

    var userMessage: String {
        switch self {
        case .notConfigured: "AI isn't set up yet. Your note is saved — tap to retry later."
        case .unauthorized: "Please sign in again."
        case .unparseable: "Couldn't read that. Try something like “16 oz water” or “turkey sandwich”."
        case .upstream(let m): "The AI service had a problem: \(m)"
        case .network(let m): "Network problem: \(m)"
        }
    }
}

// MARK: - Navigation

enum AppTab: Hashable, Sendable {
    case dashboard, insurance, recipes, profile
}

// MARK: - Small helpers

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
