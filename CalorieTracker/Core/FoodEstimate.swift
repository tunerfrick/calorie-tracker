import Foundation

/// An itemised calorie estimate, whichever AI produced it.
struct FoodEstimate: Equatable {
    var mealName: String
    var items: [FoodItem]
    var range: ClosedRange<Double>?
    var note = ""
}

/// Which AI estimates calories from photos.
enum Estimator: String, CaseIterable, Identifiable {
    case apple, claude

    static let storageKey = "photoEstimator"
    static var current: Estimator {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Estimator.init) ?? .apple
    }

    var id: Self { self }
    var name: String { self == .apple ? "Apple (free)" : "Claude" }

    func estimate(jpeg: Data, hint: String) async throws -> FoodEstimate {
        let hint = hint.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .claude:
            return try await ClaudeFoodVision.estimate(jpeg: jpeg, hint: hint, apiKey: Keychain.apiKey)
        case .apple:
            guard #available(iOS 27.0, macOS 27.0, *) else { throw EstimateError.needsNewerSystem }
            return try await AppleFoodVision.estimate(jpeg: jpeg, hint: hint)
        }
    }
}

enum EstimateError: LocalizedError, Equatable {
    case needsNewerSystem, unsupportedDevice, intelligenceOff, modelNotReady
    case missingKey, badKey, rateLimited, busy, noFood, unusable
    case api(String)

    var errorDescription: String? {
        switch self {
        case .needsNewerSystem: "Free photo estimates need iOS 27. Update your iPhone, or switch to Claude in Settings."
        case .unsupportedDevice: "This device doesn't support Apple's AI. Enter items by hand, or switch to Claude in Settings."
        case .intelligenceOff: "Turn on Apple Intelligence in the iPhone's Settings app to estimate from photos."
        case .modelNotReady: "Apple's AI is still downloading. Try again later on Wi-Fi."
        case .missingKey: "Add your Claude API key in Settings, or switch to Apple's free estimates."
        case .badKey: "Claude rejected the API key. Check it in Settings."
        case .rateLimited: "Too many requests right now. Wait a minute and try again."
        case .busy: "Claude is busy. Try again in a moment."
        case .noFood: "No food found in this photo. Try another, or add items by hand."
        case .unusable: "Couldn't get a usable estimate. Try again, or add items by hand."
        case .api(let message): message
        }
    }
}
