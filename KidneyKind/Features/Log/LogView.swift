import SwiftUI

/// The notepad, presented from Today. Type anything, one entry per send; the numbers appear on the card a moment later.
struct LogView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var selected: LogEntry?
    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        ScrollViewReader { proxy in
            List {
                header.id("log.top")

                if state.isLoading && state.entries.isEmpty {
                    ForEach(0..<3, id: \.self) { _ in
                        LogPlaceholderCard().logRow()
                    }
                } else if state.entries.isEmpty {
                    EmptyState(kidney: .pink,
                               title: "Your notepad is empty",
                               message: "Type what you ate or drank — KidneyKind counts the fluid, sodium, potassium, phosphorus and caffeine for you.")
                        .padding(.top, 24)
                        .logRow()
                } else {
                    ForEach(state.entriesByDay) { day in
                        dayLabel(day.date).logRow(vertical: 12)
                        ForEach(day.entries) { entry in
                            LogEntryCard(entry: entry) { tapped(entry) }
                                .logRow()
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        Task { await state.delete(entry) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await state.refresh() }
            .animation(Theme.spring, value: state.entries)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                LogComposer {
                    withAnimation(Theme.spring) { proxy.scrollTo("log.top", anchor: .top) }
                }
            }
        }
        .screenBackground()
        .toastOverlay()
        .sheet(item: $selected) { entry in
            LogEntryDetail(id: entry.id, snapshot: entry)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Log").font(Theme.screenTitle).foregroundStyle(Theme.ink)
                    Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer(minLength: 8)
                Button("Done") { dismiss() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.brand)
                    .fixedSize()
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("log.close")
            }
            LogTodayStrip()
        }
        .padding(.top, 10)
        .logRow()
    }

    private func dayLabel(_ date: Date) -> some View {
        let title = calendar.isDateInToday(date) ? "Today"
            : calendar.isDateInYesterday(date) ? "Yesterday"
            : date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return HStack(spacing: 12) {
            Text(title).font(Theme.display(20)).foregroundStyle(Theme.ink)
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private func tapped(_ entry: LogEntry) {
        if entry.status == .failed {
            Task { await state.retry(entry) }
        } else {
            selected = entry
        }
    }
}

extension View {
    /// Transparent, separator-free List row with screen padding.
    func logRow(vertical: CGFloat = 7) -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: vertical, leading: Theme.screenPadding,
                                      bottom: vertical, trailing: Theme.screenPadding))
    }
}

// MARK: - Today strip

/// Five mini-bars of today's totals against the daily targets. Tapping closes the Log, back to Today.
struct LogTodayStrip: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let totals = state.todayTotals
        Button {
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Today so far").font(Theme.caption).foregroundStyle(Theme.inkMuted)
                    Spacer()
                    HStack(spacing: 3) {
                        Text("Today")
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.brand)
                }
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Nutrient.allCases) { nutrient in
                        miniBar(nutrient, totals: totals)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 14)
        }
        .buttonStyle(PressableButtonStyle())
        .animation(Theme.gaugeSpring, value: totals)
        .accessibilityHint("Closes the Log and shows Today")
    }

    private func miniBar(_ nutrient: Nutrient, totals: DayTotals) -> some View {
        let value = totals[nutrient]
        let over = state.isCeiling(nutrient) && value > state.limit(for: nutrient)
        return VStack(alignment: .leading, spacing: 5) {
            Text(state.formatted(value, nutrient))
                .font(Theme.numeral(12))
                .foregroundStyle(over ? Theme.danger : Theme.ink)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(nutrient.tint)
                    Capsule()
                        .fill(over ? Theme.danger : nutrient.color)
                        .frame(width: geo.size.width * min(state.progress(for: nutrient, in: totals), 1))
                }
            }
            .frame(height: 5)
            Text(nutrient.tag)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
