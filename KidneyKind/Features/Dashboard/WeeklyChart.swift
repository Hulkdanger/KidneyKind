import Charts
import SwiftUI

/// Seven-day bars for one nutrient, with the daily target as a dashed rule.
struct WeeklyChart: View {
    @Environment(AppState.self) private var state
    @State private var selected: Nutrient = .fluid

    private var days: [DayTotals] { state.lastSevenDays }
    private var target: Int { state.displayValue(state.limit(for: selected), selected) }
    private var metCount: Int { days.filter { state.metTarget(selected, on: $0) }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("This week")
                .font(Theme.display(20))
                .foregroundStyle(Theme.ink)

            picker
            chart

            Text("\(metCount) of 7 days \(state.isCeiling(selected) ? "under limit" : "reached goal")")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var picker: some View {
        HStack(spacing: 6) {
            ForEach(Nutrient.allCases) { nutrient in
                let isOn = nutrient == selected
                Button {
                    selected = nutrient
                } label: {
                    Text(nutrient.tag)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(isOn ? .white : Theme.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isOn ? nutrient.color : Theme.paperDeep.opacity(0.7), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(nutrient.label)
            }
        }
        .animation(Theme.spring, value: selected)
    }

    private var chart: some View {
        Chart {
            ForEach(days, id: \.date) { day in
                BarMark(
                    x: .value("Day", day.date, unit: .day),
                    y: .value(selected.label, state.displayValue(day[selected], selected))
                )
                .foregroundStyle(barColor(day))
                .cornerRadius(6)
            }
            RuleMark(y: .value("Target", target))
                .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                .foregroundStyle(Theme.inkMuted.opacity(0.9))
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow))
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Theme.hairline)
                AxisValueLabel()
                    .font(.caption)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .frame(height: 160)
        .animation(Theme.spring, value: selected)
        .animation(Theme.spring, value: state.entries)
    }

    private func barColor(_ day: DayTotals) -> Color {
        let isToday = Calendar.current.isDateInToday(day.date)
        // Today is still in progress: an aim-for nutrient (unrestricted fluid) isn't "missed" yet.
        let missed = !state.metTarget(selected, on: day) && !(isToday && !state.isCeiling(selected))
        let base = missed ? Theme.danger : selected.color
        return base.opacity(isToday ? 0.95 : 0.5)
    }
}
