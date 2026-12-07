import Testing
import Foundation
import SwiftData
@testable import ExpenseTracker

struct AmountExtractionParserTests {
    private func dec(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }

    @Test(arguments: [
        ("Kaufland15,05 €", "15.05", "EUR"),
        ("REWE 1234 Berlin12,50 €", "12.50", "EUR"),
        ("Café Luna3,20€", "3.20", "EUR"),
        ("€12,34", "12.34", "EUR"),
        ("12.34 €", "12.34", "EUR"),
        ("Shop-4,99 €", "-4.99", "EUR"),
        ("Store 99", "99", "EUR"),
        ("Shop 12,50 USD", "12.50", "USD"),
        ("Kaufland15,05\u{00A0}€", "15.05", "EUR"),
        ("1.234", "1234", "EUR"),
        ("\u{2212}5,00", "-5.00", "EUR"),
    ])
    func extracts(text: String, value: String, currency: String) throws {
        let parsed = try AmountParser.parse(text, defaultCurrency: "EUR")
        #expect(parsed.value == dec(value))
        #expect(parsed.currency == currency)
    }

    @Test func exposesMatchedText() throws {
        let e = try AmountParser.extract("Kaufland15,05 €", defaultCurrency: "EUR")
        #expect(e.matchedText == "15,05 €")
        #expect(e.prefix == "Kaufland")
    }

    @Test(arguments: ["Kaufland", "no digits here €", "   ", ""])
    func throwsWithoutAmount(text: String) {
        #expect(throws: AmountParserError.self) { try AmountParser.parse(text, defaultCurrency: "EUR") }
    }
}

@MainActor
struct AmountExtractionLoggerTests {
    private let input = "Kaufland15,05 €"

    private func context() throws -> ModelContext { ModelContext(try Persistence.makeInMemoryContainer()) }

    @Test func cleansMerchantAndCategorizes() async throws {
        let ctx = try context()
        let outcome = try await ExpenseLogger(context: ctx).log(merchant: input, amountText: input, date: Date(), card: nil, source: .test)
        guard case .logged(let e) = outcome else { Issue.record("expected logged"); return }
        #expect(e.merchant == "Kaufland")
        #expect(e.merchantNormalized == "Kaufland")
        #expect(e.amount == Decimal(string: "15.05", locale: Locale(identifier: "en_US_POSIX")))
        #expect(e.currency == "EUR")
        #expect(e.category == Category.groceries.rawValue)
        #expect(e.rawInput.contains(input))
    }

    @Test func emptyMerchantUsesNameFromAmount() async throws {
        let ctx = try context()
        let outcome = try await ExpenseLogger(context: ctx).log(merchant: "  ", amountText: input, date: Date(), card: nil, source: .test)
        guard case .logged(let e) = outcome else { Issue.record("expected logged"); return }
        #expect(e.merchant == "Kaufland")
    }

    @Test func emptyMerchantWithoutNameFallsBackToUnknown() async throws {
        let ctx = try context()
        let outcome = try await ExpenseLogger(context: ctx).log(merchant: "", amountText: "12,34 €", date: Date(), card: nil, source: .test)
        guard case .logged(let e) = outcome else { Issue.record("expected logged"); return }
        #expect(e.merchantNormalized == Expense.unknownMerchant)
    }

    @Test func secondIdenticalCallIsDuplicate() async throws {
        let ctx = try context()
        let logger = ExpenseLogger(context: ctx)
        try await logger.log(merchant: input, amountText: input, date: Date(), card: nil, source: .test)
        let second = try await logger.log(merchant: input, amountText: input, date: Date(), card: nil, source: .test)
        guard case .duplicate = second else { Issue.record("expected duplicate"); return }
        let logs = try ctx.fetch(FetchDescriptor<IntentLog>())
        #expect(logs.count == 2 && logs.allSatisfy { $0.success && $0.originalAmount == input && $0.originalMerchant == input })
    }

    @Test func retryLogsRecoverableFailedEntry() async throws {
        let ctx = try context()
        let failed = IntentLog(source: LogSource.test.rawValue, rawInput: "x", success: false, message: "Could not parse",
                               originalMerchant: input, originalAmount: input, originalDate: Date(), originalCard: nil)
        ctx.insert(failed)
        try ctx.save()
        let logger = ExpenseLogger(context: ctx)
        let outcome = try await logger.retry(failed)
        guard case .logged(let e) = outcome else { Issue.record("expected logged"); return }
        #expect(e.merchant == "Kaufland")
        let again = try await logger.retry(failed)
        guard case .duplicate = again else { Issue.record("expected duplicate"); return }
    }

    @Test func retryWithoutStoredAmountThrows() async throws {
        let ctx = try context()
        let old = IntentLog(source: LogSource.test.rawValue, rawInput: "x", success: false, message: "m")
        await #expect(throws: AmountParserError.self) { try await ExpenseLogger(context: ctx).retry(old) }
    }
}

@MainActor
struct LegacyRetryTests {
    private let legacy = "merchant=Kaufland15,05 €; amount=Kaufland15,05 €; card=Visa; date=2026-12-06T10:15:00Z"

    @Test func parsesLegacyRawInput() throws {
        let r = try #require(IntentLog.RecoveredInput.parse(legacy))
        #expect(r.merchant == "Kaufland15,05 €" && r.amount == "Kaufland15,05 €" && r.card == "Visa")
        #expect(r.date == ISO8601DateFormatter().date(from: "2026-12-06T10:15:00Z"))
        let semi = IntentLog.RecoveredInput.parse("merchant=A; B; amount=1,00; card=-; date=2026-12-06T10:15:00Z")
        #expect(semi?.merchant == "A; B" && semi?.card == nil)
    }

    @Test func malformedHasNoRetry() {
        #expect(IntentLog.RecoveredInput.parse("manual: x; 1,00") == nil)
        #expect(IntentLog.RecoveredInput.parse("merchant=A; amount=1") == nil)
        let log = IntentLog(source: LogSource.intent.rawValue, rawInput: "garbage", success: false, message: "m")
        #expect(log.retryableInput == nil)
    }

    @Test func retriesLegacyEntryWithoutOriginals() async throws {
        let ctx = ModelContext(try Persistence.makeInMemoryContainer())
        let failed = IntentLog(source: LogSource.intent.rawValue, rawInput: legacy, success: false, message: "Could not parse")
        ctx.insert(failed)
        try ctx.save()
        let outcome = try await ExpenseLogger(context: ctx).retry(failed)
        guard case .logged(let e) = outcome else { Issue.record("expected logged"); return }
        #expect(e.merchant == "Kaufland" && e.currency == "EUR" && e.category == Category.groceries.rawValue)
        #expect(e.amount == Decimal(string: "15.05", locale: Locale(identifier: "en_US_POSIX")))
        #expect(e.date == ISO8601DateFormatter().date(from: "2026-12-06T10:15:00Z"))
    }
}
