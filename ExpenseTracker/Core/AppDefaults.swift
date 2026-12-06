import Foundation

/// Small UserDefaults-backed store for default income/budgets and first-launch bookkeeping.
struct AppDefaults {
    let store: UserDefaults

    static let standard = AppDefaults(store: .standard)

    private func decimal(_ key: String, default value: Decimal) -> Decimal {
        store.string(forKey: key).flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) } ?? value
    }

    private func set(_ value: Decimal, _ key: String) {
        store.set("\(value)", forKey: key)
    }

    var income: Decimal {
        get { decimal("defaultIncome", default: 0) }
        nonmutating set { set(newValue, "defaultIncome") }
    }
    var budgetGroceries: Decimal {
        get { decimal("budgetGroceries", default: 0) }
        nonmutating set { set(newValue, "budgetGroceries") }
    }
    var budgetLeisure: Decimal {
        get { decimal("budgetLeisure", default: 0) }
        nonmutating set { set(newValue, "budgetLeisure") }
    }
    var budgetHousehold: Decimal {
        get { decimal("budgetHousehold", default: 0) }
        nonmutating set { set(newValue, "budgetHousehold") }
    }
    /// Uppercased ISO 4217 code of the currency that counts in totals.
    var baseCurrency: String {
        get { store.string(forKey: "baseCurrency") ?? "EUR" }
        nonmutating set { store.set(newValue.uppercased(), forKey: "baseCurrency") }
    }
    /// Fraction of a budget (0...1) at which a category turns to warning.
    var warningThreshold: Decimal {
        get { min(max(decimal("warningThreshold", default: 0.8), 0), 1) }
        nonmutating set { set(newValue, "warningThreshold") }
    }
    var firstUseMonth: String? {
        get { store.string(forKey: "firstUseMonth") }
        nonmutating set { store.set(newValue, forKey: "firstUseMonth") }
    }
    var fixedSeeded: Bool {
        get { store.bool(forKey: "fixedSeeded") }
        nonmutating set { store.set(newValue, forKey: "fixedSeeded") }
    }

    var onboardingCompleted: Bool {
        get { store.bool(forKey: "onboardingCompleted") }
        nonmutating set { store.set(newValue, forKey: "onboardingCompleted") }
    }

    /// One-time: installs that predate user-entered defaults keep the old hardcoded income/budgets.
    func migrateLegacyDefaultsIfNeeded() {
        let doneKey = "legacyDefaultsMigrated"
        guard !store.bool(forKey: doneKey) else { return }
        store.set(true, forKey: doneKey)
        guard fixedSeeded else { return }
        for (key, value) in [("defaultIncome", 1000), ("budgetGroceries", 180), ("budgetLeisure", 60), ("budgetHousehold", 40)]
        where store.object(forKey: key) == nil {
            store.set("\(value)", forKey: key)
        }
    }
}

extension Formatters {
    /// Formats an amount in the user's base currency.
    static func base(_ value: Decimal) -> String {
        currency(value, code: AppDefaults.standard.baseCurrency)
    }
}
