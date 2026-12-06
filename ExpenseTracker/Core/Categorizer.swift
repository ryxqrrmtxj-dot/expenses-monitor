import Foundation

enum Categorizer {
    /// Priority: learned (by key) -> rule -> ai hook -> uncategorized. Never prompts the user.
    static func categorize(
        normalized: String,
        learned: (String) -> Category?,
        rules: CategoryRules,
        ai: ((String) async -> Category?)? = nil
    ) async -> (Category, CategorySource) {
        if let c = learned(MerchantNormalizer.key(normalized)) { return (c, .learned) }
        if let c = rules.match(normalized) { return (c, .rule) }
        if let ai, let c = await ai(normalized) { return (c, .ai) }
        return (.uncategorized, .default)
    }
}
