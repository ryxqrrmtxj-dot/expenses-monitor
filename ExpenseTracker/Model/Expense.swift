import Foundation
import SwiftData

@Model
final class Expense {
    var id: UUID
    var date: Date
    var merchant: String
    var merchantNormalized: String
    var amount: Decimal
    var currency: String
    var card: String?
    var category: String
    var categorySource: String
    var needsReview: Bool
    var rawInput: String
    var createdAt: Date
    var isFixed: Bool = false
    var originalAmount: Decimal?
    var originalCurrency: String?

    init(
        id: UUID = UUID(),
        date: Date,
        merchant: String,
        merchantNormalized: String,
        amount: Decimal,
        currency: String = AppDefaults.standard.baseCurrency,
        card: String? = nil,
        category: String = Category.uncategorized.rawValue,
        categorySource: String = CategorySource.default.rawValue,
        needsReview: Bool = false,
        rawInput: String = "",
        createdAt: Date = Date(),
        isFixed: Bool = false,
        originalAmount: Decimal? = nil,
        originalCurrency: String? = nil
    ) {
        self.id = id
        self.date = date
        self.merchant = merchant
        self.merchantNormalized = merchantNormalized
        self.amount = amount
        self.currency = currency
        self.card = card
        self.category = category
        self.categorySource = categorySource
        self.needsReview = needsReview
        self.rawInput = rawInput
        self.createdAt = createdAt
        self.isFixed = isFixed
        self.originalAmount = originalAmount
        self.originalCurrency = originalCurrency
    }

    var countsInTotals: Bool { currency == AppDefaults.standard.baseCurrency }

    static let unknownMerchant = "Unknown merchant"

    var displayMerchant: String {
        merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Self.unknownMerchant : merchant
    }

    var isManualEntry: Bool { rawInput.hasPrefix("manual:") }
}
