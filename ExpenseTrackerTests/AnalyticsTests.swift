import Testing
import Foundation
@testable import ExpenseTracker

private func dec(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

private var utcCal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private func utcDay(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    utcCal.date(from: DateComponents(timeZone: TimeZone(identifier: "UTC"), year: y, month: m, day: d, hour: h))!
}

private func makeExpense(
    _ date: Date,
    merchant: String = "REWE",
    normalized: String? = nil,
    amount: String,
    category: Category = .groceries,
    currency: String = "EUR",
    isFixed: Bool = false,
    needsReview: Bool = false
) -> Expense {
    Expense(
        date: date,
        merchant: merchant,
        merchantNormalized: normalized ?? merchant,
        amount: dec(amount),
        currency: currency,
        category: category.rawValue,
        needsReview: needsReview,
        isFixed: isFixed
    )
}

struct AnalyticsCalculatorTests {

    @Test func forecastSeparatesFixedFromVariable() {
        let settings = MonthSettings(monthKey: "2026-06", income: dec("2000"))
        let expenses = [
            makeExpense(utcDay(2026, 6, 1), merchant: "Rent", amount: "800", category: .fixed, isFixed: true),
            makeExpense(utcDay(2026, 6, 3), merchant: "REWE", amount: "180", category: .groceries),
            makeExpense(utcDay(2026, 6, 9), merchant: "Cafe", amount: "120", category: .leisure),
        ]

        let forecast = AnalyticsCalculator.forecast(
            expenses: expenses,
            incomeEntries: [],
            settings: settings,
            today: utcDay(2026, 6, 10),
            calendar: utcCal,
            baseCurrency: "EUR"
        )

        #expect(forecast != nil)
        #expect(forecast?.dayOfMonth == 10)
        #expect(forecast?.daysInMonth == 30)
        #expect(abs((forecast?.monthProgress ?? 0) - (10.0 / 30.0)) < 0.0001)
        #expect(forecast?.fixedTotal == dec("800"))
        #expect(forecast?.variableSpent == dec("300"))
        #expect(forecast?.dailyVariableBurn == dec("30"))
        #expect(forecast?.projectedTotalExpenses == dec("1700"))
        #expect(forecast?.projectedLeftOver == dec("300"))
    }

    @Test func forecastNonCurrentMonthIsNil() {
        let settings = MonthSettings(monthKey: "2026-05", income: dec("2000"))
        let forecast = AnalyticsCalculator.forecast(
            expenses: [],
            incomeEntries: [],
            settings: settings,
            today: utcDay(2026, 6, 10),
            calendar: utcCal,
            baseCurrency: "EUR"
        )
        #expect(forecast == nil)
    }

    @Test func forecastExcludesForeignCurrencyAndNetsRefunds() {
        let settings = MonthSettings(monthKey: "2026-06", income: dec("1500"))
        let extra = IncomeEntry(date: utcDay(2026, 6, 5), source: "Bonus", amount: dec("200"))
        let expenses = [
            makeExpense(utcDay(2026, 6, 1), merchant: "Rent", amount: "500", category: .fixed, isFixed: true),
            makeExpense(utcDay(2026, 6, 4), merchant: "Shop", amount: "200", category: .household),
            makeExpense(utcDay(2026, 6, 6), merchant: "Shop refund", amount: "-50", category: .household),
            makeExpense(utcDay(2026, 6, 7), merchant: "Notion", amount: "99", category: .uncategorized, currency: "USD"),
        ]

        let forecast = AnalyticsCalculator.forecast(
            expenses: expenses,
            incomeEntries: [extra],
            settings: settings,
            today: utcDay(2026, 6, 15),
            calendar: utcCal,
            baseCurrency: "EUR"
        )

        #expect(forecast?.variableSpent == dec("150"))
        #expect(forecast?.dailyVariableBurn == dec("10"))
        #expect(forecast?.projectedTotalExpenses == dec("800"))
        #expect(forecast?.projectedLeftOver == dec("900"))
    }

    @Test func analysisPeriodDateRangeIsCalendarAlignedAndCapsAtMonthEnd() {
        let today = utcDay(2026, 12, 8)
        let m = AnalysisPeriod.month.dateRange(today: today, calendar: utcCal)
        let m3 = AnalysisPeriod.threeMonths.dateRange(today: today, calendar: utcCal)
        let m6 = AnalysisPeriod.sixMonths.dateRange(today: today, calendar: utcCal)
        let y1 = AnalysisPeriod.year.dateRange(today: today, calendar: utcCal)

        #expect(utcCal.isDate(m.from, inSameDayAs: utcDay(2026, 12, 1)))
        #expect(utcCal.isDate(m.to, inSameDayAs: utcDay(2026, 12, 31)))
        #expect(utcCal.isDate(m3.from, inSameDayAs: utcDay(2026, 10, 1)))
        #expect(utcCal.isDate(m3.to, inSameDayAs: utcDay(2026, 12, 31)))
        #expect(utcCal.isDate(m6.from, inSameDayAs: utcDay(2026, 7, 1)))
        #expect(utcCal.isDate(m6.to, inSameDayAs: utcDay(2026, 12, 31)))
        #expect(utcCal.isDate(y1.from, inSameDayAs: utcDay(2026, 1, 1)))
        #expect(utcCal.isDate(y1.to, inSameDayAs: utcDay(2026, 12, 31)))
    }

    @Test func categoryBreakdownCapsAtMonthEndAndSkipsZeroOrNegativeNets() {
        let today = utcDay(2026, 12, 8)
        let expenses = [
            makeExpense(utcDay(2026, 12, 1), merchant: "Rent", amount: "600", category: .fixed, isFixed: true),
            makeExpense(utcDay(2026, 12, 4), merchant: "REWE", amount: "120", category: .groceries),
            makeExpense(utcDay(2026, 12, 5), merchant: "Zalando", amount: "40", category: .household),
            makeExpense(utcDay(2026, 12, 6), merchant: "Zalando return", amount: "-60", category: .household),
            makeExpense(utcDay(2026, 12, 7), merchant: "USD item", amount: "50", category: .leisure, currency: "USD"),
            makeExpense(utcDay(2027, 1, 1), merchant: "Next month rent", amount: "600", category: .fixed, isFixed: true),
        ]

        let items = AnalyticsCalculator.categoryBreakdown(
            expenses: expenses,
            period: .month,
            today: today,
            calendar: utcCal,
            baseCurrency: "EUR"
        )

        #expect(items.map(\.category) == [.fixed, .groceries])
        #expect(items.map(\.total) == [dec("600"), dec("120")])
    }

    @Test func kpisHandleZeroIncomeAndZeroPreviousMonth() {
        let today = utcDay(2026, 12, 10)
        let expenses = [
            makeExpense(utcDay(2026, 12, 1), merchant: "Rent", amount: "500", category: .fixed, isFixed: true),
            makeExpense(utcDay(2026, 12, 4), merchant: "REWE", amount: "100", category: .groceries),
        ]
        let settings = [MonthSettings(monthKey: "2026-12", income: 0)]

        let kpis = AnalyticsCalculator.kpis(
            expenses: expenses,
            incomeEntries: [],
            allSettings: settings,
            monthKey: "2026-12",
            today: today,
            calendar: utcCal,
            baseCurrency: "EUR"
        )

        #expect(kpis.totalSpent.value == 600)
        #expect(kpis.totalSpent.delta == nil)
        #expect(kpis.totalSpent.series.count == 6)
        #expect(kpis.savingsRate == nil)
        #expect(kpis.dailyVariableAvg.value == 10)
        #expect(kpis.dailyVariableAvg.delta == nil)
        #expect(abs(kpis.fixedShare.value - (500.0 / 600.0)) < 0.0001)
        #expect(!kpis.fixedShare.value.isNaN && !kpis.fixedShare.value.isInfinite)
    }

    @Test func kpisComputeMonthOverMonthDeltasAndSavingsRate() {
        let today = utcDay(2026, 12, 10)
        let settings = [
            MonthSettings(monthKey: "2026-11", income: dec("2000")),
            MonthSettings(monthKey: "2026-12", income: dec("2000")),
        ]
        let expenses = [
            makeExpense(utcDay(2026, 11, 1), merchant: "Rent", amount: "600", category: .fixed, isFixed: true),
            makeExpense(utcDay(2026, 11, 5), merchant: "REWE", amount: "400", category: .groceries),
            makeExpense(utcDay(2026, 12, 1), merchant: "Rent", amount: "600", category: .fixed, isFixed: true),
            makeExpense(utcDay(2026, 12, 5), merchant: "REWE", amount: "200", category: .groceries),
        ]

        let kpis = AnalyticsCalculator.kpis(
            expenses: expenses,
            incomeEntries: [],
            allSettings: settings,
            monthKey: "2026-12",
            today: today,
            calendar: utcCal,
            baseCurrency: "EUR"
        )

        #expect(kpis.totalSpent.value == 800)
        #expect(abs((kpis.totalSpent.delta ?? 0) - (-0.2)) < 0.0001)
        #expect(abs((kpis.savingsRate?.value ?? 0) - 0.6) < 0.0001)
        #expect(abs((kpis.savingsRate?.delta ?? 0) - 0.1) < 0.0001)
    }

    @Test func trendSeriesBuildsSpendingAndNetSavedRanges() {
        let today = utcDay(2026, 12, 10)
        let settings = [
            MonthSettings(monthKey: "2026-10", income: dec("2000")),
            MonthSettings(monthKey: "2026-11", income: dec("2000")),
            MonthSettings(monthKey: "2026-12", income: dec("2000")),
        ]
        let expenses = [
            makeExpense(utcDay(2026, 10, 5), amount: "500"),
            makeExpense(utcDay(2026, 11, 5), amount: "700"),
            makeExpense(utcDay(2026, 12, 5), amount: "400"),
        ]

        let trends = AnalyticsCalculator.trendSeries(
            expenses: expenses,
            incomeEntries: [],
            allSettings: settings,
            firstUseMonth: "2026-10",
            today: today,
            calendar: utcCal,
            baseCurrency: "EUR"
        )

        #expect(trends.spending.map(\.label) == ["3M", "6M", "1Y", "All"])
        #expect(trends.spending[0].points.map(\.value) == [500, 700, 400])
        #expect(trends.netSaved[0].points.map(\.value) == [1500, 1300, 1600])
        #expect(trends.spending[3].points.count == 3)
    }

    @Test func dailyVariableSpendingExcludesFixedAndComputesSummary() {
        let today = utcDay(2026, 12, 10)
        let expenses = [
            makeExpense(utcDay(2026, 12, 1), merchant: "Rent", amount: "800", category: .fixed, isFixed: true),
            makeExpense(utcDay(2026, 12, 8, 9), merchant: "Bakery", amount: "10", category: .groceries),
            makeExpense(utcDay(2026, 12, 8, 18), merchant: "REWE", amount: "30", category: .groceries),
            makeExpense(utcDay(2026, 12, 9), merchant: "Cafe", amount: "20", category: .leisure),
            makeExpense(utcDay(2026, 12, 10), merchant: "Refund", amount: "-15", category: .household),
        ]

        let report = AnalyticsCalculator.dailyVariableSpending(
            expenses: expenses,
            weeks: 16,
            today: today,
            calendar: utcCal,
            baseCurrency: "EUR"
        )

        #expect(report.byDay.count == 2)
        #expect(report.byDay[utcDay(2026, 12, 8, 0)] == 40)
        #expect(report.byDay[utcDay(2026, 12, 9, 0)] == 20)
        #expect(report.byDay[utcDay(2026, 12, 1, 0)] == nil)
        #expect(report.spendDays == 2)
        #expect(report.noSpendDays == 28)
        #expect(report.avgOnSpendDays == dec("30"))
        #expect(report.peakDay?.amount == dec("40"))
    }

    @Test func topMerchantsGroupsByNormalizedAndSortsDescending() {
        let today = utcDay(2026, 12, 10)
        let expenses = [
            makeExpense(utcDay(2026, 12, 1), merchant: "Rent", amount: "900", category: .fixed, isFixed: true),
            makeExpense(utcDay(2026, 12, 2), merchant: "REWE Markt", normalized: "REWE", amount: "45", category: .groceries),
            makeExpense(utcDay(2026, 12, 5), merchant: "REWE", normalized: "REWE", amount: "55", category: .groceries),
            makeExpense(utcDay(2026, 12, 6), merchant: "Lidl", normalized: "Lidl", amount: "60", category: .groceries),
            makeExpense(utcDay(2026, 12, 7), merchant: "Amazon", normalized: "Amazon", amount: "200", category: .household, currency: "USD"),
        ]

        let top = AnalyticsCalculator.topMerchants(
            expenses: expenses,
            period: .month,
            limit: 5,
            today: today,
            calendar: utcCal,
            baseCurrency: "EUR"
        )

        #expect(top.count == 2)
        #expect(top[0].normalizedKey == "REWE")
        #expect(top[0].total == dec("100"))
        #expect(top[0].count == 2)
        #expect(top[1].normalizedKey == "Lidl")
        #expect(top[1].total == dec("60"))
    }

    @Test func reviewCountMatchesNeedsReviewGlobally() {
        let expenses = [
            makeExpense(utcDay(2026, 11, 29), amount: "20", needsReview: true),
            makeExpense(utcDay(2026, 12, 5), amount: "15", currency: "USD", needsReview: true),
            makeExpense(utcDay(2026, 12, 6), amount: "30", currency: "USD", needsReview: false),
            makeExpense(utcDay(2026, 12, 7), amount: "10", needsReview: false),
        ]

        #expect(AnalyticsCalculator.reviewCount(expenses: expenses) == 2)
    }

    @Test func expenseFilterExactMerchantAndExcludeFixed() {
        let rewe = makeExpense(utcDay(2026, 12, 5), merchant: "REWE", normalized: "REWE", amount: "20")
        let reweCity = makeExpense(utcDay(2026, 12, 6), merchant: "REWE City", normalized: "REWE City", amount: "15")
        let fixedRewe = makeExpense(utcDay(2026, 12, 1), merchant: "REWE", normalized: "REWE", amount: "50", isFixed: true)

        var filter = ExpenseFilter()
        filter.merchantNormalizedExact = "rewe"
        filter.excludeFixed = true

        let matches = filter.apply(to: [rewe, reweCity, fixedRewe], calendar: utcCal)
        #expect(matches.count == 1)
        #expect(matches[0].id == rewe.id)
    }
}

struct LocaleDecimalSplitterTests {
    @Test func detectsGermanDecimalSeparatorFromCurrencyFormat() {
        let format = FloatingPointFormatStyle<Double>.Currency(code: "EUR").locale(Locale(identifier: "de_DE"))
        #expect(LocaleDecimalSplitter.separator(of: format) == ",")
    }

    @Test func splitsGermanCurrencyDecimalsAndNeverSplitsThousandsDot() {
        let withCents = LocaleDecimalSplitter.split("1.234,56\u{00A0}€", separator: ",")
        #expect(withCents.whole == "1.234")
        #expect(withCents.fraction == ",56\u{00A0}€")

        let wholeOnly = LocaleDecimalSplitter.split("1.234\u{00A0}€", separator: ",")
        #expect(wholeOnly.whole == "1.234\u{00A0}€")
        #expect(wholeOnly.fraction == "")
    }

    @Test func scrubChartBarBoundsAnchorAtZeroForPositiveAndMixedValues() {
        let positive = ScrubChartBarScale.bounds(of: [1056, 1358])
        #expect(positive.lo == 0)
        #expect(positive.hi == 1358)
        let decNorm = ScrubChartBarScale.normalize(1056, bounds: positive)
        #expect(abs(decNorm - (1056.0 / 1358.0)) < 0.0001)

        let mixed = ScrubChartBarScale.bounds(of: [-200, 800])
        #expect(mixed.lo == -200)
        #expect(mixed.hi == 800)
        #expect(abs(ScrubChartBarScale.normalize(0, bounds: mixed) - 0.2) < 0.0001)
    }
}
