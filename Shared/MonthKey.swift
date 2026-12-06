import Foundation

/// "yyyy-MM" month keys in the current calendar/time zone.
enum MonthKey {
    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar.current
        f.timeZone = Calendar.current.timeZone
        f.dateFormat = format
        return f
    }

    static func key(for date: Date) -> String {
        formatter("yyyy-MM").string(from: date)
    }

    /// First day of the month, 00:00.
    static func startDate(_ key: String) -> Date {
        formatter("yyyy-MM").date(from: key) ?? Date()
    }

    static func adding(_ months: Int, to key: String) -> String {
        let d = Calendar.current.date(byAdding: .month, value: months, to: startDate(key)) ?? startDate(key)
        return Self.key(for: d)
    }

    /// English title, e.g. "December 2026".
    static func title(_ key: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.timeZone = Calendar.current.timeZone
        f.dateFormat = "MMMM yyyy"
        return f.string(from: startDate(key))
    }

    static func shortTitle(_ key: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.timeZone = Calendar.current.timeZone
        f.dateFormat = "MMM"
        return f.string(from: startDate(key))
    }
}
