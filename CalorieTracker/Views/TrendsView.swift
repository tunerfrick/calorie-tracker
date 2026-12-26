import Charts
import SwiftData
import SwiftUI

struct TrendsView: View {
    @Environment(HealthStore.self) private var health
    @Query private var meals: [Meal]
    @AppStorage(Goal.calories) private var calorieGoal = Goal.defaultCalories
    @AppStorage(Goal.steps) private var stepGoal = Goal.defaultSteps
    @AppStorage(Goal.sleep) private var sleepGoal = Goal.defaultSleep

    var body: some View {
        let days = Calendar.current.lastSevenDays
        let logged = Dictionary(grouping: meals) { Calendar.current.startOfDay(for: $0.date) }
        let stats = Dictionary(health.week.map { ($0.date, $0) }) { $1 }
        NavigationStack {
            List {
                WeekChart(title: "Calories eaten", color: .food, goal: Double(calorieGoal),
                          points: days.map { ($0, logged[$0]?.flatMap(\.items).total(\.calories)) },
                          format: { "\($0.whole) kcal" })
                WeekChart(title: "Steps", color: .steps, goal: Double(stepGoal),
                          points: days.map { ($0, stats[$0]?.steps) }, format: \.whole)
                WeekChart(title: "Sleep", color: .sleep, goal: sleepGoal,
                          points: days.map { ($0, stats[$0]?.sleepHours) }, format: \.hoursAndMinutes)
            }
            .navigationTitle("Last 7 days")
            .refreshable { await health.refresh() }
        }
    }
}

private struct WeekChart: View {
    let title: String
    let color: Color
    let goal: Double
    let points: [(day: Date, value: Double?)]
    let format: (Double) -> String
    @State private var selected: Date?

    var body: some View {
        let known = points.compactMap(\.value)
        let picked = selected.flatMap { date in
            points.first { Calendar.current.isDate($0.day, inSameDayAs: date) }
        }
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                if let picked {
                    Text("\(picked.day.formatted(.dateTime.weekday(.wide))): \(picked.value.map(format) ?? "No data")")
                        .foregroundStyle(.secondary)
                } else if known.isEmpty {
                    Text("No data yet").foregroundStyle(.secondary)
                } else {
                    // Days without data are left out, so gaps don't drag the average down.
                    Text("Average \(format(known.reduce(0, +) / Double(known.count))) over \(known.count) \(known.count == 1 ? "day" : "days")")
                        .foregroundStyle(.secondary)
                }
                if !known.isEmpty { chart(picked: picked?.day) }
            }
            .padding(.vertical, 6)
        }
    }

    private func chart(picked: Date?) -> some View {
        Chart {
            ForEach(points, id: \.day) { point in
                BarMark(x: .value("Day", point.day, unit: .day), y: .value(title, point.value ?? 0), width: .fixed(22))
                    .foregroundStyle(color.opacity(picked == nil || picked == point.day ? 1 : 0.35))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                    .accessibilityLabel(point.day.formatted(.dateTime.weekday(.wide)))
                    .accessibilityValue(point.value.map(format) ?? "No data")
            }
            RuleMark(y: .value("Goal", goal))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .foregroundStyle(.secondary)
                .annotation(position: .top, alignment: .trailing, spacing: 2) {
                    Text("Goal").font(.caption2).foregroundStyle(.secondary)
                }
        }
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
            }
        }
        .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
        .frame(height: 150)
        .padding(.top, 8)
    }
}
