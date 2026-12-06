import Foundation

enum Category: String, CaseIterable, Codable {
    case fixed = "Fixed"
    case groceries = "Groceries"
    case leisure = "Leisure & eating out"
    case household = "Household & other"
    case savingsBuffer = "Savings buffer"
    case uncategorized = "Uncategorized"
}

enum CategorySource: String, CaseIterable, Codable {
    case rule, learned, ai, manual, `default`
}

enum LogSource: String, Codable {
    case intent
    case test
}
