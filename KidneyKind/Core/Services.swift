import Foundation
import Supabase

/// One shared client. Session persists in the Keychain.
let supabase = SupabaseClient(supabaseURL: Config.supabaseURL, supabaseKey: Config.supabaseKey)

/// Thin wrappers over supabase-swift. Views never call these directly; `AppState` does.
enum Services {
    // MARK: Auth

    static func signIn(email: String, password: String) async throws {
        try await supabase.auth.signIn(email: email, password: password)
    }

    /// Returns `true` when the account still needs email confirmation (no session yet).
    static func signUp(email: String, password: String) async throws -> Bool {
        switch try await supabase.auth.signUp(email: email, password: password) {
        case .session: return false
        case .user: return true
        }
    }

    static func signOut() async throws {
        try await supabase.auth.signOut()
    }

    // MARK: Profile

    static func fetchProfile(id: UUID) async throws -> Profile {
        try await supabase.from("profiles")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    /// Fallback if the sign-up trigger did not create the row.
    static func createProfile(id: UUID) async throws -> Profile {
        struct NewProfile: Encodable { let id: UUID }
        return try await supabase.from("profiles")
            .insert(NewProfile(id: id))
            .select()
            .single()
            .execute()
            .value
    }

    static func updateProfile(_ profile: Profile) async throws -> Profile {
        try await supabase.from("profiles")
            .update(ProfileUpdate(profile))
            .eq("id", value: profile.id.uuidString)
            .select()
            .single()
            .execute()
            .value
    }

    // MARK: Log entries

    static func fetchEntries(since: Date) async throws -> [LogEntry] {
        try await supabase.from("log_entries")
            .select()
            .gte("logged_at", value: iso(since))
            .order("logged_at", ascending: false)
            .limit(500)
            .execute()
            .value
    }

    static func insertEntry(text: String, loggedAt: Date) async throws -> LogEntry {
        try await supabase.from("log_entries")
            .insert(NewLogEntry(rawText: text, loggedAt: iso(loggedAt)))
            .select()
            .single()
            .execute()
            .value
    }

    static func updateEntry(id: UUID, with result: ParseResult) async throws -> LogEntry {
        try await supabase.from("log_entries")
            .update(EntryUpdate(result))
            .eq("id", value: id.uuidString)
            .select()
            .single()
            .execute()
            .value
    }

    static func markEntryFailed(id: UUID, note: String) async throws -> LogEntry {
        try await supabase.from("log_entries")
            .update(EntryStatusUpdate(status: .failed, aiNote: note))
            .eq("id", value: id.uuidString)
            .select()
            .single()
            .execute()
            .value
    }

    static func deleteEntry(id: UUID) async throws {
        try await supabase.from("log_entries")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    // MARK: AI (edge function "ai")

    static func parseLog(_ text: String) async throws -> ParseResult {
        do {
            return try await supabase.functions.invoke(
                "ai",
                options: FunctionInvokeOptions(body: ParseRequest(text: text))
            )
        } catch {
            throw AIError(error)
        }
    }

    static func generateRecipes(ingredients: [String], mealType: String?) async throws -> [Recipe] {
        do {
            let response: RecipesResponse = try await supabase.functions.invoke(
                "ai",
                options: FunctionInvokeOptions(body: RecipesRequest(ingredients: ingredients, mealType: mealType))
            )
            return response.recipes
        } catch {
            throw AIError(error)
        }
    }

    // MARK: Saved recipes

    static func fetchSavedRecipes() async throws -> [SavedRecipe] {
        try await supabase.from("saved_recipes")
            .select()
            .order("created_at", ascending: false)
            .execute()
            .value
    }

    static func saveRecipe(_ recipe: Recipe) async throws -> SavedRecipe {
        try await supabase.from("saved_recipes")
            .insert(NewSavedRecipe(title: recipe.title, recipe: recipe))
            .select()
            .single()
            .execute()
            .value
    }

    static func deleteSavedRecipe(id: UUID) async throws {
        try await supabase.from("saved_recipes")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    // MARK: Account

    /// Deletes the auth user (rows cascade) and clears the local session.
    static func deleteAccount() async throws {
        try await supabase.rpc("delete_account").execute()
        try? await supabase.auth.signOut()
    }

    // MARK: Helpers

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func iso(_ date: Date) -> String { isoFormatter.string(from: date) }
}

// MARK: - Private row shapes

private struct EntryUpdate: Encodable {
    let status = EntryStatus.done
    let fluidMl: Int
    let sodiumMg: Int
    let potassiumMg: Int
    let phosphorusMg: Int
    let caffeineMg: Int
    let items: [LogItem]
    let aiNote: String?

    init(_ r: ParseResult) {
        fluidMl = r.fluidMl
        sodiumMg = r.sodiumMg
        potassiumMg = r.potassiumMg
        phosphorusMg = r.phosphorusMg
        caffeineMg = r.caffeineMg
        items = r.items
        aiNote = r.note
    }

    enum CodingKeys: String, CodingKey {
        case status, items
        case fluidMl = "fluid_ml"
        case sodiumMg = "sodium_mg"
        case potassiumMg = "potassium_mg"
        case phosphorusMg = "phosphorus_mg"
        case caffeineMg = "caffeine_mg"
        case aiNote = "ai_note"
    }
}

private struct EntryStatusUpdate: Encodable {
    let status: EntryStatus
    let aiNote: String?

    enum CodingKeys: String, CodingKey {
        case status
        case aiNote = "ai_note"
    }
}

private struct ErrorBody: Decodable {
    var error: String?
    var message: String?
}

extension AIError {
    /// Maps supabase-swift function errors onto the edge function's error contract.
    init(_ error: Error) {
        if let ai = error as? AIError {
            self = ai
            return
        }
        if case let FunctionsError.httpError(code, data) = error {
            let body = try? JSONDecoder().decode(ErrorBody.self, from: data)
            switch (code, body?.error) {
            case (503, _), (_, "ai_not_configured"): self = .notConfigured
            case (401, _), (_, "unauthorized"): self = .unauthorized
            case (422, _), (_, "unparseable"): self = .unparseable
            default: self = .upstream(body?.message ?? body?.error ?? "HTTP \(code)")
            }
            return
        }
        if error is DecodingError {
            self = .upstream("unexpected response shape")
            return
        }
        self = .network(error.localizedDescription)
    }
}
