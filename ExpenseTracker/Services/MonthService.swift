import Foundation
import SwiftData

struct MonthService {
    let context: ModelContext
    var defaults: AppDefaults = .standard
    var now: () -> Date = { Date() }

    static let seedTemplate: [(String, String)] = [
        ("Rent", "410.00"),
        ("Health insurance", "140.00"),
        ("Spotify", "7.00"),
        ("Semester fee set aside", "80.00"),
        ("Phone & internet", "15.00"),
        ("Electricity", "30.00"),
        ("Rundfunkbeitrag (1/3)", "6.12"),
        ("Liability insurance", "4.00"),
    ]

    var currentKey: String { MonthKey.key(for: now()) }

    /// Seeds the fixed-cost template once (first use only).
    func seedFixedItemsIfNeeded() throws {
        guard !defaults.fixedSeeded else { return }
        defaults.fixedSeeded = true
        guard try context.fetchCount(FetchDescriptor<FixedCostItem>()) == 0 else { return }
        for (i, item) in Self.seedTemplate.enumerated() {
            context.insert(FixedCostItem(name: item.0, amount: Decimal(string: item.1, locale: Locale(identifier: "en_US_POSIX"))!, order: i))
        }
        try context.save()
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
