import Foundation
import HealthKit
import Observation

extension Calendar {
    /// The start of each of the last seven days, ending with today.
    var lastSevenDays: [Date] {
        let today = startOfDay(for: .now)
        return (-6...0).compactMap { date(byAdding: .day, value: $0, to: today) }
    }
}

struct DayStats: Identifiable {
    let date: Date
    // nil means Health returned nothing, which is different from zero.
    var steps: Double?
    var activeCalories: Double?
    var exerciseMinutes: Double?
    var sleepHours: Double?
    var id: Date { date }
}

struct WorkoutSummary: Identifiable {
    let id: UUID
    let name: String
    let icon: String
    let start: Date
    let minutes: Double
    let calories: Double?
}

/// Reads steps, activity, workouts and sleep from Apple Health, where Apple Watch syncs them.
@MainActor @Observable
final class HealthStore {
    private(set) var week: [DayStats] = []
    private(set) var workouts: [WorkoutSummary] = []
    private(set) var needsPermission = false
    private(set) var errorMessage: String?

    let isAvailable = HKHealthStore.isHealthDataAvailable()
    private let store = HKHealthStore()

    private static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.appleExerciseTime), HKCategoryType(.sleepAnalysis), HKWorkoutType.workoutType(),
    ]

    var today: DayStats? { week.last.flatMap { Calendar.current.isDateInToday($0.date) ? $0 : nil } }

    func connect() async {
        do {
            try await store.requestAuthorization(toShare: [], read: Self.readTypes)
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refresh() async {
        guard isAvailable else { return }
        do {
            let status = try await store.statusForAuthorizationRequest(toShare: [], read: Self.readTypes)
            needsPermission = status == .shouldRequest
            guard !needsPermission else { return }

            let days = Calendar.current.lastSevenDays

            async let steps = dailyTotals(.stepCount, unit: .count(), from: days[0])
            async let energy = dailyTotals(.activeEnergyBurned, unit: .kilocalorie(), from: days[0])
            async let exercise = dailyTotals(.appleExerciseTime, unit: .minute(), from: days[0])
            async let sleep = sleepHours(from: days[0])
            async let recent = recentWorkouts(from: days[0])

            let (s, e, x, z, w) = try await (steps, energy, exercise, sleep, recent)
            week = days.map {
                DayStats(date: $0, steps: s[$0], activeCalories: e[$0], exerciseMinutes: x[$0], sleepHours: z[$0])
            }
            workouts = w
            errorMessage = nil
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Health's own statistics count steps once when both iPhone and Watch recorded them.
    private func dailyTotals(
        _ id: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date
    ) async throws -> [Date: Double] {
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(
                type: HKQuantityType(id), predicate: HKQuery.predicateForSamples(withStart: start, end: nil)),
            options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
        let result = try await query.result(for: store)
        return result.statistics().reduce(into: [:]) { totals, day in
            totals[day.startDate] = day.sumQuantity()?.doubleValue(for: unit)
        }
    }

    private func sleepHours(from start: Date) async throws -> [Date: Double] {
        let asleep = HKCategoryValueSleepAnalysis.predicateForSamples(
            equalTo: HKCategoryValueSleepAnalysis.allAsleepValues)
        let window = HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-6 * 3600), end: nil)
        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(
                type: HKCategoryType(.sleepAnalysis),
                predicate: NSCompoundPredicate(andPredicateWithSubpredicates: [asleep, window]))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = try await query.result(for: store)
        return SleepMath.hoursByDay(samples.map { DateInterval(start: $0.startDate, end: $0.endDate) })
    }

    private func recentWorkouts(from start: Date) async throws -> [WorkoutSummary] {
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)])
        return try await query.result(for: store).map { workout in
            let (name, icon) = Self.label(workout.workoutActivityType)
            return WorkoutSummary(
                id: workout.uuid, name: name, icon: icon, start: workout.startDate,
                minutes: workout.duration / 60,
                calories: workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
                    .sumQuantity()?.doubleValue(for: .kilocalorie()))
        }
    }

    private static func label(_ type: HKWorkoutActivityType) -> (String, String) {
        switch type {
        case .running: ("Run", "figure.run")
        case .walking: ("Walk", "figure.walk")
        case .cycling: ("Cycle", "figure.outdoor.cycle")
        case .swimming: ("Swim", "figure.pool.swim")
        case .hiking: ("Hike", "figure.hiking")
        case .yoga: ("Yoga", "figure.yoga")
        case .traditionalStrengthTraining, .functionalStrengthTraining: ("Strength", "figure.strengthtraining.traditional")
        case .highIntensityIntervalTraining: ("HIIT", "figure.highintensity.intervaltraining")
        case .rowing: ("Row", "figure.rower")
        case .elliptical: ("Elliptical", "figure.elliptical")
        case .cardioDance, .socialDance: ("Dance", "figure.dance")
        default: ("Workout", "figure.mixed.cardio")
        }
    }
}
