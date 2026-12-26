import SwiftUI

struct SettingsView: View {
    @AppStorage(Goal.calories) private var calorieGoal = Goal.defaultCalories
    @AppStorage(Goal.steps) private var stepGoal = Goal.defaultSteps
    @AppStorage(Goal.sleep) private var sleepGoal = Goal.defaultSleep
    @AppStorage(Estimator.storageKey) private var estimator = Estimator.apple
    @State private var key = ""
    @State private var hasKey = !Keychain.apiKey.isEmpty
    @State private var keyFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Daily goals") {
                    Stepper("Calories: \(calorieGoal.formatted()) kcal", value: $calorieGoal, in: 1000...6000, step: 50)
                    Stepper("Steps: \(stepGoal.formatted())", value: $stepGoal, in: 1000...40000, step: 500)
                    Stepper("Sleep: \(sleepGoal.hoursAndMinutes)", value: $sleepGoal, in: 4...12, step: 0.25)
                }
                Section {
                    Picker("Estimate with", selection: $estimator) {
                        ForEach(Estimator.allCases) { Text($0.name).tag($0) }
                    }
                    if estimator == .claude { keyRows }
                } header: {
                    Text("Photo estimates")
                } footer: {
                    Text(estimator == .apple
                        ? "Runs on your iPhone, so photos never leave it. Needs iOS 27 and Apple Intelligence."
                        : "Create a key at platform.claude.com; each estimate uses your API credit. The key stays in this iPhone's Keychain. Meal photos are sent to Anthropic; your health data is not.")
                }
            }
            .navigationTitle("Settings")
            .alert("Couldn't update the key", isPresented: $keyFailed) {}
        }
    }

    @ViewBuilder private var keyRows: some View {
        if hasKey {
            Label("Key saved", systemImage: "checkmark.circle.fill")
            Button("Remove key", role: .destructive) { store("") }
        } else {
            let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            SecureField("Claude API key", text: $key)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Save key") { store(trimmedKey) }
                .disabled(trimmedKey.isEmpty)
        }
    }

    private func store(_ value: String) {
        keyFailed = !Keychain.save(value)
        hasKey = !Keychain.apiKey.isEmpty
        if !keyFailed { key = "" }
    }
}
