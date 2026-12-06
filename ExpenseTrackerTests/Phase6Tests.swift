import Testing
import Foundation
import SwiftData
@testable import ExpenseTracker

private func dec(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

struct AICategorizerTests {
    @Test func mapping() {
        #expect(AICategorizer.category(for: .groceries) == .groceries)
        #expect(AICategorizer.category(for: .leisureAndEatingOut) == .leisure)
        #expect(AICategorizer.category(for: .householdAndOther) == .household)
        #expect(AICategorizer.category(for: .uncategorized) == nil)
    }

    @Test func uncategorizedAnswerFallsBackToDefault() async {
        let r = await Categorizer.categorize(normalized: "Zzz", learned: { _ in nil }, rules: CategoryRules(rules: []),
                                             ai: { _ in AICategorizer.category(for: .uncategorized) })
        #expect(r.0 == .uncategorized && r.1 == .default)
    }

    @Test func timeoutReturnsNil() async {
        let slow: Int? = await AICategorizer.withTimeout(seconds: 0.1) {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            return 1
        }
        #expect(slow == nil)
        let fast: Int? = await AICategorizer.withTimeout(seconds: 2) { 7 }
        #expect(fast == 7)
    }
}

@MainActor
struct LoggerAITests {
    private func logger(_ context: ModelContext, ai: @escaping (String) async -> Category?) -> ExpenseLogger {
        var l = ExpenseLogger(context: context)
        l.defaults = AppDefaults(store: UserDefaults(suiteName: "ai-\(UUID().uuidString)")!)
        l.defaults.firstUseMonth = "2000-01"
        l.ai = ai
        return l
    }

    private func expense(_ outcome: LogOutcome) -> Expense? {
        if case .logged(let e) = outcome { return e }
        return nil
    }

    @Test func aiUsedForUnknownMerchantAndNoMappingCreated() async throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let l = logger(context) { _ in .groceries }
        let e = expense(try await l.log(merchant: "Zzyzx Foo", amountText: "3,00", date: Date(), card: nil, source: .test))
        #expect(e?.category == Category.groceries.rawValue && e?.categorySource == CategorySource.ai.rawValue)
        #expect(try context.fetchCount(FetchDescriptor<LearnedMapping>()) == 0)
    }

    @Test func ruleIgnoresAI() async throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let l = logger(context) { _ in .leisure }
        let e = expense(try await l.log(merchant: "REWE Markt", amountText: "3,00", date: Date(), card: nil, source: .test))
        #expect(e?.category == Category.groceries.rawValue && e?.categorySource == CategorySource.rule.rawValue)
    }

    @Test func learnedIgnoresAI() async throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        context.insert(LearnedMapping(merchantKey: "zzyzx foo", category: Category.household.rawValue))
        try context.save()
        let l = logger(context) { _ in .groceries }
        let e = expense(try await l.log(merchant: "Zzyzx Foo", amountText: "3,00", date: Date(), card: nil, source: .test))
        #expect(e?.category == Category.household.rawValue && e?.categorySource == CategorySource.learned.rawValue)
    }
}

@MainActor
struct BackupTests {
    private let when = Date(timeIntervalSince1970: 1_800_000_000)

    private func store() -> (AppDefaults, UserDefaults) {
        let s = UserDefaults(suiteName: "backup-\(UUID().uuidString)")!
        return (AppDefaults(store: s), s)
    }

    private func populate(_ context: ModelContext) throws {
        context.insert(Expense(date: when, merchant: "Rent", merchantNormalized: "Rent", amount: dec("6.12"), card: "Visa",
                               category: "Fixed", categorySource: "manual", rawInput: "x", createdAt: when, isFixed: true,
                               originalAmount: dec("7.01"), originalCurrency: "USD"))
        context.insert(LearnedMapping(merchantKey: "rewe", category: "Groceries", updatedAt: when))
        context.insert(MonthSettings(monthKey: "2026-12", income: 1000, budgetGroceries: 180, budgetLeisure: 60, budgetHousehold: 40))
        context.insert(IncomeEntry(date: when, source: "Job", note: "n", amount: dec("50.25")))
        context.insert(FixedCostItem(name: "Rent", amount: dec("410.00"), order: 0))
        try context.save()
    }

    @Test func roundTripKeepsDecimalsAndDates() throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        try populate(context)
        let (d, s) = store()
        let file = try BackupService.snapshot(context: context, defaults: d, store: s, now: when)
        let data = try BackupService.encode(file)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"6.12\"") && text.contains("\"formatVersion\" : 1"))
        let back = try BackupService.decode(data)
        #expect(back == file)
        #expect(back.expenses[0].amount.value == dec("6.12"))
        #expect(back.expenses[0].date == when)
    }

    @Test func restoreReplacesData() throws {
        let source = ModelContext(try Persistence.makeInMemoryContainer())
        try populate(source)
        let (d, s) = store()
        let file = try BackupService.snapshot(context: source, defaults: d, store: s, now: when)

        let target = ModelContext(try Persistence.makeInMemoryContainer())
        target.insert(Expense(date: when, merchant: "Old", merchantNormalized: "Old", amount: 1))
        target.insert(LearnedMapping(merchantKey: "rewe", category: "Leisure & eating out"))
        target.insert(MonthSettings(monthKey: "2026-12", income: 5))
        try target.save()
        let (d2, s2) = store()
        try BackupService.restore(file, into: target, defaults: d2, store: s2)

        let expenses = try target.fetch(FetchDescriptor<Expense>())
        #expect(expenses.count == 1 && expenses[0].merchant == "Rent" && expenses[0].amount == dec("6.12"))
        #expect(try target.fetch(FetchDescriptor<LearnedMapping>()).map(\.category) == ["Groceries"])
        #expect(try target.fetch(FetchDescriptor<MonthSettings>()).first?.income == 1000)
        #expect(try target.fetchCount(FetchDescriptor<IncomeEntry>()) == 1)
        #expect(try target.fetchCount(FetchDescriptor<FixedCostItem>()) == 1)
        #expect(d2.income == d.income)
    }

    @Test func invalidBackupLeavesDataUntouched() throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        try populate(context)
        #expect(throws: (any Error).self) { try BackupService.decode(Data("not json".utf8)) }

        let (d, s) = store()
        var file = try BackupService.snapshot(context: context, defaults: d, store: s, now: when)
        file.expenses[0].category = "Bogus"
        let bad = try BackupService.encode(file)
        #expect(throws: (any Error).self) { try BackupService.decode(bad) }
        #expect(throws: (any Error).self) { try BackupService.restore(file, into: context, defaults: d, store: s) }
        #expect(try context.fetch(FetchDescriptor<Expense>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<Expense>())[0].category == "Fixed")
    }

    @Test func writesBackupFile() throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let (d, s) = store()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = try BackupService.writeBackup(context: context, directory: dir, defaults: d, store: s, now: when)
        #expect(url.lastPathComponent.hasPrefix("Expenses-Backup-") && url.pathExtension == "json")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Backups")
        #expect(try BackupService.decode(Data(contentsOf: url)).formatVersion == 1)
    }
}
