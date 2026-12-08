import Foundation

enum AnalysisPeriod: String, CaseIterable, Hashable, Sendable {
    case month
    case threeMonths
    case sixMonths
    case year

    var title: String {
        switch self {
        case .month: return "Month"
        case .threeMonths: return "3M"
        case .sixMonths: return "6M"
        case .year: return "1Y"
        }
    }

    var monthCount: Int {
        switch self {
        case .month: return 1
        case .threeMonths: return 3
        case .sixMonths: return 6
        case .year: return 12
        }
    }

    /// Calendar-month aligned inclusive range ending on the last day of `today`'s month.
    func dateRange(today: Date = Date(), calendar: Calendar = .current) -> (from: Date, to: Date) {
        let thisStart = calendar.dateInterval(of: .month, for: today)?.start ?? calendar.startOfDay(for: today)
        let from = calendar.date(byAdding: .month, value: -(monthCount - 1), to: thisStart) ?? thisStart
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: thisStart) ?? thisStart
        let to = calendar.date(byAdding: .day, value: -1, to: nextMonth) ?? thisStart
        return (from, to)
    }
}

struct MonthForecast: Equatable, Sendable {
    let dayOfMonth: Int
    let daysInMonth: Int
    let monthProgress: Double
    let fixedTotal: Decimal
    let variableSpent: Decimal
    let dailyVariableBurn: Decimal
    let projectedTotalExpenses: Decimal
    let projectedLeftOver: Decimal
}

struct KPIMetric: Equatable, Sendable {
    let value: Double
    let delta: Double?
    let series: [Double]
}

struct AnalysisKPIs: Equatable, Sendable {
    let totalSpent: KPIMetric
    let savingsRate: KPIMetric?
    let dailyVariableAvg: KPIMetric
    let fixedShare: KPIMetric
}

struct CategoryBreakdownItem: Identifiable, Equatable, Sendable {
    var id: Category { category }
    let category: Category
    let total: Decimal
}

struct TrendPoint: Equatable, Sendable {
    let monthKey: String
    let date: Date
    let value: Double
}

struct TrendRangeSeries: Identifiable, Equatable, Sendable {
    var id: String { label }
    let label: String
    let points: [TrendPoint]
}

struct TrendDatasets: Equatable, Sendable {
    let spending: [TrendRangeSeries]
    let netSaved: [TrendRangeSeries]
}

struct PeakSpendDay: Equatable, Sendable {
    let date: Date
    let amount: Decimal
}

struct DailySpendingReport: Equatable, Sendable {
    let byDay: [Date: Double]
    let noSpendDays: Int
    let spendDays: Int
    let avgOnSpendDays: Decimal
    let peakDay: PeakSpendDay?
}

struct MerchantSummary: Identifiable, Equatable, Sendable {
    var id: String { normalizedKey.lowercased() }
    let displayName: String
    let normalizedKey: String
    let total: Decimal
    let count: Int
    let primaryCategory: Category
}

enum AnalyticsCalculator {

    /// Month-end cashflow forecast for the current month only. Keeps fixed costs flat and projects variable spend linearly.
    static func forecast(
        expenses: [Expense],
        incomeEntries: [IncomeEntry],
        settings: MonthSettings,
        today: Date = Date(),
        calendar: Calendar = .current,
        baseCurrency: String = AppDefaults.standard.baseCurrency
    ) -> MonthForecast? {
        let todayKey = monthKey(for: today, calendar: calendar)
        guard settings.monthKey == todayKey,
              let daysInMonth = calendar.range(of: .day, in: .month, for: today)?.count else { return nil }
        let dayOfMonth = max(calendar.component(.day, from: today), 1)

        let counted = expenses.filter {
            $0.currency == baseCurrency && monthKey(for: $0.date, calendar: calendar) == todayKey
        }
        let fixedTotal = counted.filter(\.isFixed).reduce(Decimal(0)) { $0 + $1.amount }
        let variableSpent = counted.filter { !$0.isFixed }.reduce(Decimal(0)) { $0 + $1.amount }
        let extraIncome = incomeEntries
            .filter { monthKey(for: $0.date, calendar: calendar) == todayKey }
            .reduce(Decimal(0)) { $0 + $1.amount }
        let totalIncome = settings.income + extraIncome

        let dailyVariableBurn = max(variableSpent, 0) / Decimal(dayOfMonth)
        let projectedTotalExpenses = fixedTotal + dailyVariableBurn * Decimal(daysInMonth)
        let projectedLeftOver = totalIncome - projectedTotalExpenses

        return MonthForecast(
            dayOfMonth: dayOfMonth,
            daysInMonth: daysInMonth,
            monthProgress: Double(dayOfMonth) / Double(daysInMonth),
            fixedTotal: fixedTotal,
            variableSpent: variableSpent,
            dailyVariableBurn: dailyVariableBurn,
            projectedTotalExpenses: projectedTotalExpenses,
            projectedLeftOver: projectedLeftOver
        )
    }

