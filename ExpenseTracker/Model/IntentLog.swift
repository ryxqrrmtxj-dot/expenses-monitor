import Foundation
import SwiftData

@Model
final class IntentLog {
    var id: UUID
    var timestamp: Date
    var source: String
    var rawInput: String
    var success: Bool
    var message: String
    /// Original inputs as received (nil on entries written before these were stored).
    var originalMerchant: String?
    var originalAmount: String?
    var originalDate: Date?
    var originalCard: String?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        source: String,
        rawInput: String,
        success: Bool,
        message: String,
        originalMerchant: String? = nil,
        originalAmount: String? = nil,
        originalDate: Date? = nil,
        originalCard: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.source = source
        self.rawInput = rawInput
        self.success = success
        self.message = message
        self.originalMerchant = originalMerchant
        self.originalAmount = originalAmount
        self.originalDate = originalDate
        self.originalCard = originalCard
    }
}

extension IntentLog {
    /// Input recovered from the legacy `rawInput` format for entries written before originals were stored.
    struct RecoveredInput: Equatable {
        var merchant: String
        var amount: String
        var card: String?
        var date: Date?

        /// Parses `merchant=<m>; amount=<a>; card=<c or ->; date=<ISO8601>` from the right, so ";" inside values is tolerated.
        static func parse(_ rawInput: String) -> RecoveredInput? {
            let prefix = "merchant="
            guard rawInput.hasPrefix(prefix),
                  let dateRange = rawInput.range(of: "; date=", options: .backwards),
                  let cardRange = rawInput.range(of: "; card=", options: .backwards, range: rawInput.startIndex..<dateRange.lowerBound),
                  let amountRange = rawInput.range(of: "; amount=", options: .backwards, range: rawInput.startIndex..<cardRange.lowerBound),
                  amountRange.lowerBound >= rawInput.index(rawInput.startIndex, offsetBy: prefix.count)
            else { return nil }
            let merchant = String(rawInput[rawInput.index(rawInput.startIndex, offsetBy: prefix.count)..<amountRange.lowerBound])
            let amount = String(rawInput[amountRange.upperBound..<cardRange.lowerBound])
            let card = String(rawInput[cardRange.upperBound..<dateRange.lowerBound])
            let date = ISO8601DateFormatter().date(from: String(rawInput[dateRange.upperBound...]))
            return RecoveredInput(merchant: merchant, amount: amount, card: card == "-" ? nil : card, date: date)
        }
    }

    /// Stored originals if present, else input recovered from `rawInput` (intent/test entries only).
    var retryableInput: RecoveredInput? {
        if let amount = originalAmount {
            return RecoveredInput(merchant: originalMerchant ?? "", amount: amount, card: originalCard, date: originalDate)
        }
        guard source == LogSource.intent.rawValue || source == LogSource.test.rawValue else { return nil }
        return RecoveredInput.parse(rawInput)
    }
}
