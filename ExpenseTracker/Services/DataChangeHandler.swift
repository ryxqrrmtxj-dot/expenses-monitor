import Foundation
import SwiftData
import WidgetKit

/// Single hook for "expense data changed": budget alerts + widget snapshot + widget reload. Never throws.
enum DataChangeHandler {
    @MainActor
    static func handle(
        context: ModelContext,
        dates: [Date] = [],
        notifications: NotificationService = .standard,
        store: SnapshotStore = SnapshotStores.current,
        defaults: AppDefaults = .standard,
        now: Date = Date(),
        exportDirectory: URL? = nil
    ) async {
        for key in Set(dates.map { MonthKey.key(for: $0) }) {
            await notifications.checkBudgets(context: context, monthKey: key)
        }
        writeSnapshot(context: context, store: store, defaults: defaults, now: now)
        ExportService.export(context: context, defaults: defaults, now: now, directory: exportDirectory)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Fire-and-forget for synchronous call sites.
    @MainActor
    static func schedule(context: ModelContext, dates: [Date] = []) {
        Task { @MainActor in await handle(context: context, dates: dates) }
    }

    @MainActor
    static func writeSnapshot(context: ModelContext, store: SnapshotStore, defaults: AppDefaults, now: Date) {
        let key = MonthKey.key(for: now)
        guard let settings = (try? MonthService(context: context, defaults: defaults, now: { now }).ensureMonth(key)) ?? nil,
              let expenses = try? context.fetch(FetchDescriptor<Expense>()),
              let income = try? context.fetch(FetchDescriptor<IncomeEntry>())
        else { return }
        let summary = MonthCalculator.summary(expenses: expenses, incomeEntries: income, settings: settings)
        store.save(WidgetSnapshotBuilder.build(summary: summary, monthKey: key, updatedAt: now))
    }
}
