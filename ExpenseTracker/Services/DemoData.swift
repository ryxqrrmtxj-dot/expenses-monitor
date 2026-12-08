#if DEBUG
import Foundation
import SwiftData

/// DEBUG-only: `-demoData` wipes the store and seeds realistic sample data for screenshots.
enum DemoData {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-demoData") }

    /// `-initialTab analysis` (or dashboard/month/expenses/settings) selects the starting tab.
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
        defaults.budgetGroceries = 320
        defaults.budgetLeisure = 180
        defaults.budgetHousehold = 110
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
            let maxDay = monthsBack == 0 ? max(todayDay, 1) : (cal.range(of: .day, in: .month, for: start)?.count ?? 28)
            let d = min(max(day, 1), maxDay)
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

        // Seed 6 months of realistic budgets, fixed costs, and varied weekly variable spending.
        let groceries: [Decimal] = [148, 286, 312, 264, 241, 295]
        let leisure: [Decimal] = [92, 148, 174, 126, 138, 162]
        let household: [Decimal] = [48, 84, 62, 95, 58, 72]

        for back in 0...5 {
            context.insert(MonthSettings(
                monthKey: MonthKey.adding(-back, to: currentKey),
                income: 2400,
                budgetGroceries: 320,
                budgetLeisure: 180,
                budgetHousehold: 110,
                fixedGenerated: true
            ))
            for f in fixed { add(back, 1, f.0, f.1, .fixed, source: .manual, card: nil, fixed: true) }

            if back > 0 {
                add(back, 2, "REWE", groceries[back] * 0.32, .groceries)
                add(back, 7, "Lidl", groceries[back] * 0.24, .groceries)
                add(back, 13, "REWE", groceries[back] * 0.26, .groceries)
                add(back, 21, "Bäckerei Müller", groceries[back] * 0.18, .groceries)

                add(back, 5, "Cafe Einstein", leisure[back] * 0.30, .leisure)
                add(back, 11, "Cinema Cubix", leisure[back] * 0.25, .leisure)
                add(back, 17, "Deutsche Bahn", leisure[back] * 0.25, .leisure, card: "Debit 1187")
                add(back, 24, "Starbucks", leisure[back] * 0.20, .leisure)

                add(back, 9, "DM Drogerie", household[back] * 0.45, .household)
                add(back, 19, "IKEA", household[back] * 0.55, .household, source: .learned)
            }
        }

        // Current month & recent days for rich Dashboard, Heatmap, and Expenses views.
        let today = now
        func daysAgo(_ n: Int, hour: Int = 13) -> Date {
            let base = cal.date(byAdding: .day, value: -n, to: today) ?? today
            return cal.date(bySettingHour: hour, minute: 15, second: 0, of: base) ?? base
        }

        add(0, 1, "Bäckerei Müller", 4.80, .groceries, at: daysAgo(0, hour: 8))
        add(0, 1, "Starbucks", 5.60, .leisure, source: .ai, at: daysAgo(0, hour: 11))
        add(0, 1, "REWE", 42.30, .groceries, at: daysAgo(1, hour: 17))
        add(0, 1, "Notion", 24.99, .uncategorized, source: .default, currency: "USD", review: true, at: daysAgo(1, hour: 10))
        add(0, 1, "Kiosk am Eck", 12.50, .uncategorized, source: .default, review: true, at: daysAgo(2, hour: 19))
        add(0, 1, "Deutsche Bahn", 29.90, .leisure, source: .manual, card: "Debit 1187", at: daysAgo(2, hour: 14))
        add(0, 1, "DM Drogerie", 26.40, .household, at: daysAgo(3, hour: 16))
        add(0, 1, "Lidl", 38.90, .groceries, at: daysAgo(4, hour: 18))
        add(0, 1, "Cafe Einstein", 18.50, .leisure, at: daysAgo(5, hour: 15))
        add(0, 1, "IKEA", 54.00, .household, source: .learned, at: daysAgo(6, hour: 14))
        add(0, 1, "Zalando return", -35.00, .household, source: .manual, at: daysAgo(6, hour: 11))
        add(0, 1, "REWE", 47.60, .groceries, at: daysAgo(7, hour: 18))

        // Extra income
        let freelance = monthDate(0, day: 1)
        context.insert(IncomeEntry(date: freelance, source: "Freelance", note: "Website project", amount: 350))
        context.insert(IncomeEntry(date: monthDate(1, day: 10), source: "Gift", amount: 50))
        try? context.save()
    }
}
#endif
