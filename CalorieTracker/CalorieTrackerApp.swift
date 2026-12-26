import SwiftData
import SwiftUI

@main
struct CalorieTrackerApp: App {
    @State private var health = HealthStore()

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Today", systemImage: "flame.fill") { TodayView() }
                Tab("Trends", systemImage: "chart.bar.fill") { TrendsView() }
                Tab("Settings", systemImage: "gearshape.fill") { SettingsView() }
            }
            .environment(health)
        }
        .modelContainer(for: Meal.self)
    }
}

/// Keys and defaults for the user's daily targets.
enum Goal {
    static let calories = "calorieGoal"
    static let steps = "stepGoal"
    static let sleep = "sleepGoalHours"
    static let defaultCalories = 2000
    static let defaultSteps = 8000
    static let defaultSleep = 8.0
}
