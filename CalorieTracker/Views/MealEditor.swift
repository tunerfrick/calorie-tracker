import SwiftData
import SwiftUI

/// What the editor was opened with: a new photo, a saved meal, or nothing.
struct MealDraft: Identifiable {
    let id = UUID()
    var image: UIImage?
    var meal: Meal?
}

struct MealEditor: View {
    let draft: MealDraft
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var date: Date
    @State private var items: [FoodItem]
    @State private var hint = ""
    @State private var footnote: String?
    @State private var lastHint: String?
    @State private var errorMessage: String?
    @State private var attempt = 0
    @State private var isEstimating = false
    private let photo: UIImage?

    init(draft: MealDraft) {
        self.draft = draft
        photo = draft.image ?? draft.meal?.photo.flatMap(UIImage.init)
        _name = State(initialValue: draft.meal?.name ?? "")
        _date = State(initialValue: draft.meal?.date ?? .now)
        _items = State(initialValue: draft.meal?.items ?? (draft.image == nil ? [FoodItem()] : []))
        // A new photo is estimated straight away; a saved meal only when asked.
        _attempt = State(initialValue: draft.image == nil ? 0 : 1)
    }

    private var savedItems: [FoodItem] {
        items.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty || $0.calories > 0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let photo { photoSection(photo) }

                Section {
                    TextField("Meal name", text: $name)
                    DatePicker("Eaten", selection: $date, in: ...Date.now)
                }

                Section {
                    ForEach($items) { ItemEditor(item: $0) }
                        .onDelete { items.remove(atOffsets: $0) }
                    Button("Add item", systemImage: "plus") { items.append(FoodItem()) }
                } header: {
                    Text("\(items.total(\.calories).whole) kcal total")
                } footer: {
                    if let footnote { Text(footnote) }
                }
            }
            .navigationTitle(draft.meal == nil ? "New meal" : "Edit meal")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(savedItems.isEmpty || isEstimating)
                }
            }
            .task(id: attempt) {
                if attempt > 0 { await estimate() }
            }
        }
    }

    private func photoSection(_ photo: UIImage) -> some View {
        Section {
            Image(uiImage: photo).resizable().scaledToFill()
                .frame(height: 200).frame(maxWidth: .infinity).clipped()
                .listRowInsets(EdgeInsets())
                .accessibilityLabel("Meal photo")
            if isEstimating {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Estimating calories…").foregroundStyle(.secondary)
                }
            } else {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                }
                TextField("Extra detail, e.g. cooked in ghee", text: $hint, axis: .vertical)
                Button(lastHint == nil ? "Estimate from photo" : "Estimate again", systemImage: "arrow.clockwise") { attempt += 1 }
                    // The same photo and details would only give the same answer.
                    .disabled(hint == lastHint && errorMessage == nil)
            }
        }
    }

    private func estimate() async {
        isEstimating = true
        errorMessage = nil
        defer { isEstimating = false }
        do {
            let engine = Estimator.current
            let asked = hint
            guard let jpeg = photo?.jpeg(maxSide: engine == .apple ? 1024 : 1568) else { throw EstimateError.unusable }
            let result = try await engine.estimate(jpeg: jpeg, hint: asked)
            items = result.items
            if name.isEmpty { name = result.mealName }
            lastHint = asked
            footnote = [
                result.range.map { "Likely range \($0.lowerBound.whole)–\($0.upperBound.whole) kcal." },
                result.note.isEmpty ? nil : result.note,
                "Photo estimates are approximate, so check portions and correct anything that looks off.",
            ].compactMap { $0 }.joined(separator: " ")
        } catch {
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }

    private func save() {
        let fallback = savedItems.first { !$0.name.isEmpty }?.name ?? "Meal"
        let title = name.trimmingCharacters(in: .whitespaces)
        let meal = draft.meal ?? Meal(date: date, name: "", items: [], photo: photo?.jpeg(maxSide: 800))
        meal.name = title.isEmpty ? fallback : title
        meal.date = date
        meal.items = savedItems
        if draft.meal == nil { context.insert(meal) }
        dismiss()
    }
}

private struct ItemEditor: View {
    @Binding var item: FoodItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Food", text: $item.name).font(.body.weight(.medium))
                NumberField(value: $item.calories, label: "Calories").frame(width: 70)
                Text("kcal").foregroundStyle(.secondary)
            }
            TextField("Portion", text: $item.portion).font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 14) {
                macro("Protein", $item.protein)
                macro("Carbs", $item.carbs)
                macro("Fat", $item.fat)
            }
            .font(.caption)
        }
        .padding(.vertical, 2)
    }

    private func macro(_ label: String, _ value: Binding<Double>) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary)
            NumberField(value: value, label: "\(label) grams")
            Text("g").foregroundStyle(.secondary)
        }
    }
}

/// Updates its value on every keystroke, so tapping Save mid-edit never loses a number.
private struct NumberField: View {
    @Binding var value: Double
    let label: String
    @State private var text: String

    init(value: Binding<Double>, label: String) {
        _value = value
        self.label = label
        let start = value.wrappedValue
        _text = State(initialValue: start == 0 ? "" : String(Int(start.rounded())))
    }

    var body: some View {
        TextField("0", text: $text)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .accessibilityLabel(label)
            .onChange(of: text) { _, new in
                value = max(0, Double(new.replacingOccurrences(of: ",", with: ".")) ?? 0)
            }
    }
}
