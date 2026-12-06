import Testing
import Foundation
@testable import ExpenseTracker

private func dec(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    cal.date(from: DateComponents(timeZone: TimeZone(identifier: "UTC"), year: y, month: m, day: d, hour: h))!
}

struct DailyAllowanceTests {
    @Test func midMonth() {
        let a = MonthCalculator.dailyAllowance(leftOver: 300, monthKey: "2026-06", today: day(2026, 6, 21), calendar: cal)
        #expect(a == DailyAllowance(daysLeft: 10, perDay: 30))
    }

    @Test func lastDay() {
        let a = MonthCalculator.dailyAllowance(leftOver: 45, monthKey: "2026-06", today: day(2026, 6, 30), calendar: cal)
        #expect(a == DailyAllowance(daysLeft: 1, perDay: 45))
    }

    @Test func negativeLeftOverGivesZero() {
        let a = MonthCalculator.dailyAllowance(leftOver: -50, monthKey: "2026-06", today: day(2026, 6, 10), calendar: cal)
        #expect(a?.perDay == 0 && a?.daysLeft == 21)
    }

    @Test func nonCurrentMonthIsNil() {
        #expect(MonthCalculator.dailyAllowance(leftOver: 100, monthKey: "2026-05", today: day(2026, 6, 10), calendar: cal) == nil)
        #expect(MonthCalculator.dailyAllowance(leftOver: 100, monthKey: "2026-07", today: day(2026, 6, 10), calendar: cal) == nil)
    }
}

struct MonthGroupingTests {
    private func expense(_ date: Date, _ amount: String, currency: String = "EUR") -> Expense {
        Expense(date: date, merchant: "M", merchantNormalized: "M", amount: dec(amount), currency: currency)
    }

    @Test func ordersNewestMonthFirstAndTitles() {
        let items = [
            expense(day(2026, 4, 15), "1"),
            expense(day(2026, 6, 15, 9), "2"),
            expense(day(2026, 5, 15), "3"),
            expense(day(2026, 6, 20, 15), "4"),
        ]
        let groups = MonthGrouping.group(items, baseCurrency: "EUR")
        #expect(groups.map(\.key) == ["2026-06", "2026-05", "2026-04"])
        #expect(groups.map(\.title) == ["June 2026", "May 2026", "April 2026"])
        #expect(groups[0].expenses.map(\.amount) == [dec("4"), dec("2")])
    }

    @Test func totalsExcludeForeignCurrencyAndNetRefunds() {
        let items = [
            expense(day(2026, 6, 15, 9), "10"),
            expense(day(2026, 6, 16, 10), "-3"),
            expense(day(2026, 6, 17, 11), "99", currency: "USD"),
            expense(day(2026, 5, 17, 11), "5"),
        ]
        let groups = MonthGrouping.group(items, baseCurrency: "EUR")
        #expect(groups.count == 2)
        #expect(groups[0].total == dec("7"))
        #expect(groups[0].expenses.count == 3)
        #expect(groups[1].total == dec("5"))
    }
}

struct CategoryLookupTests {
    @Test func safeLookup() {
        #expect(Category.from("Groceries") == .groceries)
        #expect(Category.from("nonsense") == .uncategorized)
    }
}
