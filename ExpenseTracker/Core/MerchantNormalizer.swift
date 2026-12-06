import Foundation
import os

enum MerchantNormalizer {
    private static let log = Logger(subsystem: "com.aminabbes.expensetracker", category: "MerchantNormalizer")

    private static let prefixPattern =
        #"^(?:(?:sumup|sq|paypal|zettle|google)\s*\*|(?:pp|ztl|izettle)\s*\*|(?:visa|mc)\s+)\s*"#

    private static let storePatterns = [
        #"#\s*\d+"#,
        #"(?<![\p{L}\p{N}])nr\.?\s*\d+"#,
        #"(?<![\p{L}\p{N}])fil(?:iale|\.)?\s*\d+"#,
    ]

    private static let suffixPattern: String = {
        let suffixes = [
            #"GmbH\s*&\s*Co\.?\s*KG"#,
            #"UG\s*\(haftungsbeschränkt\)"#,
            "GmbH", "mbH", "oHG",
            #"e\.\s?K\."#, "eK", "KG", "UG", "AG", "SE",
            #"e\.\s?V\."#,
        ]
        return #"(?<![\p{L}\p{N}])(?:"# + suffixes.joined(separator: "|") + #")(?![\p{L}\p{N}])"#
    }()

    private static let countries: Set<String> = ["de", "deu", "germany"]

    /// Folded (lowercase, diacritic-free) city names, longest word count first.
    private static let cities: Set<String> = {
        guard let url = Bundle.main.url(forResource: "GermanCities", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([String].self, from: data)
        else {
            log.error("GermanCities.json missing or invalid; city stripping disabled")
            return []
        }
        return Set(list.map(fold))
    }()

    static func normalize(_ raw: String) -> String {
        let trimmedRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var s = trimmedRaw
        s = replace(prefixPattern, in: s)
        for p in storePatterns { s = replace(p, in: s) }
        s = replace(suffixPattern, in: s)

        var tokens = s.split(whereSeparator: { $0.isWhitespace }).map(String.init).filter { !isStoreNumber($0) }
        tokens = tokens.map { trimPunctuation($0) }.filter { !$0.isEmpty }

        var changed = true
        while changed && tokens.count > 1 {
            changed = false
            if let last = tokens.last, countries.contains(fold(last)) {
                tokens.removeLast()
                changed = true
                continue
            }
            for n in stride(from: min(3, tokens.count - 1), through: 1, by: -1) {
                let candidate = fold(tokens.suffix(n).joined(separator: " "))
                if cities.contains(candidate) {
                    tokens.removeLast(n)
                    changed = true
                    break
                }
            }
        }

        let result = trimPunctuation(tokens.joined(separator: " "))
        return result.isEmpty ? trimmedRaw : result
    }

    /// Lowercased, diacritic-folded, whitespace-collapsed key.
    static func key(_ normalized: String) -> String {
        fold(normalized).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    // MARK: - Helpers

    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
    }

    private static func replace(_ pattern: String, in s: String) -> String {
        s.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
    }

    private static func isStoreNumber(_ token: String) -> Bool {
        let digits = token.filter { $0.isNumber }.count
        if digits == 0 { return false }
        if digits == token.count { return true }
        return digits >= 3 && token.contains(where: { $0.isLetter })
    }

    private static let trimSet: CharacterSet = {
        var set = CharacterSet.whitespacesAndNewlines
        set.insert(charactersIn: "*/-,;:#_")
        return set
    }()

    private static func trimPunctuation(_ s: String) -> String {
        s.trimmingCharacters(in: trimSet)
    }
}
