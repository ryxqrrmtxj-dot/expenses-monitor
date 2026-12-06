import Foundation

enum Formatters {
    static let locale = Locale(identifier: "de_DE")

    static func eur(_ value: Decimal) -> String {
        currency(value, code: "EUR")
    }

    static func currency(_ value: Decimal, code: String) -> String {
        value.formatted(.currency(code: code).locale(locale))
    }

    static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = format
        return f
    }

    static let date: DateFormatter = make("dd.MM.yyyy")
    static let dateTime: DateFormatter = make("dd.MM.yyyy HH:mm:ss")

    /// German plain decimal with two fraction digits, e.g. "692,12" (for text fields).
    static func plain(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(locale))
    }
}