    /// Computes 6-month trailing KPI series and MoM deltas ending at `monthKey`.
    static func kpis(
        expenses: [Expense],
        incomeEntries: [IncomeEntry],
        allSettings: [MonthSettings],
        monthKey endKey: String,
        today: Date = Date(),
        calendar: Calendar = .current,
        baseCurrency: String = AppDefaults.standard.baseCurrency
    ) -> AnalysisKPIs {
        let keys = (0..<6).reversed().map { addingMonths(-$0, to: endKey, calendar: calendar) }
        let todayKey = monthKey(for: today, calendar: calendar)
        let settingsByKey = Dictionary(uniqueKeysWithValues: allSettings.map { ($0.monthKey, $0) })

        struct Bucket {
            let spent: Decimal
            let fixed: Decimal
            let variable: Decimal
            let income: Decimal
            let elapsedDays: Int
        }

        let buckets: [Bucket] = keys.map { key in
            let counted = expenses.filter {
                $0.currency == baseCurrency && monthKey(for: $0.date, calendar: calendar) == key
            }
            let spent = counted.reduce(Decimal(0)) { $0 + $1.amount }
            let fixed = counted.filter(\.isFixed).reduce(Decimal(0)) { $0 + $1.amount }
            let variable = counted.filter { !$0.isFixed }.reduce(Decimal(0)) { $0 + $1.amount }
            let baseInc = settingsByKey[key]?.income ?? 0
            let extraInc = incomeEntries
                .filter { monthKey(for: $0.date, calendar: calendar) == key }
                .reduce(Decimal(0)) { $0 + $1.amount }
            let start = startOfMonth(key, calendar: calendar)
            let daysInMonth = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
            let elapsed = key == todayKey ? max(calendar.component(.day, from: today), 1) : daysInMonth
            return Bucket(spent: spent, fixed: fixed, variable: variable, income: baseInc + extraInc, elapsedDays: elapsed)
        }

        let current = buckets[5]
        let previous = buckets[4]

        let spentSeries = buckets.map { double($0.spent) }
        let spentDelta: Double? = previous.spent != 0
            ? (spentSeries[5] - spentSeries[4]) / abs(spentSeries[4])
            : nil

        let rateSeries: [Double] = buckets.map { b in
            b.income > 0 ? double((b.income - b.spent) / b.income) : 0
        }
        let savingsRate: KPIMetric? = current.income > 0
            ? KPIMetric(
                value: rateSeries[5],
                delta: previous.income > 0 ? rateSeries[5] - rateSeries[4] : nil,
                series: rateSeries
            )
            : nil

        let dailySeries: [Double] = buckets.map { b in
            double(max(b.variable, 0) / Decimal(b.elapsedDays))
        }
        let dailyDelta: Double? = dailySeries[4] > 0
            ? (dailySeries[5] - dailySeries[4]) / dailySeries[4]
            : nil

        let fixedSeries: [Double] = buckets.map { b in
            let denom = b.income > 0 ? b.income : b.spent
            return denom > 0 ? double(b.fixed / denom) : 0
        }
        let prevHasBase = previous.income > 0 || previous.spent > 0
        let fixedDelta: Double? = prevHasBase ? fixedSeries[5] - fixedSeries[4] : nil

        return AnalysisKPIs(
            totalSpent: KPIMetric(value: spentSeries[5], delta: spentDelta, series: spentSeries),
            savingsRate: savingsRate,
            dailyVariableAvg: KPIMetric(value: dailySeries[5], delta: dailyDelta, series: dailySeries),
            fixedShare: KPIMetric(value: fixedSeries[5], delta: fixedDelta, series: fixedSeries)
        )
    }

