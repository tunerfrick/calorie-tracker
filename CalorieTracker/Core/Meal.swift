import Foundation
import SwiftData

struct FoodItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var name = ""
    var portion = ""
    var calories = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0
}

@Model
final class Meal {
    var date: Date
    var name: String
    var items: [FoodItem]
    @Attribute(.externalStorage) var photo: Data?

    init(date: Date, name: String, items: [FoodItem], photo: Data?) {
        self.date = date
        self.name = name
        self.items = items
        self.photo = photo
    }
}

extension Sequence where Element == FoodItem {
    func total(_ key: KeyPath<FoodItem, Double>) -> Double {
        reduce(0) { $0 + $1[keyPath: key] }
    }
}
