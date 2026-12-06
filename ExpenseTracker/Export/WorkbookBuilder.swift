import Foundation

struct ExportExpense {
    var date: Date
    var createdAt: Date
    var merchant: String          // display merchant
    var category: String
    var amount: Decimal
    var currency: String
    var isFixed: Bool
    var originalAmount: Decimal?
}

struct ExportIncome {
    var date: Date
    var source: String
    var note: String
    var amount: Decimal
}

struct ExportMonthSettings {
    var income: Decimal
    var groceries: Decimal
    var leisure: Decimal
    var household: Decimal
}

struct ExportInput {
    var expenses: [ExportExpense]
    var income: [ExportIncome]
    var monthSettings: [String: ExportMonthSettings]
    var fixedTemplateOrder: [String]
    var firstUseMonth: String?
    var currentMonth: String
    var defaultSettings: ExportMonthSettings
    var baseCurrency: String = AppDefaults.standard.baseCurrency
}

enum WorkbookBuilder {
    static let categoryRows: [Category] = MonthCalculator.rowOrder

    static func build(_ input: ExportInput) -> XLSXWorkbook {
        // Bucket rows by month once instead of rescanning every row for every sheet.
        let expenses = Dictionary(grouping: input.expenses) { MonthKey.key(for: $0.date) }
        let income = Dictionary(grouping: input.income) { MonthKey.key(for: $0.date) }
        return XLSXWorkbook(sheets: monthKeys(input).map { key in
            var monthInput = input
            monthInput.expenses = expenses[key] ?? []
            monthInput.income = income[key] ?? []
            return sheet(for: key, monthInput)
        })
    }

    /// Oldest first: firstUse (or earliest data) .. current month, plus later months that have data.
    static func monthKeys(_ input: ExportInput) -> [String] {
        let dataKeys = Set(input.expenses.map { MonthKey.key(for: $0.date) } + input.income.map { MonthKey.key(for: $0.date) })
        let start = ([input.firstUseMonth].compactMap { $0 } + dataKeys).min() ?? input.currentMonth
        var keys: [String] = []
        var k = min(start, input.currentMonth)
        while k <= input.currentMonth {
            keys.append(k)
            k = MonthKey.adding(1, to: k)
        }
        keys += dataKeys.filter { $0 > input.currentMonth }.sorted()
        return keys
    }

