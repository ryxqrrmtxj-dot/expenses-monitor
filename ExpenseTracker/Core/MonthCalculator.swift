import Foundation

enum BudgetStatus: Equatable {
    case ok, warning, over
}

struct CategoryRow {
    let category: Category
    let budget: Decimal
    let spent: Decimal
    var left: Decimal { budget - spent }
    let status: BudgetStatus
}

struct MonthSummary {
    let totalIncome: Decimal
    let totalExpenses: Decimal
    var leftOver: Decimal { totalIncome - totalExpenses }
    let rows: [CategoryRow]
}

enum MonthCalculator {
    static let rowOrder: [Category] = [.fixed, .groceries, .leisure, .household, .savingsBuffer, .uncategorized]

    /// Only base-currency expenses count. Expenses/income are filtered to `settings.monthKey` by date.
    static func summary(expenses: [Expense], incomeEntries: [IncomeEntry], settings: MonthSettings,
                        baseCurrency: String = AppDefaults.standard.baseCurrency,
                        warningThreshold: Decimal = AppDefaults.standard.warningThreshold) -> MonthSummary {
        let key = settings.monthKey
        let monthExpenses = expenses.filter { MonthKey.key(for: $0.date) == key }
        let counted = monthExpenses.filter { $0.currency == baseCurrency }
        let extraIncome = incomeEntries.filter { MonthKey.key(for: $0.date) == key }.reduce(Decimal(0)) { $0 + $1.amount }
        let totalIncome = settings.income + extraIncome

        let fixedBudget = monthExpenses.filter { $0.isFixed && $0.currency == baseCurrency }.reduce(Decimal(0)) { $0 + $1.amount }
        let groups = settings.budgetGroceries + settings.budgetLeisure + settings.budgetHousehold

        func budget(_ c: Category) -> Decimal {
            switch c {
            case .fixed: return fixedBudget
            case .groceries: return settings.budgetGroceries
            case .leisure: return settings.budgetLeisure
            case .household: return settings.budgetHousehold
            case .savingsBuffer: return totalIncome - fixedBudget - groups
            case .uncategorized: return 0
            }
        }

        let rows = rowOrder.map { c -> CategoryRow in
            let spent = counted.filter { $0.category == c.rawValue }.reduce(Decimal(0)) { $0 + $1.amount }
            return CategoryRow(category: c, budget: budget(c), spent: spent, status: status(category: c, budget: budget(c), spent: spent, warningThreshold: warningThreshold))
        }
        return MonthSummary(
            totalIncome: totalIncome,
            totalExpenses: counted.reduce(Decimal(0)) { $0 + $1.amount },
            rows: rows
        )
    }

    static func status(category: Category, budget: Decimal, spent: Decimal,
                       warningThreshold: Decimal = AppDefaults.standard.warningThreshold) -> BudgetStatus {
        if category == .uncategorized { return .ok }
        if category == .fixed { return spent > budget ? .over : .ok }
        if budget > 0 {
            if spent > budget { return .over }
            if spent >= budget * warningThreshold { return .warning }
            return .ok
        }
        return spent > 0 ? .over : .ok
    }

    /// Total base-currency spending for `count` months ending at `endKey` (oldest first).
    static func monthlyTotals(expenses: [Expense], endingAt endKey: String, count: Int = 6,
                               baseCurrency: String = AppDefaults.standard.baseCurrency) -> [(key: String, total: Decimal)] {
        (0..<count).reversed().map { offset in
            let key = MonthKey.adding(-offset, to: endKey)
            let total = expenses
                .filter { $0.currency == baseCurrency && MonthKey.key(for: $0.date) == key }
                .reduce(Decimal(0)) { $0 + $1.amount }
            return (key, total)
        }
    }

    /// Days left in the month (including `today`) and the per-day allowance. Nil unless `monthKey` is the current month.
    static func dailyAllowance(leftOver: Decimal, monthKey: String, today: Date,
                               calendar: Calendar = .current) -> DailyAllowance? {
        let c = calendar.dateComponents([.year, .month, .day], from: today)
        guard let year = c.year, let month = c.month, let day = c.day,
              monthKey == String(format: "%04d-%02d", year, month),
              let days = calendar.range(of: .day, in: .month, for: today)?.count else { return nil }
        let remaining = max(days - day + 1, 1)
        return DailyAllowance(daysLeft: remaining, perDay: max(leftOver, 0) / Decimal(remaining))
    }
}

struct DailyAllowance: Equatable {
    let daysLeft: Int
    let perDay: Decimal
}
