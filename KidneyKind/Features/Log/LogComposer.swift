import SwiftUI

/// The notepad's input bar, pinned above the keyboard. Keeps focus after a send so the user can keep logging.
struct LogComposer: View {
    @Environment(AppState.self) private var state
    /// Called as each entry is sent (the list scrolls to the top so the new card is visible).
    var onSend: () -> Void = {}

    @State private var text = ""
    @State private var sendCount = 0
    @FocusState private var focused: Bool

    private struct Quick: Identifiable {
        let text: String
        let nutrient: Nutrient
        var id: String { text }
    }

    private var quick: [Quick] {
        let water = state.usesOunces ? ["8 oz water", "16 oz water"] : ["250 ml water", "500 ml water"]
        return water.map { Quick(text: $0, nutrient: .fluid) } + [Quick(text: "Cup of coffee", nutrient: .caffeine)]
    }

    private var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(quick) { item in
                        Button {
                            log(item.text)
                        } label: {
                            Chip(text: item.text, color: item.nutrient.color, systemImage: item.nutrient.symbol)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
            }
            .scrollIndicators(.hidden)

            HStack(alignment: .bottom, spacing: 4) {
                TextField("Log anything… e.g. 16 oz water", text: $text, axis: .vertical)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1...4)
                    .submitLabel(.send)
                    .focused($focused)
                    .onSubmit(send)
                    // ponytail: a vertical-axis TextField turns Return into "\n" instead of onSubmit; a trailing newline means send.
                    .onChange(of: text) { _, new in
                        if new.hasSuffix("\n") { send() }
                    }
                    .accessibilityIdentifier("log.composer")
                    .padding(.leading, 18)
                    .padding(.vertical, 13)

                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(canSend ? Theme.brand : Theme.inkMuted.opacity(0.45))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(!canSend)
                .accessibilityIdentifier("log.send")
                .accessibilityLabel("Send")
                .padding(.trailing, 4)
                .padding(.bottom, 3)
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Theme.ink.opacity(0.08), radius: 16, y: 6)
            .padding(.horizontal, Theme.screenPadding)
        }
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background {
            LinearGradient(colors: [Theme.paper.opacity(0), Theme.paper.opacity(0.95)],
                           startPoint: .top, endPoint: .bottom)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: sendCount)
        // Leaving the tab (e.g. via the "Today so far" strip) must not leave the keyboard behind.
        .onChange(of: state.selectedTab) { _, tab in
            if tab != .log { focused = false }
        }
    }

    private func send() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        guard !trimmed.isEmpty else { return }
        log(trimmed)
    }

    private func log(_ entry: String) {
        sendCount += 1
        onSend()
        Task { await state.logEntry(entry) }
    }
}
