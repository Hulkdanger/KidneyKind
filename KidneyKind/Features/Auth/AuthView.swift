import SwiftUI

/// First screen. No onboarding — just sign in or create an account.
struct AuthView: View {
    private enum Mode: String, Hashable {
        case signIn = "Sign in"
        case signUp = "Create account"
    }

    private enum Field: Hashable {
        case email, password
    }

    @Environment(AppState.self) private var state

    @State private var mode: Mode = .signIn
    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var awaitingConfirmation = false
    @State private var confirmedEmail = ""

    @FocusState private var focusedField: Field?

    @State private var headerAppeared = false
    @State private var cardAppeared = false

    private var isEmailValid: Bool {
        !email.isEmpty && email.range(of: #"^\S+@\S+\.\S+$"#, options: .regularExpression) != nil
    }

    private var isPasswordValid: Bool {
        mode == .signIn ? !password.isEmpty : password.count >= 8
    }

    private var isFormValid: Bool { isEmailValid && isPasswordValid }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                header
                    .padding(.top, 56)
                    .opacity(headerAppeared ? 1 : 0)
                    .offset(y: headerAppeared ? 0 : 14)

                Group {
                    if awaitingConfirmation {
                        confirmationCard
                    } else {
                        formCard
                    }
                }
                .opacity(cardAppeared ? 1 : 0)
                .offset(y: cardAppeared ? 0 : 16)

                footer
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, Theme.screenPadding)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .toastOverlay()
        .onAppear {
            withAnimation(Theme.spring) { headerAppeared = true }
            withAnimation(Theme.spring.delay(0.12)) { cardAppeared = true }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Theme.brandSoft)
                    .frame(width: 88, height: 88)
                Image(systemName: "drop.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.brand)
            }
            VStack(spacing: 6) {
                Text("KidneyKind")
                    .font(Theme.display(36))
                    .foregroundStyle(Theme.ink)
                Text("Eat, drink and track with your kidneys in mind.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: Sign in / create account card

    private var formCard: some View {
        VStack(spacing: 18) {
            Picker("Mode", selection: $mode) {
                Text(Mode.signIn.rawValue).tag(Mode.signIn)
                Text(Mode.signUp.rawValue).tag(Mode.signUp)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("auth.toggleMode")
            .onChange(of: mode) { errorMessage = nil }

            if let errorMessage {
                errorBanner(errorMessage)
            }

            VStack(alignment: .leading, spacing: 6) {
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.emailAddress)
                    .focused($focusedField, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .password }
                    .authFieldStyle(isFocused: focusedField == .email)
                    .accessibilityIdentifier("auth.email")

                if !email.isEmpty && !isEmailValid {
                    Text("Enter a valid email address.")
                        .font(.caption)
                        .foregroundStyle(Theme.danger)
                        .padding(.leading, 4)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                SecureField("Password", text: $password)
                    .textContentType(mode == .signIn ? .password : .newPassword)
                    .focused($focusedField, equals: .password)
                    .submitLabel(.go)
                    .onSubmit { Task { await submit() } }
                    .authFieldStyle(isFocused: focusedField == .password)
                    .accessibilityIdentifier("auth.password")

                if mode == .signUp && !password.isEmpty && !isPasswordValid {
                    Text("Use at least 8 characters.")
                        .font(.caption)
                        .foregroundStyle(Theme.danger)
                        .padding(.leading, 4)
                }
            }

            PrimaryButton(title: mode.rawValue, isLoading: isLoading, isEnabled: isFormValid) {
                Task { await submit() }
            }
            .accessibilityIdentifier("auth.submit")
        }
        .card()
    }

    // MARK: Check-your-inbox card

    private var confirmationCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "envelope.badge.fill")
                .font(.system(size: 30))
                .foregroundStyle(Theme.brand)
            Text("Check your inbox")
                .font(Theme.display(22))
                .foregroundStyle(Theme.ink)
            Text("We sent a confirmation link to \(confirmedEmail). Tap it, then sign in.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
            PrimaryButton(title: "Back to sign in") {
                withAnimation(Theme.spring) {
                    awaitingConfirmation = false
                    mode = .signIn
                    password = ""
                }
            }
        }
        .card()
    }

    private func errorBanner(_ message: String) -> some View {
        Text(message)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.danger)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
    }

    private var footer: some View {
        Text("KidneyKind is not medical advice. Follow the targets your care team gave you.")
            .font(.caption)
            .foregroundStyle(Theme.inkMuted)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
    }

    // MARK: Actions

    private func submit() async {
        guard isFormValid, !isLoading else { return }
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }
        do {
            switch mode {
            case .signIn:
                try await state.signIn(email: email, password: password)
            case .signUp:
                let needsConfirm = try await state.signUp(email: email, password: password)
                if needsConfirm {
                    confirmedEmail = email
                    withAnimation(Theme.spring) { awaitingConfirmation = true }
                }
            }
        } catch {
            errorMessage = mapError(error)
        }
    }

    private func mapError(_ error: Error) -> String {
        let description = error.localizedDescription
        if description.localizedCaseInsensitiveContains("Invalid login credentials") {
            return "Email or password doesn't match."
        }
        return description
    }
}

// MARK: - Field styling

private struct AuthFieldStyle: ViewModifier {
    var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .font(.system(size: 16))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous)
                    .fill(Theme.paperDeep)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous)
                    .strokeBorder(isFocused ? Theme.brand : Theme.hairline, lineWidth: isFocused ? 1.5 : 1)
            )
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

private extension View {
    func authFieldStyle(isFocused: Bool) -> some View {
        modifier(AuthFieldStyle(isFocused: isFocused))
    }
}