    /// Net positive base-currency spend per category within `period`, sorted descending.
    static func categoryBreakdown(
        expenses: [Expense],
        period: AnalysisPeriod,
        today: Date = Date(),
        calendar: Calendar = .current,
        baseCurrency: String = AppDefaults.standard.baseCurrency
    ) -> [CategoryBreakdownItem] {
        let range = period.dateRange(today: today, calendar: calendar)
        let fromDay = calendar.startOfDay(for: range.from)
        let toDay = calendar.startOfDay(for: range.to)

        var totals: [Category: Decimal] = [:]
        for expense in expenses where expense.currency == baseCurrency {
            let day = calendar.startOfDay(for: expense.date)
            guard day >= fromDay && day <= toDay else { continue }
            let category = Category(rawValue: expense.category) ?? .uncategorized
            totals[category, default: 0] += expense.amount
        }

        return totals
            .filter { $0.value > 0 }
            .map { CategoryBreakdownItem(category: $0.key, total: $0.value) }
            .sorted {
                if $0.total != $1.total { return $0.total > $1.total }
                return $0.category.rawValue < $1.category.rawValue
            }
    }

    /// Multi-range monthly spending and net-savings datasets (`3M`, `6M`, `1Y`, `All`).
    static func trendSeries(
        expenses: [Expense],
        incomeEntries: [IncomeEntry],
        allSettings: [MonthSettings],
        firstUseMonth: String?,
        today: Date = Date(),
        calendar: Calendar = .current,
        baseCurrency: String = AppDefaults.standard.baseCurrency
    ) -> TrendDatasets {
        let currentKey = monthKey(for: today, calendar: calendar)
        let settingsByKey = Dictionary(uniqueKeysWithValues: allSettings.map { ($0.monthKey, $0) })

        var spentByMonth: [String: Decimal] = [:]
        for expense in expenses where expense.currency == baseCurrency {
            let key = monthKey(for: expense.date, calendar: calendar)
            spentByMonth[key, default: 0] += expense.amount
        }

        var extraIncomeByMonth: [String: Decimal] = [:]
        for entry in incomeEntries {
            let key = monthKey(for: entry.date, calendar: calendar)
            extraIncomeByMonth[key, default: 0] += entry.amount
        }

        let allCount = min(max(monthDistance(from: firstUseMonth ?? currentKey, to: currentKey, calendar: calendar) + 1, 2), 60)
        let specs: [(label: String, count: Int)] = [
            ("3M", 3),
            ("6M", 6),
            ("1Y", 12),
            ("All", allCount),
        ]

        func build(valueForKey: (String) -> Double) -> [TrendRangeSeries] {
            specs.map { spec in
                let points = (0..<spec.count).reversed().map { offset -> TrendPoint in
                    let key = addingMonths(-offset, to: currentKey, calendar: calendar)
                    return TrendPoint(monthKey: key, date: startOfMonth(key, calendar: calendar), value: valueForKey(key))
                }
                return TrendRangeSeries(label: spec.label, points: points)
            }
        }

        let spending = build { key in
            double(spentByMonth[key] ?? 0)
        }
        let netSaved = build { key in
            let income = (settingsByKey[key]?.income ?? 0) + (extraIncomeByMonth[key] ?? 0)
            let spent = spentByMonth[key] ?? 0
            return double(income - spent)
        }

        return TrendDatasets(spending: spending, netSaved: netSaved)
    }

    /// Daily variable spending map (excludes fixed costs) for the trailing `weeks`, plus a 30-day summary.
    static func dailyVariableSpending(
        expenses: [Expense],
        weeks: Int = 16,
        today: Date = Date(),
        calendar: Calendar = .current,
        baseCurrency: String = AppDefaults.standard.baseCurrency
    ) -> DailySpendingReport {
        let todayStart = calendar.startOfDay(for: today)
        let windowStart = calendar.date(byAdding: .day, value: -(max(weeks, 1) * 7), to: todayStart) ?? todayStart
        let thirtyStart = calendar.date(byAdding: .day, value: -29, to: todayStart) ?? todayStart

        var totalsByDay: [Date: Decimal] = [:]
        for expense in expenses where expense.currency == baseCurrency && !expense.isFixed {
            let day = calendar.startOfDay(for: expense.date)
            guard day >= windowStart && day <= todayStart else { continue }
            totalsByDay[day, default: 0] += expense.amount
        }

        var positiveByDay: [Date: Double] = [:]
        var spendDays30 = 0
        var sum30 = Decimal(0)
        var peak: PeakSpendDay?

        for (day, total) in totalsByDay where total > 0 {
            positiveByDay[day] = double(total)
            if day >= thirtyStart && day <= todayStart {
                spendDays30 += 1
                sum30 += total
                if let currentPeak = peak {
                    if total > currentPeak.amount || (total == currentPeak.amount && day > currentPeak.date) {
                        peak = PeakSpendDay(date: day, amount: total)
                    }
                } else {
                    peak = PeakSpendDay(date: day, amount: total)
                }
            }
        }

        let noSpendDays = max(30 - spendDays30, 0)
        let avgOnSpendDays = spendDays30 > 0 ? sum30 / Decimal(spendDays30) : 0

        return DailySpendingReport(
            byDay: positiveByDay,
            noSpendDays: noSpendDays,
            spendDays: spendDays30,
            avgOnSpendDays: avgOnSpendDays,
            peakDay: peak
        )
    }

