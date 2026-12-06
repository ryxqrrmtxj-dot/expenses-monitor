#if DEBUG
import Foundation
import SwiftData

/// DEBUG-only: `-demoData` wipes the store and seeds realistic sample data for screenshots.
enum DemoData {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-demoData") }

    /// `-initialTab expenses` (or month/settings) selects the starting tab.
    static var initialTab: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-initialTab"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// `-onboarding` forces the first-launch onboarding.
    static var forceOnboarding: Bool { ProcessInfo.processInfo.arguments.contains("-onboarding") }

    /// `-filterCategory Groceries` / `-filterPreset thisMonth|lastMonth|last3Months` preset the Expenses filters.
    static func argument(_ name: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    @MainActor
    static func seed(into context: ModelContext, now: Date = Date()) {
        try? context.delete(model: Expense.self)
        try? context.delete(model: IncomeEntry.self)
        try? context.delete(model: MonthSettings.self)
        try? context.delete(model: FixedCostItem.self)
        try? context.delete(model: LearnedMapping.self)

        let defaults = AppDefaults.standard
        defaults.baseCurrency = "EUR"
        defaults.income = 2400
        defaults.budgetGroceries = 250
        defaults.budgetLeisure = 120
        defaults.budgetHousehold = 80
        defaults.fixedSeeded = true
        defaults.onboardingCompleted = true
        defaults.store.set(true, forKey: "legacyDefaultsMigrated")

        let cal = Calendar.current
        let currentKey = MonthKey.key(for: now)
        defaults.firstUseMonth = MonthKey.adding(-5, to: currentKey)
        let todayDay = cal.component(.day, from: now)

        let fixed: [(String, Decimal)] = [("Rent", 650), ("Health insurance", 140), ("Phone & internet", 20)]
        for (i, f) in fixed.enumerated() { context.insert(FixedCostItem(name: f.0, amount: f.1, order: i)) }

        func monthDate(_ monthsBack: Int, day: Int, hour: Int = 12) -> Date {
            let start = MonthKey.startDate(MonthKey.adding(-monthsBack, to: currentKey))
            let d = monthsBack == 0 ? min(day, todayDay) : day
            return cal.date(byAdding: DateComponents(day: d - 1, hour: hour), to: start) ?? start
        }
        func add(_ monthsBack: Int, _ day: Int, _ merchant: String, _ amount: Decimal, _ category: Category,
                 source: CategorySource = .rule, card: String? = "Visa 4242", currency: String = "EUR",
                 review: Bool = false, original: (Decimal, String)? = nil, fixed: Bool = false, at date: Date? = nil) {
            context.insert(Expense(
                date: date ?? monthDate(monthsBack, day: day), merchant: merchant, merchantNormalized: merchant,
                amount: amount, currency: currency, card: card, category: category.rawValue,
                categorySource: source.rawValue, needsReview: review, rawInput: fixed ? "fixed template" : "demo",
                isFixed: fixed, originalAmount: original?.0, originalCurrency: original?.1))
        }

        let groceries: [Decimal] = [212, 187, 240, 205, 176, 228]
        let leisure: [Decimal] = [98, 64, 131, 87, 110, 142]
        let household: [Decimal] = [35, 52, 28, 61, 44, 30]
        for back in 0...5 {
            let cat = Category.self
            context.insert(MonthSettings(monthKey: MonthKey.adding(-back, to: currentKey), income: 2400,
                                         budgetGroceries: 250, budgetLeisure: 120, budgetHousehold: 80, fixedGenerated: true))
            for f in fixed { add(back, 1, f.0, f.1, cat.fixed, source: .manual, card: nil, fixed: true) }
            add(back, 2, "REWE", groceries[back] * 0.6, cat.groceries)
            add(back, 4, "Lidl", groceries[back] * 0.4, cat.groceries)
            add(back, 3, "Cinema Cubix", leisure[back] * 0.4, cat.leisure)
            add(back, 5, "Cafe Einstein", leisure[back] * 0.6, cat.leisure)
            add(back, 3, "IKEA", household[back], cat.household, source: .learned)
        }

        // Recent days for the Expenses tab grouping.
        let today = now
        let yesterday = cal.date(byAdding: .day, value: -1, to: now) ?? now
        let twoAgo = cal.date(byAdding: .day, value: -2, to: now) ?? now
        add(0, 1, "Bäckerei Müller", 4.80, .groceries, at: today)
        add(0, 1, "Starbucks", 5.60, .leisure, source: .ai, at: today)
        add(0, 1, "Notion", 24.99, .uncategorized, source: .default, currency: "USD", review: true, at: yesterday)
        add(0, 1, "Kiosk am Eck", 12.50, .uncategorized, source: .default, review: true, at: yesterday)
        add(0, 1, "Zalando return", -35, .household, source: .manual, at: twoAgo)
        add(0, 1, "Deutsche Bahn", 29.90, .leisure, source: .manual, card: "Debit 1187", at: twoAgo)

        let freelance = monthDate(0, day: 1)
        context.insert(IncomeEntry(date: freelance, source: "Freelance", note: "Website project", amount: 350))
        context.insert(IncomeEntry(date: monthDate(1, day: 10), source: "Gift", amount: 50))
        try? context.save()
    }
}
#endif
