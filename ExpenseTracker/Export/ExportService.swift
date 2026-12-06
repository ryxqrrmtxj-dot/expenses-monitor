import Foundation
import SwiftData

enum ExportService {
    static let fileName = "Expenses.xlsx"
    static let lastDateKey = "exportLastDate"
    static let lastErrorKey = "exportLastError"

    static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var fileURL: URL { documentsURL.appendingPathComponent(fileName) }

    @MainActor
    static func collectInput(context: ModelContext, defaults: AppDefaults, now: Date) throws -> ExportInput {
        let expenses = try context.fetch(FetchDescriptor<Expense>()).map {
            ExportExpense(date: $0.date, createdAt: $0.createdAt, merchant: $0.displayMerchant, category: $0.category,
                          amount: $0.amount, currency: $0.currency, isFixed: $0.isFixed, originalAmount: $0.originalAmount)
        }
        let income = try context.fetch(FetchDescriptor<IncomeEntry>()).map {
            ExportIncome(date: $0.date, source: $0.source, note: $0.note, amount: $0.amount)
        }
        var settings: [String: ExportMonthSettings] = [:]
        for s in try context.fetch(FetchDescriptor<MonthSettings>()) {
            settings[s.monthKey] = ExportMonthSettings(income: s.income, groceries: s.budgetGroceries,
                                                       leisure: s.budgetLeisure, household: s.budgetHousehold)
        }
        let template = try context.fetch(FetchDescriptor<FixedCostItem>(sortBy: [SortDescriptor(\.order)])).map(\.name)
        return ExportInput(
            expenses: expenses, income: income, monthSettings: settings, fixedTemplateOrder: template,
            firstUseMonth: defaults.firstUseMonth, currentMonth: MonthKey.key(for: now),
            defaultSettings: ExportMonthSettings(income: defaults.income, groceries: defaults.budgetGroceries,
                                                 leisure: defaults.budgetLeisure, household: defaults.budgetHousehold),
            baseCurrency: defaults.baseCurrency)
    }

    /// Writes Expenses.xlsx atomically. Never throws; records the outcome in `store`.
    @MainActor @discardableResult
    static func export(
        context: ModelContext,
        defaults: AppDefaults = .standard,
        now: Date = Date(),
        directory: URL? = nil,
        store: UserDefaults = .standard
    ) -> Bool {
        do {
            let input = try collectInput(context: context, defaults: defaults, now: now)
            let data = XLSXWriter.makeData(WorkbookBuilder.build(input), created: now)
            let url = (directory ?? documentsURL).appendingPathComponent(fileName)
            try data.write(to: url, options: .atomic)
            store.set(now, forKey: lastDateKey)
            store.removeObject(forKey: lastErrorKey)
            return true
        } catch {
            store.set(error.localizedDescription, forKey: lastErrorKey)
            return false
        }
    }
}
