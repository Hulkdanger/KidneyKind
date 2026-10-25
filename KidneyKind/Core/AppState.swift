import Foundation
import Observation
import Supabase

/// The one store every tab reads from and acts through. Lives in the SwiftUI environment.
@MainActor
@Observable
final class AppState {
    // MARK: State

    var session: Session?
    var profile: Profile?
    /// Last 30 days of entries, newest first.
    var entries: [LogEntry] = []
    var savedRecipes: [SavedRecipe] = []
    /// False until the persisted session has been checked (show a splash meanwhile).
    var authResolved = false
    var isLoading = false
    /// One-line transient message. Show with `.toastOverlay()`; it clears itself.
    var toast: String?
    var selectedTab: AppTab = .dashboard

    /// Show fluid in US fluid ounces instead of millilitres. Persisted per device.
    var usesOunces: Bool {
        get {
            access(keyPath: \.usesOunces)
            return UserDefaults.standard.object(forKey: "usesOunces") as? Bool ?? true
        }
        set {
            withMutation(keyPath: \.usesOunces) {
                UserDefaults.standard.set(newValue, forKey: "usesOunces")
            }
        }
    }

    /// Benefits questionnaire answers, per account on this device. nil = not completed yet.
    // ponytail: UserDefaults keyed by user id; move to a profiles column if it must follow the account across devices.
    var benefitsAnswers: BenefitsAnswers? {
        get {
            access(keyPath: \.benefitsAnswers)
            guard let userId, let data = UserDefaults.standard.data(forKey: "benefits.\(userId)") else { return nil }
            return try? JSONDecoder().decode(BenefitsAnswers.self, from: data)
        }
        set {
            guard let userId else { return }
            withMutation(keyPath: \.benefitsAnswers) {
                UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "benefits.\(userId)")
            }
        }
    }

    @ObservationIgnored private var authTask: Task<Void, Never>?
    @ObservationIgnored private var bootstrapped = false
    @ObservationIgnored private let calendar = Calendar.autoupdatingCurrent

    var isSignedIn: Bool { session != nil }
    var userId: UUID? { session?.user.id }
    var email: String? { session?.user.email }

    // MARK: Lifecycle

    /// Call once from the root view. Mirrors Supabase auth into `session` and loads data on sign-in.
    func start() {
        guard authTask == nil else { return }
        authTask = Task { [weak self] in
            for await (event, session) in supabase.auth.authStateChanges {
                guard let self else { return }
                self.session = session
                self.authResolved = true
                switch event {
                case .signedOut, .userDeleted:
                    self.bootstrapped = false
                    self.profile = nil
                    self.entries = []
                    self.savedRecipes = []
                default:
                    if session != nil, !self.bootstrapped {
                        await self.bootstrap()
                    }
                }
            }
        }
    }

    /// Loads profile, entries and saved recipes. Safe to call again (pull-to-refresh).
    func bootstrap() async {
        guard let userId else { return }
        bootstrapped = true
        isLoading = true
        defer { isLoading = false }

        do {
            profile = try await Services.fetchProfile(id: userId)
        } catch {
            // The sign-up trigger normally creates the row; recover if it didn't.
            profile = try? await Services.createProfile(id: userId)
        }
        do {
            let since = calendar.date(byAdding: .day, value: -30, to: .now) ?? .now
            entries = try await Services.fetchEntries(since: since)
            await failStalePending()
        } catch {
            toast = "Couldn't load your log. Pull to refresh."
        }
        if let saved = try? await Services.fetchSavedRecipes() {
            savedRecipes = saved
        }
    }

    func refresh() async { await bootstrap() }

    // MARK: Derived

    var todayTotals: DayTotals { totals(on: .now) }

    func entries(on date: Date) -> [LogEntry] {
        entries.filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
    }

    func totals(on date: Date) -> DayTotals {
        DayTotals(date: calendar.startOfDay(for: date), entries: entries(on: date))
    }

    /// Seven days ending today, oldest first.
    var lastSevenDays: [DayTotals] {
        (0..<7).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: .now).map { totals(on: $0) }
        }
    }

    /// Entries grouped by calendar day, newest day first, newest entry first within a day.
    var entriesByDay: [DayGroup] {
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.loggedAt) }
        return grouped.keys.sorted(by: >).map { day in
            DayGroup(date: day, entries: grouped[day, default: []].sorted { $0.loggedAt > $1.loggedAt })
        }
    }

    func limit(for nutrient: Nutrient) -> Int { nutrient.limit(in: profile) }

    /// `true` = stay under (all except unrestricted fluid, which is a goal to reach).
    func isCeiling(_ nutrient: Nutrient) -> Bool { nutrient.isCeiling(in: profile) }

    /// Fraction of the daily target; 1.0 means exactly at target, can exceed 1. Clamp in the view.
    func progress(for nutrient: Nutrient, in totals: DayTotals? = nil) -> Double {
        Double((totals ?? todayTotals)[nutrient]) / Double(max(limit(for: nutrient), 1))
    }

    /// Did the day meet its target? Under the ceiling, or at/over the goal for unrestricted fluid.
    func metTarget(_ nutrient: Nutrient, on totals: DayTotals) -> Bool {
        let value = totals[nutrient]
        let target = limit(for: nutrient)
        return isCeiling(nutrient) ? value <= target : value >= target
    }

    // MARK: Formatting

    /// "473 ml" / "16 oz" / "1,107 mg" depending on nutrient and unit preference.
    func formatted(_ value: Int, _ nutrient: Nutrient) -> String {
        nutrient == .fluid ? fluidString(value) : "\(value.formatted()) mg"
    }

    func fluidString(_ ml: Int) -> String {
        usesOunces ? "\(fluidDisplayValue(ml).formatted()) oz" : "\(ml.formatted()) ml"
    }

    /// The number part of `formatted`, in display units.
    func displayValue(_ value: Int, _ nutrient: Nutrient) -> Int {
        nutrient == .fluid ? fluidDisplayValue(value) : value
    }

    func fluidDisplayValue(_ ml: Int) -> Int {
        usesOunces ? Int((Double(ml) / 29.5735).rounded()) : ml
    }

    func unitLabel(_ nutrient: Nutrient) -> String {
        nutrient == .fluid ? (usesOunces ? "oz" : "ml") : "mg"
    }

    // MARK: Auth

    func signIn(email: String, password: String) async throws {
        try await Services.signIn(email: email, password: password)
    }

    /// Returns `true` if the account needs email confirmation before it can sign in.
    func signUp(email: String, password: String) async throws -> Bool {
        try await Services.signUp(email: email, password: password)
    }

    func signOut() async {
        try? await Services.signOut()
        session = nil
    }

    // MARK: Log

    /// Saves the note immediately as `pending`, then asks the AI to fill in the numbers.
    func logEntry(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            let pending = try await Services.insertEntry(text: trimmed, loggedAt: .now)
            entries.insert(pending, at: 0)
            await analyze(pending)
        } catch {
            toast = "Couldn't save that entry. Check your connection."
        }
    }

    func retry(_ entry: LogEntry) async {
        var e = entry
        e.status = .pending
        e.aiNote = nil
        replace(e)
        await analyze(e)
    }

    func delete(_ entry: LogEntry) async {
        entries.removeAll { $0.id == entry.id }
        do {
            try await Services.deleteEntry(id: entry.id)
        } catch {
            entries.append(entry)
            entries.sort { $0.loggedAt > $1.loggedAt }
            toast = "Couldn't delete that entry."
        }
    }

    private func analyze(_ entry: LogEntry) async {
        do {
            let result = try await Services.parseLog(entry.rawText)
            let updated = try await Services.updateEntry(id: entry.id, with: result)
            replace(updated)
        } catch {
            let message = (error as? AIError)?.userMessage ?? "Couldn't save the analysis. Tap to retry."
            if let failed = try? await Services.markEntryFailed(id: entry.id, note: message) {
                replace(failed)
            } else {
                var e = entry
                e.status = .failed
                e.aiNote = message
                replace(e)
            }
        }
    }

    /// An analysis interrupted mid-flight (app killed, connection dropped) must not stay "Analyzing…" forever.
    private func failStalePending() async {
        let cutoff = Date.now.addingTimeInterval(-120)
        let stale = entries.filter { $0.status == .pending && ($0.createdAt ?? $0.loggedAt) < cutoff }
        for entry in stale {
            if let failed = try? await Services.markEntryFailed(id: entry.id, note: "The analysis was interrupted. Tap to retry.") {
                replace(failed)
            }
        }
    }

    private func replace(_ entry: LogEntry) {
        if let i = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[i] = entry
        } else {
            entries.insert(entry, at: 0)
        }
    }

    // MARK: Profile

    func updateProfile(_ updated: Profile) async throws {
        profile = try await Services.updateProfile(updated)
    }

    // MARK: Recipes

    func generateRecipes(ingredients: [String], mealType: String?) async throws -> [Recipe] {
        try await Services.generateRecipes(ingredients: ingredients, mealType: mealType)
    }

    func save(_ recipe: Recipe) async throws {
        let saved = try await Services.saveRecipe(recipe)
        savedRecipes.insert(saved, at: 0)
    }

    func unsave(_ saved: SavedRecipe) async throws {
        try await Services.deleteSavedRecipe(id: saved.id)
        savedRecipes.removeAll { $0.id == saved.id }
    }

    /// The saved copy of a generated recipe, if the user saved it (matched by title).
    func savedCopy(of recipe: Recipe) -> SavedRecipe? {
        savedRecipes.first { $0.recipe.title == recipe.title }
    }

    // MARK: Account

    func deleteAccount() async throws {
        try await Services.deleteAccount()
        session = nil
    }
}
