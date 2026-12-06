import Testing
import Foundation
import SwiftData
@testable import ExpenseTracker

struct AmountParserTests {
    @Test(arguments: [
        ("12,34", "12.34", "EUR"),
        ("€12,34", "12.34", "EUR"),
        ("12.34 €", "12.34", "EUR"),
        ("1.234,50 €", "1234.50", "EUR"),
        ("-5,00 €", "-5.00", "EUR"),
        ("\u{2212}5,00", "-5.00", "EUR"),
        ("12\u{00A0}€", "12", "EUR"),
        ("12", "12", "EUR"),
        ("1.234", "1234", "EUR"),
        ("1,234.50", "1234.50", "EUR"),
        ("1.234.567", "1234567", "EUR"),
        ("$5.00", "5.00", "USD"),
        ("5.00 USD", "5.00", "USD"),
        ("USD 5", "5", "USD"),
        ("£3,20", "3.20", "GBP"),
        ("CHF 10.50", "10.50", "CHF"),
    ])
    func parses(input: String, expected: String, currency: String) throws {
        let result = try AmountParser.parse(input)
        #expect(result.value == Decimal(string: expected, locale: Locale(identifier: "en_US_POSIX")))
        #expect(result.currency == currency)
    }

    @Test(arguments: ["", "   ", "abc", "€", "12,34,56x", "1..", "--5"])
    func invalidThrows(input: String) {
        #expect(throws: AmountParserError.self) { try AmountParser.parse(input) }
    }
}

struct DuplicateGuardTests {
    let now = Date()

    @Test func within60s() {
        let recent = [("rewe", Decimal(string: "12.34")!, now.addingTimeInterval(-30))]
        #expect(DuplicateGuard.isDuplicate(merchantNormalized: "rewe", amount: Decimal(string: "12.34")!, at: now, recent: recent))
    }

    @Test func after61s() {
        let recent = [("rewe", Decimal(string: "12.34")!, now.addingTimeInterval(-61))]
        #expect(!DuplicateGuard.isDuplicate(merchantNormalized: "rewe", amount: Decimal(string: "12.34")!, at: now, recent: recent))
    }

    @Test func differentAmount() {
        let recent = [("rewe", Decimal(string: "12.34")!, now.addingTimeInterval(-30))]
        #expect(!DuplicateGuard.isDuplicate(merchantNormalized: "rewe", amount: 5, at: now, recent: recent))
    }
}

struct ExpenseLoggerTests {
    private func makeContext() throws -> ModelContext {
        ModelContext(try Persistence.makeInMemoryContainer())
    }

    @Test @MainActor func logsOnceThenDuplicate() async throws {
        let context = try makeContext()
        let logger = ExpenseLogger(context: context)
        let first = try await logger.log(merchant: "  REWE  Markt ", amountText: "€12,34", date: Date(), card: "Visa", source: .test)
        guard case .logged(let expense) = first else { Issue.record("expected logged"); return }
        #expect(expense.merchantNormalized == "REWE Markt")
        #expect(expense.category == Category.groceries.rawValue)
        #expect(expense.categorySource == CategorySource.rule.rawValue)
        #expect(expense.currency == "EUR")
        #expect(!expense.needsReview)
        let second = try await logger.log(merchant: "REWE Markt", amountText: "12,34", date: Date(), card: "Visa", source: .test)
        guard case .duplicate = second else { Issue.record("expected duplicate"); return }
        #expect(try context.fetch(FetchDescriptor<Expense>()).filter { !$0.isFixed }.count == 1)
    }

    @Test @MainActor func nonEurNeedsReview() async throws {
        let context = try makeContext()
        let outcome = try await ExpenseLogger(context: context).log(merchant: "Shop", amountText: "$5.00", date: Date(), card: nil, source: .test)
        guard case .logged(let expense) = outcome else { Issue.record("expected logged"); return }
        #expect(expense.needsReview)
        #expect(!expense.countsInTotals)
    }

    @Test @MainActor func invalidAmountWritesFailureLog() async throws {
        let context = try makeContext()
        await #expect(throws: AmountParserError.self) {
            try await ExpenseLogger(context: context).log(merchant: "X", amountText: "abc", date: Date(), card: nil, source: .intent)
        }
        let logs = try context.fetch(FetchDescriptor<IntentLog>())
        #expect(logs.count == 1)
        #expect(logs[0].success == false)
        #expect(!logs[0].message.isEmpty)
        #expect(try context.fetch(FetchDescriptor<Expense>()).isEmpty)
    }

    @Test @MainActor func logsPrunedTo50() async throws {
        let context = try makeContext()
        var clock = Date()
        var logger = ExpenseLogger(context: context)
        logger.ai = nil
        for i in 0..<60 {
            clock = clock.addingTimeInterval(1)
            let t = clock
            logger.now = { t }
            try await logger.log(merchant: "M\(i)", amountText: "\(i + 1),00", date: t, card: nil, source: .test)
        }
        #expect(try context.fetch(FetchDescriptor<IntentLog>()).count == 50)
    }
}