    /// Top variable merchants in `period`, grouped case-insensitively by normalized merchant name.
    static func topMerchants(
        expenses: [Expense],
        period: AnalysisPeriod,
        limit: Int = 5,
        today: Date = Date(),
        calendar: Calendar = .current,
        baseCurrency: String = AppDefaults.standard.baseCurrency
    ) -> [MerchantSummary] {
        let range = period.dateRange(today: today, calendar: calendar)
        let fromDay = calendar.startOfDay(for: range.from)
        let toDay = calendar.startOfDay(for: range.to)

        struct Group {
            var displayName: String
            var normalizedKey: String
            var latestDate: Date
            var total: Decimal
            var count: Int
            var categoryCounts: [Category: Int]
        }

        var groups: [String: Group] = [:]
        for expense in expenses where expense.currency == baseCurrency && !expense.isFixed {
            let day = calendar.startOfDay(for: expense.date)
            guard day >= fromDay && day <= toDay else { continue }

            let trimmedNorm = expense.merchantNormalized.trimmingCharacters(in: .whitespacesAndNewlines)
            let normKey = trimmedNorm.isEmpty ? expense.displayMerchant : trimmedNorm
            let bucketKey = normKey.lowercased()
            let category = Category(rawValue: expense.category) ?? .uncategorized

            if var existing = groups[bucketKey] {
                existing.total += expense.amount
                existing.count += 1
                existing.categoryCounts[category, default: 0] += 1
                if expense.date >= existing.latestDate {
                    existing.latestDate = expense.date
                    existing.displayName = expense.displayMerchant
                    existing.normalizedKey = normKey
                }
                groups[bucketKey] = existing
            } else {
                groups[bucketKey] = Group(
                    displayName: expense.displayMerchant,
                    normalizedKey: normKey,
                    latestDate: expense.date,
                    total: expense.amount,
                    count: 1,
                    categoryCounts: [category: 1]
                )
            }
        }

        return groups.values
            .filter { $0.total > 0 }
            .sorted {
                if $0.total != $1.total { return $0.total > $1.total }
                return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
            .prefix(max(limit, 0))
            .map { group in
                let primary = group.categoryCounts
                    .sorted {
                        if $0.value != $1.value { return $0.value > $1.value }
                        return $0.key.rawValue < $1.key.rawValue
                    }
                    .first?.key ?? .uncategorized
                return MerchantSummary(
                    displayName: group.displayName,
                    normalizedKey: group.normalizedKey,
                    total: group.total,
                    count: group.count,
                    primaryCategory: primary
                )
            }
    }

    /// Global count of expenses flagged `needsReview`, matching `ExpenseFilter(reviewOnly: true)` 1:1.
    static func reviewCount(expenses: [Expense]) -> Int {
        expenses.filter(\.needsReview).count
    }

    // MARK: Calendar Helpers

    private static func monthKey(for date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    private static func startOfMonth(_ key: String, calendar: Calendar) -> Date {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return Date() }
        var comps = DateComponents()
        comps.year = p[0]
        comps.month = p[1]
        comps.day = 1
        return calendar.date(from: comps) ?? Date()
    }

    private static func addingMonths(_ months: Int, to key: String, calendar: Calendar) -> String {
        let base = startOfMonth(key, calendar: calendar)
        let shifted = calendar.date(byAdding: .month, value: months, to: base) ?? base
        return monthKey(for: shifted, calendar: calendar)
    }

    private static func monthDistance(from startKey: String, to endKey: String, calendar: Calendar) -> Int {
        let start = startOfMonth(startKey, calendar: calendar)
        let end = startOfMonth(endKey, calendar: calendar)
        return calendar.dateComponents([.month], from: start, to: end).month ?? 0
    }

    private static func double(_ value: Decimal) -> Double {
        NSDecimalNumber(decimal: value).doubleValue
    }
}
