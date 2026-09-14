import SwiftUI

/// One notepad entry: the raw text, its time, and whatever the AI has counted so far.
/// Tap opens the detail sheet, or retries when the analysis failed.
struct LogEntryCard: View {
    @Environment(AppState.self) private var state
    let entry: LogEntry
    var onTap: () -> Void
    @State private var chipsIn: Bool

    init(entry: LogEntry, onTap: @escaping () -> Void) {
        self.entry = entry
        self.onTap = onTap
        _chipsIn = State(initialValue: entry.status == .done)
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(entry.rawText)
                        .font(.body)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(entry.loggedAt.formatted(date: .omitted, time: .shortened))
                        .font(Theme.caption)
                        .foregroundStyle(Theme.inkMuted)
                        .fixedSize()
                }
                Rectangle().fill(Theme.hairline).frame(height: 1)
                switch entry.status {
                case .pending: pending
                case .done: done
                case .failed: failed
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("log.entry.\(entry.id.uuidString)")
        .onChange(of: entry.status) { _, status in
            withAnimation(Theme.spring) { chipsIn = status == .done }
        }
        .sensoryFeedback(trigger: entry.status) { _, status in
            switch status {
            case .done: return .success
            case .failed: return .warning
            case .pending: return nil
            }
        }
    }

    private var pending: some View {
        VStack(alignment: .leading, spacing: 8) {
            LogShimmerCapsules()
            Text("Analyzing…").font(Theme.caption).foregroundStyle(Theme.inkMuted)
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 8) {
            let nutrients = entry.nonZeroNutrients
            if nutrients.isEmpty {
                Text("Nothing to count").font(Theme.caption).foregroundStyle(Theme.inkMuted)
            } else {
                LogFlowLayout(spacing: 8) {
                    ForEach(nutrients) { nutrient in
                        NutrientChip(nutrient: nutrient, text: state.formatted(entry[nutrient], nutrient))
                    }
                }
                .scaleEffect(chipsIn ? 1 : 0.85, anchor: .leading)
                .opacity(chipsIn ? 1 : 0)
            }
            if let note = entry.aiNote, !note.isEmpty {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    private var failed: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatusPill(text: "Couldn't analyze", color: Theme.warning)
            if let note = entry.aiNote, !note.isEmpty {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.leading)
            }
            Label("Tap to retry", systemImage: "arrow.clockwise")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.brand)
        }
    }
}

// MARK: - Pieces

/// Three shimmering capsules standing in for chips that aren't counted yet.
struct LogShimmerCapsules: View {
    var body: some View {
        HStack(spacing: 8) {
            ForEach([84, 68, 96], id: \.self) { width in
                Capsule()
                    .fill(Theme.paperDeep)
                    .frame(width: CGFloat(width), height: 28)
                    .shimmer()
            }
        }
    }
}

/// Card-shaped placeholder shown while the log loads for the first time.
struct LogPlaceholderCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Theme.paperDeep)
                .frame(width: 210, height: 16)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Theme.paperDeep)
                .frame(width: 120, height: 12)
            LogShimmerCapsules()
        }
        .shimmer()
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Left-to-right flow that wraps onto new lines. Used for nutrient chips.
struct LogFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(for: subviews, in: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? (frames.map(\.maxX).max() ?? 0),
                      height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(for: subviews, in: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: .unspecified)
        }
    }

    private func frames(for subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return frames
    }
}
