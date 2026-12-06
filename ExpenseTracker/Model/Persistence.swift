import Foundation
import SwiftData

enum Persistence {
    static let schema = Schema([Expense.self, IntentLog.self, LearnedMapping.self, MonthSettings.self, IncomeEntry.self, FixedCostItem.self])

    /// Shared container (default store in Application Support), used by the app and the intent.
    static let container: ModelContainer = {
        do {
            return try ModelContainer(for: schema)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    static func makeInMemoryContainer() throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
}
