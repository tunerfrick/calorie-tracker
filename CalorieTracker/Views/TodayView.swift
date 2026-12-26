import PhotosUI
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(HealthStore.self) private var health
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Meal.date, order: .reverse) private var allMeals: [Meal]
    @AppStorage(Goal.calories) private var calorieGoal = Goal.defaultCalories
    @AppStorage(Goal.steps) private var stepGoal = Goal.defaultSteps
    @AppStorage(Goal.sleep) private var sleepGoal = Goal.defaultSleep

    @State private var draft: MealDraft?
    @State private var showCamera = false
    @State private var captured: UIImage?
    @State private var showLibrary = false
    @State private var picked: PhotosPickerItem?
    @State private var photoFailed = false

    private var meals: [Meal] { allMeals.filter { Calendar.current.isDateInToday($0.date) } }

    var body: some View {
        NavigationStack {
            List {
                Section { CalorieSummary(items: meals.flatMap(\.items), goal: calorieGoal) }
                activitySection
                mealsSection
                if !health.workouts.isEmpty { workoutsSection }
            }
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Add meal", systemImage: "plus.circle.fill") { addButtons }
                }
            }
            .refreshable { await health.refresh() }
        }
        .task(id: scenePhase) {
            if scenePhase == .active { await health.refresh() }
        }
        .fullScreenCover(isPresented: $showCamera, onDismiss: openCaptured) {
            CameraPicker { captured = $0 }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $showLibrary, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    draft = MealDraft(image: image)
                } else {
                    photoFailed = true
                }
            }
        }
        .sheet(item: $draft) { MealEditor(draft: $0) }
        .alert("Couldn't open that photo", isPresented: $photoFailed) {}
    }

    @ViewBuilder private var addButtons: some View {
        if CameraPicker.isAvailable {
            Button("Take photo", systemImage: "camera") { showCamera = true }
        }
        Button("Choose photo", systemImage: "photo") { showLibrary = true }
        Button("Enter by hand", systemImage: "square.and.pencil") { draft = MealDraft() }
    }

    private func openCaptured() {
        guard let image = captured else { return }
        captured = nil
        draft = MealDraft(image: image)
    }

    private var activitySection: some View {
        Section {
            if !health.isAvailable {
                Text("Apple Health isn't available on this device.").foregroundStyle(.secondary)
            } else if health.needsPermission {
                VStack(alignment: .leading, spacing: 8) {
                    Text("See your steps, workouts and sleep here, including everything your Apple Watch records.")
                        .foregroundStyle(.secondary)
                    Button("Connect Apple Health") { Task { await health.connect() } }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                let day = health.today
                StatRow("Steps", icon: "shoeprints.fill", color: .steps,
                        value: day?.steps?.whole, detail: "of \(stepGoal.formatted())")
                StatRow("Sleep", icon: "bed.double.fill", color: .sleep,
                        value: day?.sleepHours?.hoursAndMinutes, detail: "of \(sleepGoal.hoursAndMinutes)")
                StatRow("Active calories", icon: "bolt.fill", color: .secondary,
                        value: day?.activeCalories?.whole, detail: "burned")
                StatRow("Exercise", icon: "figure.run", color: .secondary,
                        value: day?.exerciseMinutes?.whole, detail: "min")
            }
            if let error = health.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle").font(.footnote)
            }
        } header: {
            Text("Activity and sleep")
        } footer: {
            if health.today.map({ $0.steps == nil && $0.sleepHours == nil }) == true {
                Text("Nothing showing? Allow access in the Health app: your profile picture > Apps > Calorie Tracker.")
            }
        }
    }

    private var mealsSection: some View {
        Section("Meals") {
            if meals.isEmpty {
                Menu("Add your first meal today", systemImage: "camera") { addButtons }
            }
            ForEach(meals) { meal in
                Button { draft = MealDraft(meal: meal) } label: { MealRow(meal: meal) }
                    .tint(.primary)
            }
            .onDelete { offsets in
                offsets.map { meals[$0] }.forEach(context.delete)
            }
        }
    }

    private var workoutsSection: some View {
        Section("Workouts, last 7 days") {
            ForEach(health.workouts) { workout in
                HStack {
                    Label(workout.name, systemImage: workout.icon)
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text("\(workout.minutes.whole) min")
                            + Text(workout.calories.map { " · \($0.whole) kcal" } ?? "")
                        Text(workout.start, format: .dateTime.weekday().hour().minute())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

private struct CalorieSummary: View {
    let items: [FoodItem]
    let goal: Int

    var body: some View {
        let eaten = items.total(\.calories)
        let left = Double(goal) - eaten
        VStack(spacing: 16) {
            ZStack {
                Circle().stroke(Color.food.opacity(0.18), lineWidth: 16)
                Circle()
                    .trim(from: 0, to: min(1, eaten / Double(max(goal, 1))))
                    .stroke(Color.food, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.snappy, value: eaten)
                VStack(spacing: 2) {
                    Text(eaten.whole).font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("of \(goal.formatted()) kcal").foregroundStyle(.secondary)
                    Text(left >= 0 ? "\(left.whole) left" : "\((-left).whole) over").font(.subheadline.weight(.medium))
                }
            }
            .frame(width: 190, height: 190)
            .accessibilityElement(children: .combine)

            HStack {
                macro("Protein", items.total(\.protein))
                macro("Carbs", items.total(\.carbs))
                macro("Fat", items.total(\.fat))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private func macro(_ name: String, _ grams: Double) -> some View {
        VStack {
            Text("\(grams.whole) g").font(.headline)
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct StatRow: View {
    let title: String, icon: String, color: Color, value: String?, detail: String

    init(_ title: String, icon: String, color: Color, value: String?, detail: String) {
        self.title = title
        self.icon = icon
        self.color = color
        self.value = value
        self.detail = detail
    }

    var body: some View {
        HStack {
            Label { Text(title) } icon: { Image(systemName: icon).foregroundStyle(color) }
            Spacer()
            if let value {
                Text(value).fontWeight(.semibold) + Text(" \(detail)").foregroundStyle(.secondary)
            } else {
                Text("No data").foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MealRow: View {
    let meal: Meal

    var body: some View {
        HStack(spacing: 12) {
            if let photo = meal.photo, let image = UIImage(data: photo) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 8))
            }
            VStack(alignment: .leading) {
                Text(meal.name)
                Text(meal.date, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(meal.items.total(\.calories).whole) kcal").fontWeight(.semibold)
        }
    }
}
