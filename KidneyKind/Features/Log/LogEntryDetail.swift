import SwiftUI

/// Everything the AI counted for one entry. Reads the live entry from AppState so a retry updates in place.
struct LogEntryDetail: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    let snapshot: LogEntry

    private var live: LogEntry { state.entries.first { $0.id == id } ?? snapshot }

    var body: some View {
        let entry = live
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.rawText).font(Theme.display(24)).foregroundStyle(Theme.ink)
                    Text(entry.loggedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                }
                .padding(.top, 8)

                switch entry.status {
                case .pending: pending
                case .failed: failed(entry)
                case .done: counted(entry)
                }

                if entry.status == .done, let note = entry.aiNote, !note.isEmpty {
                    noteCard(note)
                }

                Button(role: .destructive) {
                    dismiss()
                    Task { await state.delete(entry) }
                } label: {
                    Label("Delete entry", systemImage: "trash")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                }
                .foregroundStyle(Theme.danger)
                .background(Theme.danger.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .buttonStyle(PressableButtonStyle())
                .padding(.top, 6)
            }
            .padding(Theme.screenPadding)
        }
        .screenBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var pending: some View {
        VStack(alignment: .leading, spacing: 10) {
            LogShimmerCapsules()
            Text("Analyzing…").font(Theme.caption).foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func failed(_ entry: LogEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            StatusPill(text: "Couldn't analyze", color: Theme.warning)
            if let note = entry.aiNote, !note.isEmpty {
                Text(note).font(.body).foregroundStyle(Theme.inkSoft)
            }
            PrimaryButton(title: "Try again", systemImage: "arrow.clockwise") {
                Task { await state.retry(entry) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func counted(_ entry: LogEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if entry.items.isEmpty {
                Text("Nothing to count").font(.body).foregroundStyle(Theme.inkMuted)
            } else {
                ForEach(Array(entry.items.enumerated()), id: \.offset) { index, item in
                    if index > 0 { hairline }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.name).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                            Spacer()
                            Text(item.quantity).font(.subheadline).foregroundStyle(Theme.inkSoft)
                        }
                        values { item[$0] }
                    }
                    .padding(.vertical, 12)
                }
                if entry.items.count > 1 {
                    hairline
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Total").font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                        values { entry[$0] }
                    }
                    .padding(.vertical, 12)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var hairline: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }

    /// Five small amounts in nutrient colours; zeros dimmed.
    private func values(_ amount: @escaping (Nutrient) -> Int) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(Nutrient.allCases) { nutrient in
                let value = amount(nutrient)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.formatted(value, nutrient))
                        .font(Theme.numeral(14))
                        .foregroundStyle(value == 0 ? Theme.inkMuted.opacity(0.6) : nutrient.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(nutrient.tag)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(value == 0 ? Theme.inkMuted.opacity(0.6) : Theme.inkMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func noteCard(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.brand)
                .padding(.top, 2)
            Text(note).font(.body).foregroundStyle(Theme.brandDeep)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.brandSoft, in: RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
    }
}
