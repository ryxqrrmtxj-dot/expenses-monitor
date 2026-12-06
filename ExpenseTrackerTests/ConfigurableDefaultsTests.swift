import Testing
import Foundation
import SwiftData
@testable import ExpenseTracker

private func freshDefaults() -> AppDefaults {
    AppDefaults(store: UserDefaults(suiteName: "cfg-\(UUID().uuidString)") ?? .standard)
}

private func usdAndEur() -> [Expense] {
    let date = MonthKey.startDate("2026-12").addingTimeInterval(86400)
    return [
        Expense(date: date, merchant: "a", merchantNormalized: "a", amount: 20, currency: "USD", category: Category.groceries.rawValue),
        Expense(date: date, merchant: "b", merchantNormalized: "b", amount: 7, currency: "EUR", category: Category.groceries.rawValue),
    ]
}

struct ConfigurableDefaultsTests {
    @Test func baseCurrencyDecidesWhatCounts() {
        let settings = MonthSettings(monthKey: "2026-12")
        let usd = MonthCalculator.summary(expenses: usdAndEur(), incomeEntries: [], settings: settings, baseCurrency: "USD")
        #expect(usd.totalExpenses == 20)
        let eur = MonthCalculator.summary(expenses: usdAndEur(), incomeEntries: [], settings: settings, baseCurrency: "EUR")
        #expect(eur.totalExpenses == 7)
    }

    @Test func baseCurrencyIsStoredUppercased() {
        let d = freshDefaults()
        #expect(d.baseCurrency == "EUR")
        d.baseCurrency = "usd"
        #expect(d.baseCurrency == "USD")
    }

    @Test func warningThresholdIsConfigurable() {
        #expect(MonthCalculator.status(category: .groceries, budget: 100, spent: 50, warningThreshold: Decimal(string: "0.5") ?? 0) == .warning)
        #expect(MonthCalculator.status(category: .groceries, budget: 100, spent: 49, warningThreshold: Decimal(string: "0.5") ?? 0) == .ok)
    }

    @Test func alertPlannerUsesThreshold() {
        let rows = [CategoryRow(category: .groceries, budget: 100, spent: 50, status: .ok)]
        let half = Decimal(string: "0.5") ?? 0
        let r = BudgetAlertPlanner.plan(monthKey: "2026-12", rows: rows, fired: [], warningThreshold: half)
        #expect(r.alerts.count == 1 && r.alerts[0].level == .warning)
        #expect(BudgetAlertPlanner.plan(monthKey: "2026-12", rows: rows, fired: []).alerts.isEmpty)
    }

    @Test func warningThresholdIsClamped() {
        let d = freshDefaults()
        #expect(d.warningThreshold == Decimal(string: "0.8"))
        d.warningThreshold = 5
        #expect(d.warningThreshold == 1)
    }

    @Test func legacyMigrationKeepsOldValuesForExistingInstall() {
        let d = freshDefaults()
        #expect(d.income == 0 && d.budgetGroceries == 0)
        d.fixedSeeded = true
        d.migrateLegacyDefaultsIfNeeded()
        #expect(d.income == 1000 && d.budgetGroceries == 180 && d.budgetLeisure == 60 && d.budgetHousehold == 40)
    }

    @Test func legacyMigrationKeepsExistingValues() {
        let d = freshDefaults()
        d.fixedSeeded = true
        d.income = 2000
        d.migrateLegacyDefaultsIfNeeded()
        #expect(d.income == 2000 && d.budgetGroceries == 180)
    }

    @Test func legacyMigrationSkipsNewInstall() {
        let d = freshDefaults()
        d.migrateLegacyDefaultsIfNeeded()
        #expect(d.store.bool(forKey: "legacyDefaultsMigrated"))
        d.fixedSeeded = true // first launch finished; a later launch must not migrate
        d.migrateLegacyDefaultsIfNeeded()
        #expect(d.income == 0 && d.budgetGroceries == 0 && d.budgetLeisure == 0 && d.budgetHousehold == 0)
    }

    @Test @MainActor func newInstallSeedsNoFixedItems() throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let defaults = freshDefaults()
        defaults.firstUseMonth = "2026-12"
        let service = MonthService(context: context, defaults: defaults, now: { MonthKey.startDate("2026-12") })
        try service.ensureMonth("2026-12")
        #expect(try context.fetchCount(FetchDescriptor<FixedCostItem>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 0)
    }
}
