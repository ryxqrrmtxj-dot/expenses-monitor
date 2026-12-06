import Foundation

struct ParsedAmount: Equatable {
    var value: Decimal
    var currency: String
}

enum AmountParserError: LocalizedError, Equatable {
    case empty
    case invalid(String)

    var errorDescription: String? {
        switch self {
        case .empty: return "Amount is empty."
        case .invalid(let text): return "Could not parse amount \"\(text)\"."
        }
    }
}

enum AmountParser {
    private static let symbols: [(String, String)] = [("€", "EUR"), ("$", "USD"), ("£", "GBP")]

    static func parse(_ text: String, defaultCurrency: String = AppDefaults.standard.baseCurrency) throws -> ParsedAmount {
        var s = text
        for space in ["\u{00A0}", "\u{202F}", "\u{2009}"] { s = s.replacingOccurrences(of: space, with: " ") }
        for minus in ["\u{2212}", "\u{2013}", "\u{2012}"] { s = s.replacingOccurrences(of: minus, with: "-") }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { throw AmountParserError.empty }

        var currency: String?
        for (symbol, code) in symbols where s.contains(symbol) {
            currency = code
            s = s.replacingOccurrences(of: symbol, with: "")
        }
        if let range = s.range(of: "[A-Za-z]{3}", options: .regularExpression) {
            currency = String(s[range]).uppercased()
            s.removeSubrange(range)
        }
        s = s.filter { !$0.isWhitespace }
        guard !s.isEmpty else { throw AmountParserError.invalid(text) }

        var negative = false
        if s.hasPrefix("-") { negative = true; s.removeFirst() }
        else if s.hasPrefix("+") { s.removeFirst() }

        guard !s.isEmpty,
              s.range(of: "^[0-9.,]+$", options: .regularExpression) != nil,
              s.contains(where: { $0.isNumber })
        else { throw AmountParserError.invalid(text) }

        guard let normalized = normalizeSeparators(s),
              let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
        else { throw AmountParserError.invalid(text) }

        return ParsedAmount(value: negative ? -value : value, currency: currency ?? defaultCurrency)
    }

    /// Returns a plain "123.45" string, or nil when the separators/grouping are malformed.
    private static func normalizeSeparators(_ s: String) -> String? {
        let lastDot = s.lastIndex(of: ".")
        let lastComma = s.lastIndex(of: ",")
        var thousandsSep: Character?
        var decimalSep: Character?
        switch (lastDot, lastComma) {
        case let (dot?, comma?):
            decimalSep = dot > comma ? "." : ","
            thousandsSep = dot > comma ? "," : "."
        case (nil, _?):
            decimalSep = ","
        case let (dot?, nil):
            let dotCount = s.filter { $0 == "." }.count
            if dotCount > 1 || s[s.index(after: dot)...].count == 3 {
                thousandsSep = "."
            } else {
                decimalSep = "."
            }
        default:
            break
        }

        var integerPart = s
        var fraction: String?
        if let d = decimalSep {
            let parts = s.split(separator: d, omittingEmptySubsequences: false)
            guard parts.count == 2 else { return nil }
            integerPart = String(parts[0])
            fraction = String(parts[1])
            guard !fraction!.isEmpty, fraction!.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        }
        if let t = thousandsSep {
            let groups = integerPart.split(separator: t, omittingEmptySubsequences: false)
            guard groups.count > 1, let first = groups.first, (1...3).contains(first.count),
                  groups.dropFirst().allSatisfy({ $0.count == 3 }),
                  groups.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } })
            else { return nil }
            integerPart = groups.joined()
        }
        guard !integerPart.isEmpty, integerPart.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return fraction.map { "\(integerPart).\($0)" } ?? integerPart
    }
}
