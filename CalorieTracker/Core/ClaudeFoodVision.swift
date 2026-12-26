import Foundation

/// Sends a food photo to Claude. Optional: needs the user's own API key.
enum ClaudeFoodVision {
    static let model = "claude-opus-5-6"

    static func estimate(jpeg: Data, hint: String, apiKey: String) async throws -> FoodEstimate {
        guard !apiKey.isEmpty else { throw EstimateError.missingKey }
        let request = try makeRequest(jpeg: jpeg, hint: hint, apiKey: apiKey)
        let (data, response) = try await URLSession.shared.data(for: request)
        return try parse(data, status: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func makeRequest(jpeg: Data, hint: String, apiKey: String) throws -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        // If a safety check wrongly declines a photo, the API retries on another model.
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")

        var text = "Estimate the calories and macros in this meal."
        if !hint.isEmpty { text += "\nDetails from the person eating it: \(hint)" }

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "fallbacks": "default",
            "system": instructions,
            "output_config": [
                "effort": "medium",
                "format": ["type": "json_schema", "schema": schema],
            ],
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "image", "source": [
                        "type": "base64", "media_type": "image/jpeg",
                        "data": jpeg.base64EncodedString(),
                    ]],
                    ["type": "text", "text": text],
                ],
            ]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func parse(_ data: Data, status: Int) throws -> FoodEstimate {
        switch status {
        case 200: break
        case 401, 403: throw EstimateError.badKey
        case 429: throw EstimateError.rateLimited
        case 500...: throw EstimateError.busy
        default:
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            throw EstimateError.api(failure?.error.message ?? "Request failed (\(status)).")
        }
        // Any other stop reason (refusal, cut off, schema not matched) means partial output.
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
              reply.stop_reason == "end_turn",
              let json = reply.content.last(where: { $0.type == "text" })?.text,
              let answer = try? JSONDecoder().decode(Answer.self, from: Data(json.utf8))
        else { throw EstimateError.unusable }
        guard answer.contains_food, !answer.items.isEmpty else { throw EstimateError.noFood }
        let low = answer.calories_low, high = answer.calories_high
        return FoodEstimate(
            mealName: answer.meal_name,
            items: answer.items.map {
                FoodItem(name: $0.name, portion: $0.portion, calories: max(0, $0.calories),
                         protein: max(0, $0.protein_g), carbs: max(0, $0.carbs_g), fat: max(0, $0.fat_g))
            },
            range: low <= high ? low...high : nil, note: answer.note)
    }

    private struct Answer: Decodable {
        struct Item: Decodable {
            let name: String, portion: String
            let calories: Double, protein_g: Double, carbs_g: Double, fat_g: Double
        }
        let contains_food: Bool
        let meal_name: String
        let items: [Item]
        let calories_low: Double, calories_high: Double
        let note: String
    }

    private struct Reply: Decodable {
        struct Block: Decodable { let type: String; let text: String? }
        let content: [Block]
        let stop_reason: String?
    }

    private struct Failure: Decodable {
        struct Detail: Decodable { let message: String }
        let error: Detail
    }

    private static let instructions = """
    You estimate nutrition from food photos for a personal calorie log.
    List each distinct food or drink as its own item, with the portion you see in everyday units \
    plus approximate grams or millilitres. Judge size from plates, cutlery, hands and packaging. \
    Include likely cooking oil, butter, sauces and dressings, since these are the calories people miss. \
    If a nutrition label is readable, use its numbers. Give your most likely value for each item, \
    without padding it up or down. calories_low and calories_high are a realistic range for the whole meal. \
    In note, say in one short sentence what the estimate is least sure about. \
    Trust details the person gives over your own guess. \
    If the photo has no food or drink, set contains_food to false and return no items.
    """

    private static let schema: [String: Any] = {
        func object(_ properties: [String: Any]) -> [String: Any] {
            ["type": "object", "properties": properties,
             "required": properties.keys.sorted(), "additionalProperties": false]
        }
        let string = ["type": "string"], number = ["type": "number"]
        return object([
            "contains_food": ["type": "boolean"],
            "meal_name": string,
            "items": ["type": "array", "items": object([
                "name": string, "portion": string, "calories": number,
                "protein_g": number, "carbs_g": number, "fat_g": number,
            ])],
            "calories_low": number,
            "calories_high": number,
            "note": string,
        ])
    }()
}
