import Foundation
import SwiftData
import UserNotifications

protocol NotificationScheduling {
    func add(_ request: UNNotificationRequest) async
    func removePending(withIdentifiers ids: [String])
}

struct SystemNotificationCenter: NotificationScheduling {
    func add(_ request: UNNotificationRequest) async {
        try? await UNUserNotificationCenter.current().add(request)
    }

    func removePending(withIdentifiers ids: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
}

enum NotificationFormatter {
    /// e.g. "12,40 € · REWE → Groceries"
    static func expenseBody(amount: Decimal, currency: String, merchant: String, category: String) -> String {
        "\(Formatters.currency(amount, code: currency)) · \(merchant) → \(category)"
    }
}

enum NotificationSettingsKey {
    static let notifyEachExpense = "notifyEachExpense"
    static let budgetAlerts = "budgetAlerts"
    static let monthlyReminder = "monthlyReminder"
}

struct NotificationService {
    var center: NotificationScheduling = SystemNotificationCenter()
    var store: UserDefaults = .standard

    static let standard = NotificationService()
    static let monthlyReminderID = "monthlyReminder"

    private func isOn(_ key: String) -> Bool {
        store.object(forKey: key) as? Bool ?? true
    }

    var notifyEachExpense: Bool { isOn(NotificationSettingsKey.notifyEachExpense) }
    var budgetAlertsOn: Bool { isOn(NotificationSettingsKey.budgetAlerts) }
    var monthlyReminderOn: Bool { isOn(NotificationSettingsKey.monthlyReminder) }

    /// Silent notification after an expense was logged via the intent / test button.
    func expenseLogged(_ expense: Expense) async {
        guard notifyEachExpense else { return }
        let content = UNMutableNotificationContent()
        content.title = "Expense logged"
        content.body = NotificationFormatter.expenseBody(
            amount: expense.amount, currency: expense.currency,
            merchant: expense.displayMerchant, category: expense.category)
        content.sound = nil
        content.interruptionLevel = .passive
        await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Sends budget alerts for the month if thresholds were newly crossed. Never throws.
    @MainActor
    func checkBudgets(context: ModelContext, monthKey: String) async {
        guard budgetAlertsOn else { return }
        do {
            guard let settings = try MonthService(context: context).fetchSettings(monthKey) else { return }
            let expenses = try context.fetch(FetchDescriptor<Expense>())
            let income = try context.fetch(FetchDescriptor<IncomeEntry>())
            let summary = MonthCalculator.summary(expenses: expenses, incomeEntries: income, settings: settings)

            var fired = Set<String>()
            for row in summary.rows {
                for level in ["80", "over"] {
                    let k = BudgetAlertPlanner.firedKey(month: monthKey, category: row.category, level: level)
                    if store.bool(forKey: k) { fired.insert(k) }
                }
            }
            let plan = BudgetAlertPlanner.plan(monthKey: monthKey, rows: summary.rows, fired: fired)
            for k in plan.keysToMark { store.set(true, forKey: k) }
            for alert in plan.alerts {
                let content = UNMutableNotificationContent()
                content.title = "Budget alert"
                content.body = alert.body
                content.sound = .default
                await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
            }
        } catch {
            // Notifications must never break logging.
        }
    }

    /// Schedules (or removes) the repeating monthly reminder according to the toggle.
    func refreshMonthlyReminder() async {
        center.removePending(withIdentifiers: [Self.monthlyReminderID])
        guard monthlyReminderOn else { return }
        let content = UNMutableNotificationContent()
        content.title = "Monthly check"
        content.body = "Compare last month with your bank statement."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(day: 1, hour: 10, minute: 0), repeats: true)
        await center.add(UNNotificationRequest(identifier: Self.monthlyReminderID, content: content, trigger: trigger))
    }

    static func isAuthorizationDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }
}
