import Foundation

/// Resolves the decimal separator of a Foundation `FormatStyle` so formatted numbers in non-system locales
/// (such as German `de_DE` currency on an English device) split integer and fractional parts cleanly.
enum LocaleDecimalSplitter {
    nonisolated static func separator<F: FormatStyle>(of format: F) -> String {
        let locale = (format as? FloatingPointFormatStyle<Double>)?.locale
            ?? (format as? FloatingPointFormatStyle<Double>.Percent)?.locale
            ?? (format as? FloatingPointFormatStyle<Double>.Currency)?.locale
            ?? .current
        return locale.decimalSeparator ?? "."
    }

    nonisolated static func split(_ text: String, separator: String) -> (whole: String, fraction: String) {
        guard let range = text.range(of: separator, options: .backwards),
              let next = text[range.upperBound...].first, next.isNumber else {
            return (text, "")
        }
        return (String(text[..<range.lowerBound]), String(text[range.lowerBound...]))
    }
}
