import Foundation

struct ParsedAmount: Equatable {
    var value: Decimal
    var currency: String
}

/// Result of `AmountParser.extract`: the parsed amount plus the substring it came from.
struct AmountExtraction: Equatable {
    var parsed: ParsedAmount
    /// The (whitespace-trimmed) text the amount was read from; the whole input when it parsed as a whole.
    var matchedText: String
    /// Text found before the matched amount (e.g. a merchant name glued in front), trimmed.
    var prefix: String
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
        try extract(text, defaultCurrency: defaultCurrency).parsed
    }

    /// Whole-string parsing first; if that fails, picks the best amount candidate inside the text.
    static func extract(_ text: String, defaultCurrency: String = AppDefaults.standard.baseCurrency) throws -> AmountExtraction {
        do {
            let parsed = try parseWhole(text, defaultCurrency: defaultCurrency)
            return AmountExtraction(parsed: parsed, matchedText: text.trimmingCharacters(in: .whitespacesAndNewlines), prefix: "")
        } catch AmountParserError.empty {
            throw AmountParserError.empty
        } catch {
            guard let found = bestCandidate(in: text, defaultCurrency: defaultCurrency) else {
                throw AmountParserError.invalid(text)
            }
            return found
        }
    }

    private static let numberRegex = try? NSRegularExpression(pattern: "[-\u{2212}\u{2013}\u{2012}]?[0-9]+(?:[.,][0-9]+)*")
    private static let isoCodes = Set(Locale.commonISOCurrencyCodes)

    private static func bestCandidate(in text: String, defaultCurrency: String) -> AmountExtraction? {
        guard let regex = numberRegex else { return nil }
        let ns = text as NSString
        var best: (score: Int, extraction: AmountExtraction)?
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let numRange = Range(match.range, in: text) else { continue }
            let numberText = String(text[numRange])
            guard let value = parseNumber(numberText) else { continue }

            var start = numRange.lowerBound
            var end = numRange.upperBound
            var code: String?
            if let (c, e) = marker(after: end, in: text) {
                code = c; end = e
            } else if let (c, s) = marker(before: start, in: text) {
                code = c; start = s
            }
            // Only text with a word around the amount counts as "embedded" ("--5" or "1.." stay invalid).
            guard text[..<start].contains(where: \.isLetter) || text[end...].contains(where: \.isLetter) else { continue }
            let twoDecimals = numberText.range(of: "[.,][0-9]{2}$", options: .regularExpression) != nil
            let score = (code != nil ? 2 : 0) + (twoDecimals ? 1 : 0)
            let extraction = AmountExtraction(
                parsed: ParsedAmount(value: value, currency: code ?? defaultCurrency),
                matchedText: String(text[start..<end]),
                prefix: String(text[..<start]).trimmingCharacters(in: .whitespacesAndNewlines)
            )
            if best == nil || score >= best!.score { best = (score, extraction) }
        }
        return best?.extraction
    }

    private static func marker(after index: String.Index, in text: String) -> (String, String.Index)? {
        var i = index
        while i < text.endIndex, text[i].isWhitespace { i = text.index(after: i) }
        guard i < text.endIndex else { return nil }
        for (symbol, code) in symbols where text[i...].hasPrefix(symbol) {
            return (code, text.index(i, offsetBy: symbol.count))
        }
        guard let end = text.index(i, offsetBy: 3, limitedBy: text.endIndex),
              text[i..<end].allSatisfy({ $0.isASCII && $0.isLetter }),
              end == text.endIndex || !text[end].isLetter,
              isoCodes.contains(text[i..<end].uppercased())
        else { return nil }
        return (text[i..<end].uppercased(), end)
    }

    private static func marker(before index: String.Index, in text: String) -> (String, String.Index)? {
        var i = index
        while i > text.startIndex, text[text.index(before: i)].isWhitespace { i = text.index(before: i) }
        guard i > text.startIndex else { return nil }
        let last = text.index(before: i)
        for (symbol, code) in symbols where String(text[last]) == symbol { return (code, last) }
        guard let begin = text.index(i, offsetBy: -3, limitedBy: text.startIndex),
              text[begin..<i].allSatisfy({ $0.isASCII && $0.isLetter }),
              begin == text.startIndex || !text[text.index(before: begin)].isLetter,
              isoCodes.contains(text[begin..<i].uppercased())
        else { return nil }
        return (text[begin..<i].uppercased(), begin)
    }

    private static func parseNumber(_ raw: String) -> Decimal? {
        var s = raw
        for minus in ["\u{2212}", "\u{2013}", "\u{2012}"] { s = s.replacingOccurrences(of: minus, with: "-") }
        var negative = false
        if s.hasPrefix("-") { negative = true; s.removeFirst() }
        guard let normalized = normalizeSeparators(s),
              let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
        else { return nil }
        return negative ? -value : value
    }

    private static func parseWhole(_ text: String, defaultCurrency: String) throws -> ParsedAmount {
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
