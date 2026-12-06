import Foundation

enum WidgetSnapshotBuilder {
    static func build(summary: MonthSummary, monthKey: String = MonthKey.key(for: Date()), updatedAt: Date = Date(),
                       currencyCode: String = AppDefaults.standard.baseCurrency) -> WidgetSnapshot {
        let top = summary.rows
            .filter { $0.category != .fixed && $0.category != .uncategorized && $0.budget > 0 }
            .sorted { $0.left > $1.left }
            .prefix(3)
            .map { CategoryLeft(name: $0.category.rawValue, left: $0.left, budget: $0.budget) }
        return WidgetSnapshot(monthKey: monthKey, monthTitle: MonthKey.title(monthKey),
                              moneyLeft: summary.leftOver, top: Array(top), updatedAt: updatedAt, currencyCode: currencyCode)
    }
}
