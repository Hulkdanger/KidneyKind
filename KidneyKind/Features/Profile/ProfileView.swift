import SwiftUI

/// Settings: identity, daily targets, about, account.
struct ProfileView: View {
    @Environment(AppState.self) private var state

    /// Local edit buffer. Synced from `state.profile` in `.onAppear`/`.onChange` while not dirty;
    /// the placeholder id is only ever used before the real profile has loaded.
    @State private var draft = Profile(id: UUID())
    @State private var isSaving = false
    @State private var saveSucceeded = false
    @State private var showDeleteConfirm = false

    private var isDirty: Bool { state.profile != draft }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                HStack(alignment: .center) {
                    Text("Profile")
                        .font(Theme.display(30))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Kidney(kind: .pink, height: 60, tilt: -8)
                }
                .padding(.top, 8)

                identityCard

                if state.profile != nil {
                    targetsCard
                } else {
                    loadingPlaceholder
                }

                aboutCard
                accountCard
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .toastOverlay()
        .sensoryFeedback(.success, trigger: saveSucceeded)
        .onAppear {
            if let profile = state.profile { draft = profile }
        }
        .onChange(of: state.profile) { oldValue, newValue in
            guard let newValue else { return }
            // Only adopt the fresh value if the draft hasn't diverged from what we last synced —
            // otherwise we'd clobber an in-progress edit.
            if oldValue == nil || draft == oldValue {
                draft = newValue
            }
        }
    }

    // MARK: Identity

    private var identityCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.brandSoft)
                Text(avatarInitial)
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.brand)
            }
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                TextField("Your name", text: displayNameBinding)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(state.email ?? "")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var avatarInitial: String {
        let name = draft.displayName?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        guard let first = (name ?? state.email)?.first else { return "?" }
        return String(first).uppercased()
    }

    private var displayNameBinding: Binding<String> {
        Binding(get: { draft.displayName ?? "" }, set: { draft.displayName = $0 })
    }

    // MARK: Daily targets

    private var targetsCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeader(title: "Daily targets", subtitle: "Set these to what your care team recommends.")

            VStack(spacing: 16) {
                ForEach(Nutrient.allCases) { nutrient in
                    targetRow(nutrient)
                    if nutrient == .fluid { fluidExtras }
                }
            }

            if isDirty {
                PrimaryButton(title: "Save targets", isLoading: isSaving) {
                    Task { await save() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func targetRow(_ nutrient: Nutrient) -> some View {
        Stepper(value: limitBinding(nutrient), in: range(for: nutrient), step: step(for: nutrient)) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(nutrient.tint)
                    Image(systemName: nutrient.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(nutrient.color)
                }
                .frame(width: 30, height: 30)

                Text(nutrient.label)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Spacer(minLength: 6)

                // The number always wins the space fight; a long label scales down instead.
                Text(state.formatted(draft[limit: nutrient], nutrient))
                    .font(Theme.numeral(15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(1)
                    .contentTransition(.numericText())
                    .animation(Theme.spring, value: draft[limit: nutrient])
            }
        }
        .padding(.vertical, 4)
    }

    private var fluidExtras: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("I'm on a fluid restriction", isOn: $draft.fluidRestricted)
            Text("When on, fluid becomes a limit to stay under instead of a goal to reach.")
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)

            Toggle("Show fluid in ounces", isOn: usesOuncesBinding)
                .padding(.top, 6)
        }
        .padding(.vertical, 6)
    }

    private var usesOuncesBinding: Binding<Bool> {
        Binding(get: { state.usesOunces }, set: { state.usesOunces = $0 })
    }

    private func limitBinding(_ nutrient: Nutrient) -> Binding<Int> {
        Binding(get: { draft[limit: nutrient] }, set: { draft[limit: nutrient] = $0 })
    }

    private func step(for nutrient: Nutrient) -> Int {
        switch nutrient {
        case .fluid: state.usesOunces ? 120 : 100   // 4 oz ≈ 118.3 ml, rounded to the nearest 10 ml
        case .sodium, .potassium, .phosphorus: 100
        case .caffeine: 25
        }
    }

    private func range(for nutrient: Nutrient) -> ClosedRange<Int> {
        switch nutrient {
        case .fluid: 500...5000
        case .sodium, .potassium, .phosphorus: 300...5000
        case .caffeine: 0...600
        }
    }

    private var loadingPlaceholder: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Loading profile…")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .card()
    }

    // MARK: About

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("About KidneyKind")
                .font(Theme.cardTitle)
                .foregroundStyle(Theme.ink)
            Text("KidneyKind is not medical advice. Follow the targets your care team gave you.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
            Text("Nutrition estimates are AI-generated from typical values and can be off; weigh what matters.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
            HStack(spacing: 16) {
                Link("Privacy Policy", destination: Config.privacyURL)
                Link("Terms of Use", destination: Config.termsURL)
                Link("Support", destination: Config.supportURL)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.brand)
            .padding(.top, 4)
            Text("Version \(appVersion)")
                .font(.caption)
                .foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    // MARK: Account

    private var accountCard: some View {
        VStack(spacing: 12) {
            Button {
                Task { await state.signOut() }
            } label: {
                Text("Sign out")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Theme.paperDeep, in: RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier("profile.signOut")

            Button(role: .destructive) {
                showDeleteConfirm = true
            } label: {
                Text("Delete account")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier("profile.deleteAccount")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .confirmationDialog(
            "This permanently deletes your account and all your logs.",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete account", role: .destructive) {
                Task { await deleteAccount() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Actions

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await state.updateProfile(draft)
            saveSucceeded.toggle()
            state.toast = "Targets saved"
        } catch {
            state.toast = error.localizedDescription
        }
    }

    private func deleteAccount() async {
        do {
            try await state.deleteAccount()
        } catch {
            state.toast = error.localizedDescription
        }
    }
}
