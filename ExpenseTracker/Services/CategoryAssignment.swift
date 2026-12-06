import Foundation
import SwiftData

enum CategoryAssignment {
    /// Sets the category manually and remembers it for future expenses of the same merchant.
    static func setManually(_ category: Category, for expense: Expense, in context: ModelContext) throws {
        expense.category = category.rawValue
        expense.categorySource = CategorySource.manual.rawValue
        let key = MerchantNormalizer.key(expense.merchantNormalized)
        let existing = try context.fetch(FetchDescriptor<LearnedMapping>(predicate: #Predicate { $0.merchantKey == key })).first
        if let existing {
            existing.category = category.rawValue
            existing.updatedAt = Date()
        } else {
            context.insert(LearnedMapping(merchantKey: key, category: category.rawValue))
        }
        try context.save()
    }

    /// Other expenses of the same merchant whose category differs and was not set manually.
    static func similarExpenses(to expense: Expense, category: Category, in context: ModelContext) throws -> [Expense] {
        let key = MerchantNormalizer.key(expense.merchantNormalized)
        let id = expense.id
        let all = try context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.id != id }))
        return all.filter {
            MerchantNormalizer.key($0.merchantNormalized) == key
                && $0.category != category.rawValue
                && $0.categorySource != CategorySource.manual.rawValue
        }
    }

    /// Applies the category to the given expenses (source .learned), skipping manually categorized ones.
    static func apply(_ category: Category, to expenses: [Expense], in context: ModelContext) throws {
        for e in expenses where e.categorySource != CategorySource.manual.rawValue {
            e.category = category.rawValue
            e.categorySource = CategorySource.learned.rawValue
        }
        try context.save()
    }
}