    static func sheet(for key: String, _ input: ExportInput) -> XLSXSheet {
        var sheet = XLSXSheet(name: MonthKey.title(key))
        let settings = input.monthSettings[key] ?? input.defaultSettings
        let monthExpenses = input.expenses.filter { MonthKey.key(for: $0.date) == key }
        let counted = monthExpenses.filter { $0.currency == input.baseCurrency }.sorted { a, b in
            if a.isFixed != b.isFixed { return a.isFixed }
            if a.isFixed {
                let ia = input.fixedTemplateOrder.firstIndex(of: a.merchant) ?? Int.max
                let ib = input.fixedTemplateOrder.firstIndex(of: b.merchant) ?? Int.max
                if ia != ib { return ia < ib }
            }
            if a.date != b.date { return a.date < b.date }
            return a.createdAt < b.createdAt
        }
        let notCounted = monthExpenses.filter { $0.currency != input.baseCurrency }.sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
        let extras = input.income.filter { MonthKey.key(for: $0.date) == key }.sorted { $0.date < $1.date }

        // Values (same rules as MonthCalculator).
        let totalIncome = settings.income + extras.reduce(Decimal(0)) { $0 + $1.amount }
        let totalExpenses = counted.reduce(Decimal(0)) { $0 + $1.amount }
        let fixedBudget = counted.filter(\.isFixed).reduce(Decimal(0)) { $0 + $1.amount }
        func spent(_ c: Category) -> Decimal {
            counted.filter { $0.category == c.rawValue }.reduce(Decimal(0)) { $0 + $1.amount }
        }
        let budgets: [Category: Decimal] = [
            .fixed: fixedBudget,
            .groceries: settings.groceries,
            .leisure: settings.leisure,
            .household: settings.household,
            .savingsBuffer: totalIncome - fixedBudget - settings.groceries - settings.leisure - settings.household,
            .uncategorized: 0,
        ]

        // Layout.
        let incomeFirst = 15
        let incomeLast = incomeFirst + extras.count
        let expTitle = incomeLast + 2
        let expFirst = expTitle + 2
        let expLast = expFirst + max(counted.count, 1) - 1

        sheet.set(1, 1, .string("Total income"), .bold)
        sheet.set(1, 2, .formula("SUM(D\(incomeFirst):D\(incomeLast))", cached: totalIncome), .euroBold)
        sheet.set(2, 1, .string("Total expenses"), .bold)
        sheet.set(2, 2, .formula("SUM(D\(expFirst):D\(expLast))", cached: totalExpenses), .euroBold)
        sheet.set(3, 1, .string("Left over"), .bold)
        sheet.set(3, 2, .formula("B1-B2", cached: totalIncome - totalExpenses), .euroBold)

        for (i, h) in ["Category", "Budget", "Spent", "Left"].enumerated() { sheet.set(5, i + 1, .string(h), .header) }
        for (i, c) in categoryRows.enumerated() {
            let r = 6 + i
            let budget = budgets[c] ?? 0
            let sp = spent(c)
            sheet.set(r, 1, .string(c.rawValue))
            if c == .savingsBuffer {
                sheet.set(r, 2, .formula("B1-B6-B7-B8-B9", cached: budget), .euro)
            } else {
                sheet.set(r, 2, .number(budget), .euro)
            }
            sheet.set(r, 3, .formula("SUMIFS($D$\(expFirst):$D$\(expLast),$B$\(expFirst):$B$\(expLast),A\(r))", cached: sp), .euro)
            sheet.set(r, 4, .formula("B\(r)-C\(r)", cached: budget - sp), .euro)
        }

        sheet.set(13, 1, .string("Income"), .title)
        for (i, h) in ["Date", "Source", "Note", "Amount"].enumerated() { sheet.set(14, i + 1, .string(h), .header) }
        sheet.set(incomeFirst, 1, .date(XLSXWriter.dateSerial(MonthKey.startDate(key))), .date)
        sheet.set(incomeFirst, 2, .string("Monthly income"))
        sheet.set(incomeFirst, 3, .string(""))
        sheet.set(incomeFirst, 4, .number(settings.income), .euro)
        for (i, e) in extras.enumerated() {
            let r = incomeFirst + 1 + i
            sheet.set(r, 1, .date(XLSXWriter.dateSerial(e.date)), .date)
            sheet.set(r, 2, .string(e.source))
            sheet.set(r, 3, .string(e.note))
            sheet.set(r, 4, .number(e.amount), .euro)
        }

        sheet.set(expTitle, 1, .string("Expenses"), .title)
        for (i, h) in ["Date", "Category", "Description", "Amount"].enumerated() { sheet.set(expTitle + 1, i + 1, .string(h), .header) }
        for (i, e) in counted.enumerated() {
            let r = expFirst + i
            sheet.set(r, 1, .date(XLSXWriter.dateSerial(e.date)), .date)
            sheet.set(r, 2, .string(e.category))
            sheet.set(r, 3, .string(e.merchant))
            sheet.set(r, 4, .number(e.amount), .euro)
        }

        if !notCounted.isEmpty {
            let title = expLast + 2
            sheet.set(title, 1, .string("Not counted – needs review"), .title)
            for (i, h) in ["Date", "Currency", "Description", "Original amount"].enumerated() { sheet.set(title + 1, i + 1, .string(h), .header) }
            for (i, e) in notCounted.enumerated() {
                let r = title + 2 + i
                sheet.set(r, 1, .date(XLSXWriter.dateSerial(e.date)), .date)
                sheet.set(r, 2, .string(e.currency))
                sheet.set(r, 3, .string(e.merchant))
                sheet.set(r, 4, .number(e.originalAmount ?? e.amount))
            }
        }
        return sheet
    }
}
