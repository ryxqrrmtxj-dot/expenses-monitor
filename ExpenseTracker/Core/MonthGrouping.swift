import Foundation

struct ExpenseMonthGroup: Identifiable {
    let key: String
    let title: String
    let total: Decimal
    let expenses: [Expense]
    var id: String { key }
}

enum MonthGrouping {
    /// Groups by calendar month, newest month first (and newest expense first within a month).
    /// Totals only include expenses in `baseCurrency`; refunds (negative amounts) net against spending.
    static func group(_ expenses: [Expense], baseCurrency: String = AppDefaults.standard.baseCurrency) -> [ExpenseMonthGroup] {
        let byMonth = Dictionary(grouping: expenses) { MonthKey.key(for: $0.date) }
        return byMonth.keys.sorted(by: >).map { key in
            let items = (byMonth[key] ?? []).sorted { $0.date > $1.date }
            let total = items.filter { $0.currency == baseCurrency }.reduce(Decimal(0)) { $0 + $1.amount }
            return ExpenseMonthGroup(key: key, title: MonthKey.title(key), total: total, expenses: items)
        }
    }
}
