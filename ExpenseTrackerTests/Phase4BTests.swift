import Testing
import Foundation
@testable import ExpenseTracker

struct WidgetSnapshotTests {
    private func row(_ c: Category, budget: Decimal, spent: Decimal) -> CategoryRow {
        CategoryRow(category: c, budget: budget, spent: spent, status: .ok)
    }

    @Test func builderPicksTopThreeByLeft() {
        let rows = [
            row(.fixed, budget: 692, spent: 692),
            row(.groceries, budget: 180, spent: 150),      // 30
            row(.leisure, budget: 60, spent: 70),          // -10
            row(.household, budget: 40, spent: 10),        // 30 -> tie, stable
            row(.savingsBuffer, budget: 28, spent: 0),     // 28
            row(.uncategorized, budget: 0, spent: 500),
        ]
        let summary = MonthSummary(totalIncome: 1000, totalExpenses: 900, rows: rows)
        let snap = WidgetSnapshotBuilder.build(summary: summary, monthKey: "2026-12")
        #expect(snap.moneyLeft == summary.leftOver && snap.moneyLeft == 100)
        #expect(snap.top.count == 3)
        #expect(snap.top.map(\.name).sorted() == ["Groceries", "Household & other", "Savings buffer"])
        #expect(snap.top.map(\.left) == snap.top.map(\.left).sorted(by: >))
        #expect(!snap.top.contains { $0.name == "Fixed" || $0.name == "Uncategorized" || $0.name == "Leisure & eating out" })
        #expect(snap.monthTitle == "December 2026")
    }

    @Test func builderExcludesZeroBudget() {
        let rows = [row(.groceries, budget: 0, spent: 0), row(.leisure, budget: 60, spent: 10)]
        let snap = WidgetSnapshotBuilder.build(summary: MonthSummary(totalIncome: 0, totalExpenses: 0, rows: rows), monthKey: "2026-12")
        #expect(snap.top.map(\.name) == ["Leisure & eating out"])
    }

    private let sample = WidgetSnapshot(
        monthKey: "2026-12", monthTitle: "December 2026",
        moneyLeft: Decimal(string: "307.88")!,
        top: [CategoryLeft(name: "Groceries", left: Decimal(string: "29.99")!, budget: 180)],
        updatedAt: Date(timeIntervalSince1970: 1_800_000_000))

    @Test func codableRoundTripKeepsDecimalPrecision() throws {
        let data = try WidgetSnapshot.encoder().encode(sample)
        let back = try WidgetSnapshot.decoder().decode(WidgetSnapshot.self, from: data)
        #expect(back == sample)
        #expect(back.moneyLeft == Decimal(string: "307.88")!)
    }

    @Test func appGroupStoreRoundTripWithInjectedDirectory() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = AppGroupSnapshotStore(directory: dir)
        #expect(store.load() == nil)
        store.save(sample)
        #expect(store.load() == sample)
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("widget-snapshot.json").path))
    }

    @Test func unavailableContainerIsNoOp() {
        let store = AppGroupSnapshotStore(directory: nil)
        store.save(sample)
        #expect(store.load() == nil)
    }
}
