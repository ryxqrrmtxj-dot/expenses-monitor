import Foundation
import SwiftData

@Model
final class MonthSettings {
    @Attribute(.unique) var monthKey: String
    var income: Decimal
    var budgetGroceries: Decimal
    var budgetLeisure: Decimal
    var budgetHousehold: Decimal
    var fixedGenerated: Bool

    init(monthKey: String, income: Decimal = 1000, budgetGroceries: Decimal = 180,
         budgetLeisure: Decimal = 60, budgetHousehold: Decimal = 40, fixedGenerated: Bool = false) {
        self.monthKey = monthKey
        self.income = income
        self.budgetGroceries = budgetGroceries
        self.budgetLeisure = budgetLeisure
        self.budgetHousehold = budgetHousehold
        self.fixedGenerated = fixedGenerated
    }
}

@Model
final class IncomeEntry {
    var id: UUID
    var date: Date
    var source: String
    var note: String
    var amount: Decimal

    init(id: UUID = UUID(), date: Date, source: String, note: String = "", amount: Decimal) {
        self.id = id
        self.date = date
        self.source = source
        self.note = note
        self.amount = amount
    }
}

@Model
final class FixedCostItem {
    var id: UUID
    var name: String
    var amount: Decimal
    var order: Int

    init(id: UUID = UUID(), name: String, amount: Decimal, order: Int) {
        self.id = id
        self.name = name
        self.amount = amount
        self.order = order
    }
}
