import Foundation
import SwiftData

struct OnboardingFixedRow: Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var amountText = ""
}

struct OnboardingInput: Equatable {
    var income: Decimal
    var fixed: [(name: String, amount: Decimal)]

    static func == (l: OnboardingInput, r: OnboardingInput) -> Bool {
        l.income == r.income && l.fixed.count == r.fixed.count
            && zip(l.fixed, r.fixed).allSatisfy { $0.name == $1.name && $0.amount == $1.amount }
    }
}

enum Onboarding {
    /// Onboarding shows on a fresh install only. Installs that already hold data (and ran the old first-use seeding) skip it.
    static func shouldShow(completed: Bool, fixedSeeded: Bool, hasData: Bool, income: Decimal, forced: Bool = false) -> Bool {
        if forced { return true }
        if completed { return false }
        return !(fixedSeeded && (hasData || income > 0))
    }

    /// Call once at launch, before anything seeds defaults: marks existing installs as completed.
    @MainActor
    static func resolveAtLaunch(defaults: AppDefaults = .standard, context: ModelContext) {
        guard !defaults.onboardingCompleted else { return }
        var expense = FetchDescriptor<Expense>()
        expense.fetchLimit = 1
        var fixed = FetchDescriptor<FixedCostItem>()
        fixed.fetchLimit = 1
        let hasData = ((try? context.fetch(expense))?.isEmpty == false) || ((try? context.fetch(fixed))?.isEmpty == false)
        if !shouldShow(completed: false, fixedSeeded: defaults.fixedSeeded, hasData: hasData, income: defaults.income) {
            defaults.onboardingCompleted = true
        }
    }

    /// Income may be empty (0). Blank fixed rows are ignored; a half-filled row or unparsable amount is invalid (nil).
    static func parse(incomeText: String, rows: [OnboardingFixedRow], currency: String = AppDefaults.standard.baseCurrency) -> OnboardingInput? {
        var income: Decimal = 0
        if !incomeText.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let v = try? AmountParser.parse(incomeText, defaultCurrency: currency).value, v >= 0 else { return nil }
            income = v
        }
        var fixed: [(name: String, amount: Decimal)] = []
        for row in rows {
            let name = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let amount = row.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty && amount.isEmpty { continue }
            guard !name.isEmpty, let v = try? AmountParser.parse(amount, defaultCurrency: currency).value, v >= 0 else { return nil }
            fixed.append((name, v))
        }
        return OnboardingInput(income: income, fixed: fixed)
    }

    /// Stores income + fixed items as defaults and makes the current month reflect them.
    @MainActor
    static func save(_ input: OnboardingInput, context: ModelContext, defaults: AppDefaults = .standard,
                     now: @escaping () -> Date = { Date() }) throws {
        defaults.income = input.income
        for item in try context.fetch(FetchDescriptor<FixedCostItem>()) { context.delete(item) }
        for (i, item) in input.fixed.enumerated() {
            context.insert(FixedCostItem(name: item.name, amount: item.amount, order: i))
        }
        try context.save()
        let service = MonthService(context: context, defaults: defaults, now: now)
        // The month may already exist (created behind the cover), so apply income and regenerate fixed expenses.
        try service.ensureMonth(service.currentKey)
        try service.applyDefaultsChange()
        try service.applyTemplateChange()
        defaults.onboardingCompleted = true
    }

    @MainActor
    static func skip(defaults: AppDefaults = .standard) {
        defaults.onboardingCompleted = true
    }
}
