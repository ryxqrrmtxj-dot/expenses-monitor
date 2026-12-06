import AppIntents
import SwiftData

struct LogExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Expense"
    static let description = IntentDescription("Logs an expense in Expense Tracker without opening the app.")
    static let openAppWhenRun = false
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Merchant")
    var merchant: String

    @Parameter(title: "Amount")
    var amount: String

    @Parameter(title: "Date")
    var date: Date?

    @Parameter(title: "Card")
    var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) at \(\.$merchant)")
    }

    func perform() async throws -> some IntentResult {
        let context = ModelContext(Persistence.container)
        try await ExpenseLogger(context: context).log(
            merchant: merchant,
            amountText: amount,
            date: date ?? Date(),
            card: card,
            source: .intent
        )
        return .result()
    }
}

struct ExpenseTrackerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogExpenseIntent(),
            phrases: ["Log an expense in \(.applicationName)"],
            shortTitle: "Log Expense",
            systemImageName: "eurosign.circle"
        )
    }
}
