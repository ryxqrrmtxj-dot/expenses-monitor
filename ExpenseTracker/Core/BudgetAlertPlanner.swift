import Foundation

struct BudgetAlert: Equatable {
    enum Level { case warning, over }
    let category: Category
    let level: Level
    let body: String
}

/// Pure decision logic for budget alerts: each level fires at most once per category per month.
enum BudgetAlertPlanner {
    static func firedKey(month: String, category: Category, level: String) -> String {
        "budgetAlert.\(month).\(category.rawValue).\(level)"
    }

    static func plan(monthKey: String, rows: [CategoryRow], fired: Set<String>) -> (alerts: [BudgetAlert], keysToMark: [String]) {
        var alerts: [BudgetAlert] = []
        var keys: [String] = []
        for row in rows where row.category != .fixed && row.category != .uncategorized && row.budget > 0 {
            let key80 = firedKey(month: monthKey, category: row.category, level: "80")
            let keyOver = firedKey(month: monthKey, category: row.category, level: "over")
            let amounts = "\(Formatters.eur(row.spent)) of \(Formatters.eur(row.budget))"
            if row.spent > row.budget {
                if !fired.contains(keyOver) {
                    alerts.append(BudgetAlert(category: row.category, level: .over,
                                              body: "\(row.category.rawValue) over budget (\(amounts))"))
                    keys.append(keyOver)
                    if !fired.contains(key80) { keys.append(key80) }
                }
            } else if row.spent * 5 >= row.budget * 4, !fired.contains(key80) {
                let percent = NSDecimalNumber(decimal: row.spent / row.budget * 100)
                    .rounding(accordingToBehavior: NSDecimalNumberHandler(roundingMode: .down, scale: 0, raiseOnExactness: false, raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false))
                    .intValue
                alerts.append(BudgetAlert(category: row.category, level: .warning,
                                          body: "\(row.category.rawValue) at \(percent) % of budget (\(amounts))"))
                keys.append(key80)
            }
        }
        return (alerts, keys)
    }
}
