import Foundation

enum DateRangePreset: CaseIterable {
    case thisMonth, lastMonth, last3Months

    var title: String {
        switch self {
        case .thisMonth: return "This month"
        case .lastMonth: return "Last month"
        case .last3Months: return "Last 3 months"
        }
    }

    /// Inclusive day range. "Last 3 months" covers the current and the two previous calendar months.
    func range(now: Date = Date(), calendar: Calendar = .current) -> (from: Date, to: Date) {
        let thisStart = calendar.dateInterval(of: .month, for: now)?.start ?? calendar.startOfDay(for: now)
        func monthEnd(_ start: Date) -> Date {
            let next = calendar.date(byAdding: .month, value: 1, to: start) ?? start
            return calendar.date(byAdding: .day, value: -1, to: next) ?? start
        }
        switch self {
        case .thisMonth:
            return (thisStart, monthEnd(thisStart))
        case .lastMonth:
            let start = calendar.date(byAdding: .month, value: -1, to: thisStart) ?? thisStart
            return (start, monthEnd(start))
        case .last3Months:
            let start = calendar.date(byAdding: .month, value: -2, to: thisStart) ?? thisStart
            return (start, monthEnd(thisStart))
        }
    }
}

struct ExpenseFilter: Equatable {
    var category: Category?
    var from: Date?
    var to: Date?
    var reviewOnly = false
    var search = ""
    var merchantNormalizedExact: String?
    var excludeFixed = false

    private var trimmedSearch: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Category, date range or review filters (the search text is not a chip).
    var hasChips: Bool { category != nil || from != nil || to != nil || reviewOnly }
    var isActive: Bool { hasChips || !trimmedSearch.isEmpty || merchantNormalizedExact != nil || excludeFixed }

    mutating func clearChips() {
        category = nil; from = nil; to = nil; reviewOnly = false
    }

    /// Date bounds are inclusive by calendar day.
    func matches(_ e: Expense, calendar: Calendar = .current) -> Bool {
        if let category, e.category != category.rawValue { return false }
        let day = calendar.startOfDay(for: e.date)
        if let from, day < calendar.startOfDay(for: from) { return false }
        if let to, day > calendar.startOfDay(for: to) { return false }
        if reviewOnly && !e.needsReview { return false }
        if excludeFixed && e.isFixed { return false }
        if let exact = merchantNormalizedExact?.trimmingCharacters(in: .whitespacesAndNewlines), !exact.isEmpty {
            let key = e.merchantNormalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? e.displayMerchant
                : e.merchantNormalized
            if key.caseInsensitiveCompare(exact) != .orderedSame { return false }
        }
        let q = trimmedSearch
        if !q.isEmpty,
           !e.merchant.localizedCaseInsensitiveContains(q),
           !e.merchantNormalized.localizedCaseInsensitiveContains(q) { return false }
        return true
    }

    func apply(to expenses: [Expense], calendar: Calendar = .current) -> [Expense] {
        expenses.filter { matches($0, calendar: calendar) }
    }

    /// e.g. "1 Nov – 30 Nov", "From 1 Nov", "Until 30 Nov".
    func dateChipTitle(calendar: Calendar = .current) -> String? {
        func f(_ d: Date) -> String {
            var style = Date.FormatStyle(locale: Locale(identifier: "en_GB"), calendar: calendar)
            style.timeZone = calendar.timeZone
            return d.formatted(style.day().month(.abbreviated))
        }
        switch (from, to) {
        case let (a?, b?): return "\(f(a)) \u{2013} \(f(b))"
        case let (a?, nil): return "From \(f(a))"
        case let (nil, b?): return "Until \(f(b))"
        default: return nil
        }
    }
}
