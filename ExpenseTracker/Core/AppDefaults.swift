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
        get { decimal("defaultIncome", default: 1000) }
        nonmutating set { set(newValue, "defaultIncome") }
    }
    var budgetGroceries: Decimal {
        get { decimal("budgetGroceries", default: 180) }
        nonmutating set { set(newValue, "budgetGroceries") }
    }
    var budgetLeisure: Decimal {
        get { decimal("budgetLeisure", default: 60) }
        nonmutating set { set(newValue, "budgetLeisure") }
    }
    var budgetHousehold: Decimal {
        get { decimal("budgetHousehold", default: 40) }
        nonmutating set { set(newValue, "budgetHousehold") }
    }
    var firstUseMonth: String? {
        get { store.string(forKey: "firstUseMonth") }
        nonmutating set { store.set(newValue, forKey: "firstUseMonth") }
    }
    var fixedSeeded: Bool {
        get { store.bool(forKey: "fixedSeeded") }
        nonmutating set { store.set(newValue, forKey: "fixedSeeded") }
    }
}
