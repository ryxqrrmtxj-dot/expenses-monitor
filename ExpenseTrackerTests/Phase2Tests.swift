import Testing
import Foundation
import SwiftData
@testable import ExpenseTracker

typealias Category = ExpenseTracker.Category

struct MerchantNormalizerTests {
    @Test(arguments: [
        ("SumUp *Café Luna", "Café Luna"),
        ("SQ *KAMPS BACKSTUBE 1234", "KAMPS BACKSTUBE"),
        ("PAYPAL *AMAZON EU", "AMAZON EU"),
        ("REWE Markt GmbH Berlin", "REWE Markt"),
        ("EDEKA Mueller oHG Koeln", "EDEKA Mueller"),
        ("dm-drogerie markt 1234 Muenchen", "dm-drogerie markt"),
        ("Fil. 0815 ALDI SUED", "ALDI SUED"),
    ])
    func normalizes(raw: String, expected: String) {
        #expect(MerchantNormalizer.normalize(raw) == expected)
    }

    @Test func visaPrefix() {
        #expect(MerchantNormalizer.normalize("VISA LIDL DIENSTL. 5678").contains("LIDL"))
    }

    @Test func neverEmpty() {
        #expect(!MerchantNormalizer.normalize("12345").isEmpty)
    }

    @Test func keyFoldsDiacritics() {
        #expect(MerchantNormalizer.key("  Café   Luna ") == "cafe luna")
    }
}

struct CategoryRulesTests {
    let rules = CategoryRules.load()

    @Test(arguments: [
        ("REWE", Category.groceries),
        ("Lidl Plus", .groceries),
        ("dm-drogerie markt", .household),
        ("Bar Centrale", .leisure),
        ("Café Luna", .leisure),
        ("Cafe Luna", .leisure),
        ("Döner Haus", .leisure),
        ("Doener Haus", .leisure),
        ("McDonald's", .leisure),
        ("MCDONALDS", .leisure),
    ])
    func matches(name: String, expected: Category) {
        #expect(rules.match(name) == expected)
    }

    @Test(arguments: ["Admiral Spielhalle", "Barbershop Ali", "Unknown Shop"])
    func noMatch(name: String) {
        #expect(rules.match(name) == nil)
    }

    @Test func earliestMatchWins() {
        #expect(rules.match("EDEKA Mueller") == .groceries)
        #expect(rules.match(MerchantNormalizer.normalize("EDEKA Müller oHG Koeln")) == .groceries)
        #expect(rules.match("Lidl Plus") == .groceries)
        #expect(rules.match("Müller Drogerie") == .household)
    }

    @Test func obiNotLobby() {
        #expect(rules.match("Lobby") == nil)
        #expect(rules.match("OBI Markt") == .household)
    }

    @Test func longestKeywordWins() {
        let r = CategoryRules(rules: [
            .init(category: .groceries, keywords: ["Lidl"]),
            .init(category: .leisure, keywords: ["Lidl Plus"]),
        ])
        #expect(r.match("Lidl Plus") == .leisure)
    }

    @Test func invalidJSONYieldsNoRules() throws {
        #expect(throws: (any Error).self) { try CategoryRules.parse(Data("nope".utf8)) }
    }
}

struct CategorizerTests {
    let rules = CategoryRules.load()

    @Test func learnedBeatsRule() async {
        let r = await Categorizer.categorize(normalized: "REWE", learned: { $0 == "rewe" ? .household : nil }, rules: rules)
        #expect(r.0 == .household && r.1 == .learned)
    }

    @Test func ruleBeatsAI() async {
        let r = await Categorizer.categorize(normalized: "REWE", learned: { _ in nil }, rules: rules, ai: { _ in .leisure })
        #expect(r.0 == .groceries && r.1 == .rule)
    }

    @Test func aiOnlyWhenNothingElse() async {
        let r = await Categorizer.categorize(normalized: "Unknown Shop", learned: { _ in nil }, rules: rules, ai: { _ in .leisure })
        #expect(r.0 == .leisure && r.1 == .ai)
    }

    @Test func defaultsToUncategorized() async {
        let r = await Categorizer.categorize(normalized: "Unknown Shop", learned: { _ in nil }, rules: rules)
        #expect(r.0 == .uncategorized && r.1 == .default)
    }
}

@MainActor
struct Phase2LoggerTests {
    @Test func learnedMappingApplied() async throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        context.insert(LearnedMapping(merchantKey: "rewe markt", category: Category.household.rawValue))
        try context.save()
        let outcome = try await ExpenseLogger(context: context)
            .log(merchant: "REWE Markt GmbH Berlin", amountText: "5,00", date: Date(), card: nil, source: .test)
        guard case .logged(let e) = outcome else { Issue.record("expected logged"); return }
        #expect(e.category == Category.household.rawValue)
        #expect(e.categorySource == CategorySource.learned.rawValue)
    }

    @Test func duplicateAcrossPrefix() async throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let logger = ExpenseLogger(context: context)
        try await logger.log(merchant: "SumUp *Café Luna", amountText: "4,50", date: Date(), card: nil, source: .test)
        let second = try await logger.log(merchant: "Café Luna", amountText: "4,50", date: Date(), card: nil, source: .test)
        guard case .duplicate = second else { Issue.record("expected duplicate"); return }
    }
}

@MainActor
struct CategoryAssignmentTests {
    private func make(_ context: ModelContext, _ name: String, _ cat: Category, _ src: CategorySource) -> Expense {
        let e = Expense(date: Date(), merchant: name, merchantNormalized: MerchantNormalizer.normalize(name),
                        amount: 1, category: cat.rawValue, categorySource: src.rawValue)
        context.insert(e)
        return e
    }

    @Test func manualChangeLearnsAndAppliesToOthersSkippingManual() throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let target = make(context, "Café Luna", .uncategorized, .default)
        let other = make(context, "SumUp *Café Luna", .uncategorized, .default)
        let manual = make(context, "Café Luna", .groceries, .manual)
        _ = make(context, "Other Shop", .uncategorized, .default)
        try context.save()

        try CategoryAssignment.setManually(.leisure, for: target, in: context)
        #expect(target.categorySource == CategorySource.manual.rawValue)
        let mappings = try context.fetch(FetchDescriptor<LearnedMapping>())
        #expect(mappings.count == 1 && mappings[0].merchantKey == "cafe luna")

        let similar = try CategoryAssignment.similarExpenses(to: target, category: .leisure, in: context)
        #expect(similar.count == 1 && similar[0] === other)

        try CategoryAssignment.apply(.leisure, to: similar + [manual], in: context)
        #expect(other.category == Category.leisure.rawValue)
        #expect(other.categorySource == CategorySource.learned.rawValue)
        #expect(manual.category == Category.groceries.rawValue)
    }
}
