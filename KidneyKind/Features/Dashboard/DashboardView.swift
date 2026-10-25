import SwiftUI

/// Today: greeting, the fluid hero, four ring gauges, the week, and the latest entries.
struct DashboardView: View {
    @Environment(AppState.self) private var state
    @State private var appeared = false
    @State private var showLog = false

    private let ringNutrients: [Nutrient] = [.sodium, .potassium, .phosphorus, .caffeine]

    private var isPlaceholder: Bool { state.isLoading && state.entries.isEmpty }
    private var loggedToday: Bool { !state.entries(on: .now).isEmpty }
    private var recentEntries: [LogEntry] { Array(state.entries.prefix(3)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header.stagger(0, appeared)

                if isPlaceholder {
                    placeholders.stagger(1, appeared)
                } else {
                    FluidHero().stagger(1, appeared)
                    if !loggedToday { nudge.stagger(2, appeared) }
                    rings.stagger(3, appeared)
                    WeeklyChart().stagger(4, appeared)
                    recent.stagger(5, appeared)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 26)
            .padding(.bottom, 34)
        }
        .scrollIndicators(.hidden)
        .screenBackground()
        .refreshable { await state.refresh() }
        .toastOverlay()
        .sheet(isPresented: $showLog) { LogView() }
        .onAppear { appeared = true }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(greeting)
                    .font(Theme.display(30))
                    .foregroundStyle(Theme.ink)
                    // Shares the row with the Log pill and kidney: shrink a long name rather than cut it.
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(Theme.display(17, weight: .regular))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 8)
            logButton
            Kidney(kind: .red, height: 68, tilt: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 2)
    }

    /// Top-right entry to the notepad.
    private var logButton: some View {
        Button { showLog = true } label: {
            Label("Log", systemImage: "square.and.pencil")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.brand)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("log.open")
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        let part = hour < 12 ? "Good morning" : (hour < 18 ? "Good afternoon" : "Good evening")
        guard let first = state.profile?.displayName?
            .split(separator: " ").first.map(String.init), !first.isEmpty
        else { return part }
        return "\(part), \(first)"
    }

    // MARK: Sections

    private var nudge: some View {
        HStack(spacing: 10) {
            Text("Nothing logged yet today")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 6)
            Button { showLog = true } label: {
                Text("Log something")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.brand)
                    .fixedSize()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .frame(maxWidth: .infinity)
        .background(Theme.card.opacity(0.75), in: RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous)
                .stroke(Theme.hairline, lineWidth: 1)
        }
    }

    private var rings: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
            spacing: 14
        ) {
            ForEach(ringNutrients) { RingGauge(nutrient: $0) }
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent")
                    .font(Theme.display(20))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button { showLog = true } label: {
                    Text("See all")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.brand)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
            }

            if recentEntries.isEmpty {
                EmptyState(
                    kidney: .pink,
                    title: "No entries yet",
                    message: "Anything you type in the Log lands here."
                )
            } else {
                ForEach(recentEntries) { entry in
                    if entry.id != recentEntries.first?.id {
                        Divider().overlay(Theme.hairline)
                    }
                    row(entry)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func row(_ entry: LogEntry) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(entry.rawText)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(timeLabel(entry.loggedAt))
                    .font(.caption)
                    .foregroundStyle(Theme.inkMuted)
                    .fixedSize()
            }

            switch entry.status {
            case .pending:
                Text("Analyzing…")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .shimmer()
            case .failed:
                StatusPill(text: "Needs retry", color: Theme.warning)
            case .done:
                chips(entry)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chips(_ entry: LogEntry) -> some View {
        let shown = entry.nonZeroNutrients
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(shown.prefix(3)) { nutrient in
                    NutrientChip(nutrient: nutrient, text: state.formatted(entry[nutrient], nutrient))
                }
                if shown.count > 3 {
                    Chip(text: "+\(shown.count - 3)", color: Theme.inkSoft)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private func timeLabel(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.relative(presentation: .named))
    }

    private var placeholders: some View {
        VStack(spacing: 18) {
            ForEach([CGFloat(206), 214, 240], id: \.self) { height in
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(Theme.paperDeep)
                    .frame(height: height)
                    .shimmer()
            }
        }
    }
}

// MARK: - Entrance

private extension View {
    /// One staggered fade-and-rise, 60 ms apart.
    func stagger(_ index: Int, _ appeared: Bool) -> some View {
        opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 12)
            .animation(.easeOut(duration: 0.4).delay(Double(index) * 0.06), value: appeared)
    }
}
