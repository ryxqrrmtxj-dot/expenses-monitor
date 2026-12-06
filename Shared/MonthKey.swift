import Foundation

/// "yyyy-MM" month keys in the current calendar/time zone.
enum MonthKey {
    // Hot path (called per expense in every summary/filter/export): no DateFormatter allocation.
    static func key(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    /// First day of the month, 00:00.
    static func startDate(_ key: String) -> Date {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return Date() }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1])) ?? Date()
    }

    static func adding(_ months: Int, to key: String) -> String {
        let d = Calendar.current.date(byAdding: .month, value: months, to: startDate(key)) ?? startDate(key)
        return Self.key(for: d)
    }

    /// English title, e.g. "December 2026".
    static func title(_ key: String) -> String {
        startDate(key).formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "en_US")))
    }

    static func shortTitle(_ key: String) -> String {
        startDate(key).formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "en_US")))
    }
}
