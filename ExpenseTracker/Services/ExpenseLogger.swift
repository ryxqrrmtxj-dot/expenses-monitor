import Foundation
import SwiftData

enum LogOutcome {
    case logged(Expense)
    case duplicate
}

struct ExpenseLogger {
    let context: ModelContext
    var now: () -> Date = { Date() }
    var rules: CategoryRules = .shared
    var defaults: AppDefaults = .standard
    var notifications: NotificationService = .standard
    var snapshotStore: AppGroupSnapshotStore = AppGroupSnapshotStore.shared
    var ai: ((String) async -> Category?)? = { await AICategorizer.categorize($0) }

    static let maxLogs = 50

    @MainActor @discardableResult
    func log(merchant: String, amountText: String, date: Date, card: String?, source: LogSource) async throws -> LogOutcome {
        let rawInput = "merchant=\(merchant); amount=\(amountText); card=\(card ?? "-"); date=\(ISO8601DateFormatter().string(from: date))"
        let originals = OriginalInput(merchant: merchant, amount: amountText, date: date, card: card)
        do {
            let extraction = try AmountParser.extract(amountText, defaultCurrency: defaults.baseCurrency)
            let parsed = extraction.parsed
            let merchant = Self.cleanMerchant(merchant, extraction: extraction)
            let cleaned = MerchantNormalizer.normalize(merchant)
            let normalized = cleaned.isEmpty ? Expense.unknownMerchant : cleaned
            let key = MerchantNormalizer.key(normalized)
            let current = now()

            let since = current.addingTimeInterval(-DuplicateGuard.window)
            let descriptor = FetchDescriptor<Expense>(predicate: #Predicate { $0.createdAt >= since && !$0.isFixed })
            let recent = try context.fetch(descriptor).map { (MerchantNormalizer.key($0.merchantNormalized), $0.amount, $0.createdAt) }

            if DuplicateGuard.isDuplicate(merchantNormalized: key, amount: parsed.value, at: current, recent: recent) {
                try writeLog(source: source, rawInput: rawInput, success: true, message: "Ignored duplicate", originals: originals)
                return .duplicate
            }

            try MonthService(context: context, defaults: defaults, now: now).ensureMonth(MonthKey.key(for: date))

            let (category, categorySource) = await Categorizer.categorize(
                normalized: normalized,
                learned: { learnedKey in
                    let d = FetchDescriptor<LearnedMapping>(predicate: #Predicate { $0.merchantKey == learnedKey })
                    return (try? context.fetch(d))?.first.flatMap { Category(rawValue: $0.category) }
                },
                rules: rules,
                ai: ai
            )

            let expense = Expense(
                date: date,
                merchant: merchant,
                merchantNormalized: normalized,
                amount: parsed.value,
                currency: parsed.currency,
                card: card,
                category: category.rawValue,
                categorySource: categorySource.rawValue,
                needsReview: parsed.currency != defaults.baseCurrency,
                rawInput: rawInput,
                createdAt: current,
                originalAmount: parsed.currency != defaults.baseCurrency ? parsed.value : nil,
                originalCurrency: parsed.currency != defaults.baseCurrency ? parsed.currency : nil
            )
            context.insert(expense)
            try context.save()
            try writeLog(source: source, rawInput: rawInput, success: true, message: "Logged", originals: originals)
            await notifications.expenseLogged(expense)
            await DataChangeHandler.handle(context: context, dates: [date], notifications: notifications,
                                           store: snapshotStore, defaults: defaults, now: current)
            return .logged(expense)
        } catch {
            try? writeLog(source: source, rawInput: rawInput, success: false, message: error.localizedDescription, originals: originals)
            throw error
        }
    }

    /// Re-runs a failed log entry from its stored original input; goes through the normal duplicate guard.
    @MainActor @discardableResult
    func retry(_ log: IntentLog) async throws -> LogOutcome {
        guard let input = log.retryableInput else { throw AmountParserError.empty }
        return try await self.log(
            merchant: input.merchant,
            amountText: input.amount,
            date: input.date ?? log.timestamp,
            card: input.card,
            source: LogSource(rawValue: log.source) ?? .intent
        )
    }

    /// Strips a trailing amount (e.g. "Kaufland15,05 €") from the merchant; falls back to the name glued in front of the amount.
    static func cleanMerchant(_ merchant: String, extraction: AmountExtraction) -> String {
        let trimmed = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return extraction.prefix }
        if trimmed.hasSuffix(extraction.matchedText) {
            let rest = String(trimmed.dropLast(extraction.matchedText.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !rest.isEmpty { return rest }
            if !extraction.prefix.isEmpty { return extraction.prefix }
        }
        return merchant
    }

    private struct OriginalInput {
        var merchant: String
        var amount: String
        var date: Date
        var card: String?
    }

    /// Manual entry (no duplicate guard, no intent log).
    @discardableResult
    func addManual(date: Date, description: String, amountText: String, category: Category) throws -> Expense {
        let parsed = try AmountParser.parse(amountText, defaultCurrency: defaults.baseCurrency)
        let cleaned = MerchantNormalizer.normalize(description)
        let normalized = cleaned.isEmpty ? Expense.unknownMerchant : cleaned
        try MonthService(context: context, defaults: defaults, now: now).ensureMonth(MonthKey.key(for: date))
        let foreign = parsed.currency != defaults.baseCurrency
        let expense = Expense(
            date: date,
            merchant: description.trimmingCharacters(in: .whitespacesAndNewlines),
            merchantNormalized: normalized,
            amount: parsed.value,
            currency: parsed.currency,
            category: category.rawValue,
            categorySource: CategorySource.manual.rawValue,
            needsReview: foreign,
            rawInput: "manual: \(description); \(amountText)",
            createdAt: now(),
            originalAmount: foreign ? parsed.value : nil,
            originalCurrency: foreign ? parsed.currency : nil
        )
        context.insert(expense)
        try context.save()
        return expense
    }

    private func writeLog(source: LogSource, rawInput: String, success: Bool, message: String, originals: OriginalInput) throws {
        context.insert(IntentLog(timestamp: now(), source: source.rawValue, rawInput: rawInput, success: success, message: message,
                                 originalMerchant: originals.merchant, originalAmount: originals.amount,
                                 originalDate: originals.date, originalCard: originals.card))
        let all = try context.fetch(FetchDescriptor<IntentLog>(sortBy: [SortDescriptor(\.timestamp, order: .reverse)]))
        for old in all.dropFirst(Self.maxLogs) { context.delete(old) }
        try context.save()
    }
}
