import Testing
import Foundation
import SwiftData
@testable import ExpenseTracker


private func dec(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

private func testDefaults(firstUse: String? = "2026-01") -> AppDefaults {
    let name = "test-\(UUID().uuidString)"
    let d = AppDefaults(store: UserDefaults(suiteName: name)!)
    d.firstUseMonth = firstUse
    TestFixtures.applyLegacyAmounts(to: d)
    return d
}

private func date(_ key: String, day: Int = 5) -> Date {
    MonthKey.startDate(key).addingTimeInterval(Double(day) * 86400)
}

private func expense(_ amount: String, _ cat: Category, key: String = "2026-12", currency: String = "EUR", fixed: Bool = false) -> Expense {
    Expense(date: date(key), merchant: "m", merchantNormalized: "m", amount: dec(amount), currency: currency,
            category: cat.rawValue, isFixed: fixed)
}

private func fixedExpenses(key: String = "2026-12") -> [Expense] {
    TestFixtures.fixedTemplate.map { expense($0.1, .fixed, key: key, fixed: true) }
}

private let settings = MonthSettings(monthKey: "2026-12", income: 1000, budgetGroceries: 180, budgetLeisure: 60, budgetHousehold: 40)

struct MonthCalculatorTests {
    private func row(_ s: MonthSummary, _ c: Category) -> CategoryRow { s.rows.first { $0.category == c }! }

    @Test func baseline() {
        let s = MonthCalculator.summary(expenses: fixedExpenses(), incomeEntries: [], settings: settings)
        #expect(row(s, .fixed).budget == dec("692.12"))
        #expect(row(s, .savingsBuffer).budget == dec("27.88"))
        #expect(s.totalIncome == 1000)
        #expect(s.totalExpenses == dec("692.12"))
        #expect(s.leftOver == dec("307.88"))
        #expect(s.rows.map(\.category) == MonthCalculator.rowOrder)
        #expect(row(s, .uncategorized).status == .ok)
    }

    @Test func groceriesStatus() {
        func status(_ amount: String) -> BudgetStatus {
            let s = MonthCalculator.summary(expenses: [expense(amount, .groceries)], incomeEntries: [], settings: settings)
            return row(s, .groceries).status
        }
        #expect(status("100") == .ok)
        #expect(status("150") == .warning)
        #expect(status("181") == .over)
    }

    @Test func refundReducesSpent() {
        let s = MonthCalculator.summary(expenses: [expense("150", .groceries), expense("-20", .groceries)], incomeEntries: [], settings: settings)
        #expect(row(s, .groceries).spent == 130)
        #expect(row(s, .groceries).status == .ok)
    }

    @Test func nonEurExcluded() {
        let s = MonthCalculator.summary(expenses: [expense("50", .groceries, currency: "USD")], incomeEntries: [], settings: settings)
        #expect(s.totalExpenses == 0)
        #expect(row(s, .groceries).spent == 0)
    }

    @Test func extraIncome() {
        let entry = IncomeEntry(date: date("2026-12"), source: "Job", amount: 50)
        let other = IncomeEntry(date: date("2026-11"), source: "Old", amount: 999)
        let s = MonthCalculator.summary(expenses: fixedExpenses(), incomeEntries: [entry, other], settings: settings)
        #expect(s.totalIncome == 1050)
        #expect(row(s, .savingsBuffer).budget == dec("77.88"))
        #expect(s.leftOver == dec("357.88"))
    }

    @Test func fixedNeverWarning() {
        var s = MonthCalculator.summary(expenses: fixedExpenses(), incomeEntries: [], settings: settings)
        #expect(row(s, .fixed).spent == row(s, .fixed).budget)
        #expect(row(s, .fixed).status == .ok)
        s = MonthCalculator.summary(expenses: fixedExpenses() + [expense("10", .fixed)], incomeEntries: [], settings: settings)
        #expect(row(s, .fixed).status == .over)
    }

    @Test func zeroBudgetOver() {
        #expect(MonthCalculator.status(category: .savingsBuffer, budget: 0, spent: 5) == .over)
        #expect(MonthCalculator.status(category: .uncategorized, budget: 0, spent: 5) == .ok)
    }
}

@MainActor
struct MonthServiceTests {
    private func service(_ defaults: AppDefaults, now: Date = date("2026-12", day: 14), seeded: Bool = true) throws -> (MonthService, ModelContext) {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        if seeded { try TestFixtures.insertFixedTemplate(into: context) }
        return (MonthService(context: context, defaults: defaults, now: { now }), context)
    }

    private func fixedCount(_ context: ModelContext, _ key: String) throws -> Int {
        try context.fetch(FetchDescriptor<Expense>()).filter { $0.isFixed && MonthKey.key(for: $0.date) == key }.count
    }

    @Test func ensureMonthIsIdempotentAndRespectsFirstUse() throws {
        let (svc, context) = try service(testDefaults(firstUse: "2026-10"))
        try svc.ensureMonth("2026-12")
        try svc.ensureMonth("2026-12")
        #expect(try fixedCount(context, "2026-12") == 8)
        #expect(try context.fetchCount(FetchDescriptor<MonthSettings>()) == 1)
        #expect(try svc.ensureMonth("2026-09") == nil)
        #expect(try fixedCount(context, "2026-09") == 0)
        let total = try context.fetch(FetchDescriptor<Expense>()).reduce(Decimal(0)) { $0 + $1.amount }
        #expect(total == dec("692.12"))
    }

    @Test func templateChangeAffectsCurrentAndFutureOnly() throws {
        let (svc, context) = try service(testDefaults(firstUse: "2026-10"))
        for k in ["2026-10", "2026-12", "2027-01"] { try svc.ensureMonth(k) }
        context.insert(FixedCostItem(name: "Gym", amount: 20, order: 99))
        try context.save()
        try svc.applyTemplateChange()
        #expect(try fixedCount(context, "2026-10") == 8)
        #expect(try fixedCount(context, "2026-12") == 9)
        #expect(try fixedCount(context, "2027-01") == 9)
    }

    @Test func budgetChangeAffectsCurrentAndFutureOnly() throws {
        let defaults = testDefaults(firstUse: "2026-10")
        let (svc, context) = try service(defaults)
        for k in ["2026-10", "2026-12"] { try svc.ensureMonth(k) }
        defaults.budgetGroceries = 200
        try svc.applyDefaultsChange()
        #expect(try svc.fetchSettings("2026-10")!.budgetGroceries == 180)
        #expect(try svc.fetchSettings("2026-12")!.budgetGroceries == 200)
        _ = context
    }

    @Test func firstUseMonthFromOldestExpense() throws {
        let (svc, context) = try service(testDefaults(firstUse: nil))
        context.insert(expense("1", .groceries, key: "2026-08"))
        try context.save()
        #expect(try svc.firstUseMonth() == "2026-08")
    }

    @Test func manualEntryAndUnknownMerchant() async throws {
        let defaults = testDefaults()
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        try TestFixtures.insertFixedTemplate(into: context)
        var logger = ExpenseLogger(context: context)
        logger.defaults = defaults
        let e = try logger.addManual(date: date("2026-12"), description: "Flohmarkt", amountText: "7,50", category: .leisure)
        #expect(e.categorySource == CategorySource.manual.rawValue)
        #expect(e.category == Category.leisure.rawValue)
        #expect(e.rawInput.hasPrefix("manual:"))
        #expect(!e.needsReview)
        #expect(try context.fetch(FetchDescriptor<Expense>()).filter { $0.isFixed }.count == 8)

        let outcome = try await logger.log(merchant: "   ", amountText: "3,00", date: date("2026-12"), card: nil, source: .test)
        guard case .logged(let u) = outcome else { Issue.record("expected logged"); return }
        #expect(u.merchantNormalized == "Unknown merchant")
        #expect(u.displayMerchant == "Unknown merchant")
    }

    @Test func nonEurKeepsOriginal() async throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        var logger = ExpenseLogger(context: context)
        logger.defaults = testDefaults()
        let outcome = try await logger.log(merchant: "Shop", amountText: "$12.00", date: date("2026-12"), card: nil, source: .test)
        guard case .logged(let e) = outcome else { Issue.record("expected logged"); return }
        #expect(e.originalAmount == 12 && e.originalCurrency == "USD" && e.needsReview)
    }
}
