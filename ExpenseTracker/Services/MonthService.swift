import Foundation
import SwiftData

struct MonthService {
    let context: ModelContext
    var defaults: AppDefaults = .standard
    var now: () -> Date = { Date() }

    var currentKey: String { MonthKey.key(for: now()) }

    /// Marks first use as done. New installs start with an empty fixed-cost list.
    func seedFixedItemsIfNeeded() throws {
        defaults.fixedSeeded = true
    }

    /// "yyyy-MM" of the first use: stored, else month of the oldest expense, else the current month.
    func firstUseMonth() throws -> String {
        if let stored = defaults.firstUseMonth { return stored }
        var descriptor = FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date)])
        descriptor.fetchLimit = 1
        let key = try context.fetch(descriptor).first.map { MonthKey.key(for: $0.date) } ?? currentKey
        defaults.firstUseMonth = key
        return key
    }

    /// Creates the month's settings and fixed expenses if missing. Returns nil for months before first use.
    @discardableResult
    func ensureMonth(_ key: String) throws -> MonthSettings? {
        defaults.migrateLegacyDefaultsIfNeeded()
        try seedFixedItemsIfNeeded()
        guard key >= (try firstUseMonth()) else { return nil }
        let settings = try fetchSettings(key) ?? {
            let s = MonthSettings(monthKey: key, income: defaults.income, budgetGroceries: defaults.budgetGroceries,
                                  budgetLeisure: defaults.budgetLeisure, budgetHousehold: defaults.budgetHousehold)
            context.insert(s)
            return s
        }()
        if !settings.fixedGenerated { try generateFixed(for: settings) }
        try context.save()
        return settings
    }

    func fetchSettings(_ key: String) throws -> MonthSettings? {
        try context.fetch(FetchDescriptor<MonthSettings>(predicate: #Predicate { $0.monthKey == key })).first
    }

    /// The month's summary, fetching only that month's rows.
    func summary(for settings: MonthSettings) throws -> MonthSummary {
        let start = MonthKey.startDate(settings.monthKey)
        let end = MonthKey.startDate(MonthKey.adding(1, to: settings.monthKey))
        let expenses = try context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.date >= start && $0.date < end }))
        let income = try context.fetch(FetchDescriptor<IncomeEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))
        return MonthCalculator.summary(expenses: expenses, incomeEntries: income, settings: settings)
    }

    private func generateFixed(for settings: MonthSettings) throws {
        let items = try context.fetch(FetchDescriptor<FixedCostItem>(sortBy: [SortDescriptor(\.order)]))
        let date = MonthKey.startDate(settings.monthKey)
        for item in items {
            context.insert(Expense(
                date: date, merchant: item.name, merchantNormalized: item.name, amount: item.amount,
                category: Category.fixed.rawValue, categorySource: CategorySource.manual.rawValue,
                rawInput: "fixed template", isFixed: true
            ))
        }
        settings.fixedGenerated = true
    }

    private func currentAndFutureSettings() throws -> [MonthSettings] {
        let cutoff = currentKey
        return try context.fetch(FetchDescriptor<MonthSettings>()).filter { $0.monthKey >= cutoff }
    }

    /// Default income/budget changes apply to the current and already-materialized future months.
    func applyDefaultsChange() throws {
        for s in try currentAndFutureSettings() {
            s.income = defaults.income
            s.budgetGroceries = defaults.budgetGroceries
            s.budgetLeisure = defaults.budgetLeisure
            s.budgetHousehold = defaults.budgetHousehold
        }
        try context.save()
    }

    /// Template changes: regenerate fixed expenses of the current and materialized future months.
    func applyTemplateChange() throws {
        let months = try currentAndFutureSettings()
        guard !months.isEmpty else { return }
        let keys = Set(months.map(\.monthKey))
        let fixed = try context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.isFixed == true }))
        for e in fixed where keys.contains(MonthKey.key(for: e.date)) { context.delete(e) }
        for s in months { try generateFixed(for: s) }
        try context.save()
    }
}
