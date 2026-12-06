import Foundation
import SwiftData
@testable import ExpenseTracker

enum TestFixtures {
    /// Fixed-cost list the tests used when the app still seeded it (sum 692.12).
    static let fixedTemplate: [(String, String)] = [
        ("Rent", "410.00"),
        ("Health insurance", "140.00"),
        ("Spotify", "7.00"),
        ("Semester fee set aside", "80.00"),
        ("Phone & internet", "15.00"),
        ("Electricity", "30.00"),
        ("Rundfunkbeitrag (1/3)", "6.12"),
        ("Liability insurance", "4.00"),
    ]

    /// Income/budgets the app used to default to.
    static func applyLegacyAmounts(to defaults: AppDefaults) {
        defaults.income = 1000
        defaults.budgetGroceries = 180
        defaults.budgetLeisure = 60
        defaults.budgetHousehold = 40
    }

    static func insertFixedTemplate(into context: ModelContext) throws {
        for (i, item) in fixedTemplate.enumerated() {
            context.insert(FixedCostItem(name: item.0, amount: Decimal(string: item.1, locale: Locale(identifier: "en_US_POSIX")) ?? 0, order: i))
        }
        try context.save()
    }
}
