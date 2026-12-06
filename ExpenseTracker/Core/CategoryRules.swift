import Foundation
import os

struct CategoryRules {
    struct Rule {
        let category: Category
        let keywords: [String]
    }

    private struct File: Decodable {
        struct RuleEntry: Decodable {
            let category: String
            let keywords: [String]
        }
        let version: Int
        let rules: [RuleEntry]
    }

    private static let log = Logger(subsystem: "com.aminabbes.expensetracker", category: "CategoryRules")

    let rules: [Rule]

    init(rules: [Rule]) {
        self.rules = rules
    }

    static let shared = CategoryRules.load()

    static func load(bundle: Bundle = .main) -> CategoryRules {
        guard let url = bundle.url(forResource: "CategoryRules", withExtension: "json") else {
            log.error("CategoryRules.json missing; no rules loaded")
            return CategoryRules(rules: [])
        }
        return load(from: url)
    }

    static func load(from url: URL) -> CategoryRules {
        do {
            return try parse(Data(contentsOf: url))
        } catch {
            log.error("CategoryRules.json invalid: \(error.localizedDescription); no rules loaded")
            return CategoryRules(rules: [])
        }
    }

    static func parse(_ data: Data) throws -> CategoryRules {
        let file = try JSONDecoder().decode(File.self, from: data)
        let rules = file.rules.compactMap { entry -> Rule? in
            guard let category = Category(rawValue: entry.category) else {
                log.error("Unknown category \"\(entry.category)\" in CategoryRules.json; rule skipped")
                return nil
            }
            return Rule(category: category, keywords: entry.keywords)
        }
        return CategoryRules(rules: rules)
    }

    /// Case- and diacritic-insensitive, word-boundary match. The keyword matching earliest in the
    /// name wins (franchise names often carry an owner name, e.g. "EDEKA Mueller"); ties go to the longest.
    func match(_ normalized: String) -> Category? {
        let text = Self.prepare(normalized)
        var best: (start: Int, length: Int, category: Category)?
        for rule in rules {
            for keyword in rule.keywords {
                let k = Self.prepare(keyword)
                guard !k.isEmpty, let start = Self.wordStart(text, k) else { continue }
                if let b = best, (start, -k.count) >= (b.start, -b.length) { continue }
                best = (start, k.count, rule.category)
            }
        }
        return best?.category
    }

    private static func prepare(_ s: String) -> String {
        MerchantNormalizer.fold(s)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
            .replacingOccurrences(of: "`", with: "")
    }

    /// Character offset of the first whole-word occurrence of keyword in text.
    private static func wordStart(_ text: String, _ keyword: String) -> Int? {
        var searchRange = text.startIndex..<text.endIndex
        while let r = text.range(of: keyword, range: searchRange) {
            let beforeOK = r.lowerBound == text.startIndex || !isWordChar(text[text.index(before: r.lowerBound)])
            let afterOK = r.upperBound == text.endIndex || !isWordChar(text[r.upperBound])
            if beforeOK && afterOK { return text.distance(from: text.startIndex, to: r.lowerBound) }
            searchRange = r.upperBound..<text.endIndex
        }
        return nil
    }

    private static func isWordChar(_ c: Character) -> Bool { c.isLetter || c.isNumber }
}
