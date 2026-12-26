import Foundation
import FoundationModels
import ImageIO

/// Estimates calories with Apple's on-device model: free, private and offline.
@available(iOS 27.0, macOS 27.0, *)
enum AppleFoodVision {
    // Separate small questions, because the small on-device model is much more accurate at a food's calories
    // when asked about it by name than while it is also reading a photo. The app does the arithmetic.
    @Generable
    struct Portion {
        @Guide(description: "Specific food name, including how it is cooked")
        var name: String
        @Guide(description: "One serving in everyday units, such as cup, slice, piece or bowl")
        var unit: String
        @Guide(description: "How many of that unit are in the photo")
        var count: Double
        @Guide(description: "Weight in grams of one whole unit, judged from its size")
        var gramsPerUnit: Double
    }

    @Generable
    struct Plate {
        @Guide(description: "True only if food or drink is visible in the photo itself")
        var containsFood: Bool
        var mealName: String
        @Guide(.maximumCount(8))
        var portions: [Portion]
    }

    @Generable
    struct Amount {
        @Guide(description: "Number eaten, such as 0.5, 1 or 3")
        var count: Double
    }

    @Generable
    struct Nutrition {
        @Guide(description: "Calories in 100 g of this food")
        var caloriesPer100g: Double
        var proteinPer100g: Double
        var carbsPer100g: Double
        var fatPer100g: Double
    }

    static func estimate(jpeg: Data, hint: String) async throws -> FoodEstimate {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available: break
        case .unavailable(.deviceNotEligible): throw EstimateError.unsupportedDevice
        case .unavailable(.appleIntelligenceNotEnabled): throw EstimateError.intelligenceOff
        case .unavailable: throw EstimateError.modelNotReady
        }
        guard model.capabilities.contains(.vision) else { throw EstimateError.unsupportedDevice }
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw EstimateError.unusable }

        do {
            let plate = try await identify(image, model: model)
            guard plate.containsFood, !plate.portions.isEmpty else { throw EstimateError.noFood }
            var items: [FoodItem] = []
            for var portion in plate.portions {
                if !hint.isEmpty { portion.count = try await amount(of: portion, hint: hint, model: model) }
                items.append(item(portion, try await nutrition(of: portion.name, hint: hint, model: model)))
            }
            // Things that aren't food come back with no calories, but so does water, so keep mixed results.
            guard items.total(\.calories) > 0 else { throw EstimateError.noFood }
            return FoodEstimate(mealName: plate.mealName, items: items)
        } catch let error as LanguageModelError {
            if case .rateLimited = error { throw EstimateError.rateLimited }
            throw EstimateError.unusable
        }
    }

    // Greedy sampling gives the same photo the same answer every time.
    private static let options = GenerationOptions(samplingMode: .greedy)

    private static func identify(_ image: CGImage, model: SystemLanguageModel) async throws -> Plate {
        let session = LanguageModelSession(model: model, instructions: """
        You identify food in photos for a calorie log. \
        List each distinct food or drink you can see once, with a realistic portion size. \
        Judge weight from the food's size. For reference: small biscuit 10 g, large cookie 40 g, egg 50 g, \
        slice of bread 35 g, roti 40 g, samosa 80 g, slice of pizza 110 g, apple 180 g, chicken breast 150 g, \
        cup of cooked rice 160 g, bowl of dal or curry 200 g, glass of milk 250 g.
        """)
        return try await session.respond(generating: Plate.self, options: options) {
            "What food is in this photo, and how much?"
            Attachment(image)
        }.content
    }

    /// The person's note is applied after the photo is read, so it can't make the model see food that isn't there.
    private static func amount(of portion: Portion, hint: String, model: SystemLanguageModel) async throws -> Double {
        let session = LanguageModelSession(model: model, instructions: """
        You work out how much of a food someone ate. If their note gives no amount for this food, \
        answer with the number in the photo.
        """)
        return try await session.respond(
            to: "Food: \(portion.name). Number in the photo: \(portion.count) \(portion.unit). Their note: \"\(hint)\". How many did they eat?",
            generating: Amount.self, options: options).content.count
    }

    private static func nutrition(of food: String, hint: String, model: SystemLanguageModel) async throws -> Nutrition {
        let session = LanguageModelSession(model: model, instructions: """
        You estimate nutrition for a calorie log, using standard food composition values. \
        Dry, baked, fried and fatty foods are calorie-dense; watery foods are not.
        """)
        let detail = hint.isEmpty ? "" : " Preparation details, if relevant: \(hint)"
        return try await session.respond(
            to: "Nutrition for 100 g of \(food).\(detail)", generating: Nutrition.self, options: options).content
    }

    static func item(_ portion: Portion, _ nutrition: Nutrition) -> FoodItem {
        // Limits stop a wild model answer from wrecking the day's total. Pure fat is 900 kcal per 100 g.
        let count = min(max(portion.count, 0), 100)
        let grams = count * min(max(portion.gramsPerUnit, 0), 2000)
        func amount(_ per100g: Double, max limit: Double) -> Double { grams * min(max(per100g, 0), limit) / 100 }
        return FoodItem(
            name: portion.name,
            portion: "\(count.formatted(.number.precision(.fractionLength(0...2)))) × \(portion.unit), about \(Int(grams)) g",
            calories: amount(nutrition.caloriesPer100g, max: 900), protein: amount(nutrition.proteinPer100g, max: 100),
            carbs: amount(nutrition.carbsPer100g, max: 100), fat: amount(nutrition.fatPer100g, max: 100))
    }
}
