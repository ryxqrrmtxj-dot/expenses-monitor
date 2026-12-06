import Testing
import Foundation
import SwiftData
import UserNotifications
@testable import ExpenseTracker

private func row(_ c: Category, budget: Decimal, spent: Decimal) -> CategoryRow {
    CategoryRow(category: c, budget: budget, spent: spent, status: .ok)
}

struct BudgetAlertPlannerTests {
    let month = "2026-12"

    @Test func below80Nothing() {
        let r = BudgetAlertPlanner.plan(monthKey: month, rows: [row(.groceries, budget: 100, spent: 79)], fired: [])
        #expect(r.alerts.isEmpty && r.keysToMark.isEmpty)
    }

    @Test func warningOnce() {
        let rows = [row(.groceries, budget: 180, spent: 153)]
        let first = BudgetAlertPlanner.plan(monthKey: month, rows: rows, fired: [])
        #expect(first.alerts.count == 1 && first.alerts[0].level == .warning)
        #expect(first.alerts[0].body == "Groceries at 85 % of budget (\(Formatters.base(153)) of \(Formatters.base(180)))")
        let second = BudgetAlertPlanner.plan(monthKey: month, rows: rows, fired: Set(first.keysToMark))
        #expect(second.alerts.isEmpty)
    }

    @Test func overAfterWarning() {
        let warn = BudgetAlertPlanner.firedKey(month: month, category: .groceries, level: "80")
        let r = BudgetAlertPlanner.plan(monthKey: month, rows: [row(.groceries, budget: 180, spent: 190)], fired: [warn])
        #expect(r.alerts.count == 1 && r.alerts[0].level == .over)
        #expect(r.alerts[0].body == "Groceries over budget (\(Formatters.base(190)) of \(Formatters.base(180)))")
    }

    @Test func jumpToOverSendsOnlyOverAndMarksBoth() {
        let r = BudgetAlertPlanner.plan(monthKey: month, rows: [row(.leisure, budget: 100, spent: 110)], fired: [])
        #expect(r.alerts.count == 1 && r.alerts[0].level == .over)
        #expect(Set(r.keysToMark) == [
            BudgetAlertPlanner.firedKey(month: month, category: .leisure, level: "80"),
            BudgetAlertPlanner.firedKey(month: month, category: .leisure, level: "over"),
        ])
    }

    @Test func newMonthFiresAgain() {
        let rows = [row(.groceries, budget: 100, spent: 90)]
        let dec = BudgetAlertPlanner.plan(monthKey: "2026-12", rows: rows, fired: [])
        let jan = BudgetAlertPlanner.plan(monthKey: "2027-01", rows: rows, fired: Set(dec.keysToMark))
        #expect(jan.alerts.count == 1)
    }

    @Test func fixedUncategorizedAndZeroBudgetNeverAlert() {
        let rows = [row(.fixed, budget: 100, spent: 200), row(.uncategorized, budget: 100, spent: 200),
                    row(.household, budget: 0, spent: 50)]
        #expect(BudgetAlertPlanner.plan(monthKey: month, rows: rows, fired: []).alerts.isEmpty)
    }
}

final class FakeCenter: NotificationScheduling {
    var added: [UNNotificationRequest] = []
    var removed: [String] = []
    func add(_ request: UNNotificationRequest) async { added.append(request) }
    func removePending(withIdentifiers ids: [String]) { removed += ids }
}

@MainActor
struct NotificationServiceTests {
    private func make() -> (NotificationService, FakeCenter, UserDefaults) {
        let store = UserDefaults(suiteName: "notif-\(UUID().uuidString)")!
        let center = FakeCenter()
        return (NotificationService(center: center, store: store), center, store)
    }

    private func sample() -> Expense {
        Expense(date: Date(), merchant: "REWE", merchantNormalized: "REWE", amount: Decimal(string: "12.40")!,
                category: Category.groceries.rawValue)
    }

    @Test func bodyFormat() {
        let body = NotificationFormatter.expenseBody(amount: Decimal(string: "12.40")!, currency: "EUR", merchant: "REWE", category: "Groceries")
        #expect(body == "\(Formatters.base(Decimal(string: "12.40")!)) · REWE → Groceries")
        #expect(body.hasSuffix(" · REWE → Groceries") && body.hasPrefix("12,40"))
    }

    @Test func expenseLoggedSilentWhenOn() async {
        let (svc, center, _) = make()
        await svc.expenseLogged(sample())
        #expect(center.added.count == 1)
        #expect(center.added[0].content.interruptionLevel == .passive)
        #expect(center.added[0].content.sound == nil)
    }

    @Test func toggleOffSchedulesNothing() async {
        let (svc, center, store) = make()
        store.set(false, forKey: NotificationSettingsKey.notifyEachExpense)
        await svc.expenseLogged(sample())
        #expect(center.added.isEmpty)
    }

    @Test func budgetCheckFiresOnce() async throws {
        let (svc, center, _) = make()
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let key = MonthKey.key(for: Date())
        context.insert(MonthSettings(monthKey: key, budgetGroceries: 180, fixedGenerated: true))
        context.insert(Expense(date: Date(), merchant: "x", merchantNormalized: "x", amount: 150, category: Category.groceries.rawValue))
        try context.save()
        await svc.checkBudgets(context: context, monthKey: key)
        await svc.checkBudgets(context: context, monthKey: key)
        #expect(center.added.count == 1)
        #expect(center.added[0].content.sound == .default)
    }

    @Test func budgetAlertsToggleOff() async throws {
        let (svc, center, store) = make()
        store.set(false, forKey: NotificationSettingsKey.budgetAlerts)
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        await svc.checkBudgets(context: context, monthKey: "2026-12")
        #expect(center.added.isEmpty)
    }

    @Test func monthlyReminderToggle() async {
        let (svc, center, store) = make()
        await svc.refreshMonthlyReminder()
        #expect(center.added.count == 1 && center.added[0].identifier == "monthlyReminder")
        #expect(center.added[0].trigger is UNCalendarNotificationTrigger)
        store.set(false, forKey: NotificationSettingsKey.monthlyReminder)
        await svc.refreshMonthlyReminder()
        #expect(center.added.count == 1 && center.removed.count == 2)
    }
}
