import Testing
import Foundation
import SwiftData
@testable import ExpenseTracker

private func dec(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

private func defaults() -> AppDefaults {
    AppDefaults(store: UserDefaults(suiteName: "p8-\(UUID().uuidString)") ?? .standard)
}

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: h)) ?? Date()
}

struct OnboardingTests {
    @Test func shouldShowRules() {
        #expect(Onboarding.shouldShow(completed: false, fixedSeeded: false, hasData: false, income: 0))
        // Fresh install that already ran ensureMonth behind the cover, nothing entered yet.
        #expect(Onboarding.shouldShow(completed: false, fixedSeeded: true, hasData: false, income: 0))
        #expect(!Onboarding.shouldShow(completed: false, fixedSeeded: true, hasData: true, income: 0))
        #expect(!Onboarding.shouldShow(completed: false, fixedSeeded: true, hasData: false, income: 1000))
        #expect(!Onboarding.shouldShow(completed: true, fixedSeeded: false, hasData: false, income: 0))
        #expect(Onboarding.shouldShow(completed: true, fixedSeeded: true, hasData: true, income: 5, forced: true))
    }

    @MainActor @Test func resolveMarksExistingInstallsCompleted() throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let d = defaults()
        d.fixedSeeded = true
        context.insert(FixedCostItem(name: "Rent", amount: 500, order: 0))
        try context.save()
        Onboarding.resolveAtLaunch(defaults: d, context: context)
        #expect(d.onboardingCompleted)

        let fresh = defaults()
        Onboarding.resolveAtLaunch(defaults: fresh, context: ModelContext(try Persistence.makeInMemoryContainer()))
        #expect(!fresh.onboardingCompleted)
    }

    @Test func parseInput() {
        let rows = [OnboardingFixedRow(name: "Rent", amountText: "650,50"), OnboardingFixedRow()]
        #expect(Onboarding.parse(incomeText: "", rows: rows, currency: "EUR")?.income == 0)
        let input = Onboarding.parse(incomeText: "2.000,00", rows: rows, currency: "EUR")
        #expect(input?.income == 2000)
        #expect(input?.fixed.count == 1 && input?.fixed.first?.amount == dec("650.5"))
        #expect(Onboarding.parse(incomeText: "abc", rows: [], currency: "EUR") == nil)
        #expect(Onboarding.parse(incomeText: "100", rows: [OnboardingFixedRow(name: "Rent", amountText: "")], currency: "EUR") == nil)
        #expect(Onboarding.parse(incomeText: "100", rows: [OnboardingFixedRow(name: "", amountText: "5")], currency: "EUR") == nil)
    }

    @MainActor @Test func saveAppliesToCurrentMonthEvenIfAlreadyEnsured() throws {
        let context = ModelContext(try Persistence.makeInMemoryContainer())
        let d = defaults()
        let now = date(2026, 12, 6)
        let service = MonthService(context: context, defaults: d, now: { now })
        try service.ensureMonth("2026-12")   // happened behind the cover with empty defaults

        let input = OnboardingInput(income: 2400, fixed: [("Rent", 650), ("Phone", 20)])
        try Onboarding.save(input, context: context, defaults: d, now: { now })

        #expect(d.income == 2400 && d.onboardingCompleted)
        let items = try context.fetch(FetchDescriptor<FixedCostItem>(sortBy: [SortDescriptor(\.order)]))
        #expect(items.map(\.name) == ["Rent", "Phone"])
        let settings = try service.fetchSettings("2026-12")
        #expect(settings?.income == 2400)
        let fixed = try context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.isFixed == true }))
        #expect(fixed.count == 2)
        #expect(fixed.reduce(Decimal(0)) { $0 + $1.amount } == 670)
    }
}

struct ExpenseFilterTests {
    private func e(_ d: Date, _ merchant: String = "REWE", _ category: Category = .groceries, review: Bool = false) -> Expense {
        Expense(date: d, merchant: merchant, merchantNormalized: merchant, amount: 1, category: category.rawValue, needsReview: review)
    }

    @Test func dateBoundsAreInclusiveByDay() {
        var f = ExpenseFilter()
        f.from = date(2026, 11, 1, 15)
        f.to = date(2026, 11, 30, 3)
        #expect(f.matches(e(date(2026, 11, 1, 0))))
        #expect(f.matches(e(date(2026, 11, 30, 23))))
        #expect(!f.matches(e(date(2026, 10, 31, 23))))
        #expect(!f.matches(e(date(2026, 12, 1, 0))))
    }

    @Test func categoryReviewAndSearch() {
        let items = [e(date(2026, 11, 5), "REWE"), e(date(2026, 11, 6), "Cinema", .leisure, review: true)]
        var f = ExpenseFilter()
        f.category = .leisure
        #expect(f.apply(to: items).map(\.merchant) == ["Cinema"])
        f = ExpenseFilter(); f.reviewOnly = true
        #expect(f.apply(to: items).map(\.merchant) == ["Cinema"])
        f = ExpenseFilter(); f.search = " rew "
        #expect(f.apply(to: items).map(\.merchant) == ["REWE"])
        #expect(f.isActive && !f.hasChips)
        #expect(ExpenseFilter().apply(to: items).count == 2)
        #expect(!ExpenseFilter().isActive)
    }

    @Test func presets() {
        let now = date(2026, 12, 6)
        let cal = Calendar.current
        let this = DateRangePreset.thisMonth.range(now: now, calendar: cal)
        #expect(cal.isDate(this.from, inSameDayAs: date(2026, 12, 1)) && cal.isDate(this.to, inSameDayAs: date(2026, 12, 31)))
        let last = DateRangePreset.lastMonth.range(now: now, calendar: cal)
        #expect(cal.isDate(last.from, inSameDayAs: date(2026, 11, 1)) && cal.isDate(last.to, inSameDayAs: date(2026, 11, 30)))
        let three = DateRangePreset.last3Months.range(now: now, calendar: cal)
        #expect(cal.isDate(three.from, inSameDayAs: date(2026, 10, 1)) && cal.isDate(three.to, inSameDayAs: date(2026, 12, 31)))
    }
}

/// Manual scheduler: actions fire when virtual time advances.
@MainActor
private final class FakeClock {
    private var now: TimeInterval = 0
    private var entries: [(id: Int, at: TimeInterval, action: @MainActor () -> Void)] = []
    private var nextID = 0

    var scheduler: PendingDeletion<Expense>.Scheduler {
        { [self] delay, action in
            nextID += 1
            let id = nextID
            entries.append((id, now + delay, action))
            return { [self] in entries.removeAll { $0.id == id } }
        }
    }

    func advance(_ seconds: TimeInterval) {
        now += seconds
        while let next = entries.filter({ $0.at <= now }).min(by: { $0.at < $1.at }) {
            entries.removeAll { $0.id == next.id }
            next.action()
        }
    }
}

@MainActor
struct PendingDeletionTests {
    private func make() -> (PendingDeletion<Expense>, FakeClock, () -> [String]) {
        let clock = FakeClock()
        let controller = PendingDeletion<Expense>(scheduler: clock.scheduler)
        let box = CommitBox()
        controller.commit = { box.items.append($0.merchant) }
        return (controller, clock, { box.items })
    }

    private func item(_ name: String) -> Expense {
        Expense(date: Date(), merchant: name, merchantNormalized: name, amount: 1)
    }

    @Test func hidesImmediatelyThenTimeoutCommitsAfterFade() {
        let (c, clock, committed) = make()
        let a = item("A")
        c.delete(a)
        #expect(c.hiddenID == a.id && c.toastVisible && committed().isEmpty)
        clock.advance(1.5)
        #expect(!c.toastVisible && committed().isEmpty)   // fading out
        clock.advance(0.3)
        #expect(committed() == ["A"] && c.hiddenID == nil)
    }

    @Test func undoCancels() {
        let (c, clock, committed) = make()
        c.delete(item("A"))
        clock.advance(1)
        c.undo()
        clock.advance(10)
        #expect(committed().isEmpty && c.hiddenID == nil && !c.toastVisible)
    }

    @Test func secondDeleteCommitsFirst() {
        let (c, clock, committed) = make()
        let b = item("B")
        c.delete(item("A"))
        clock.advance(1)
        c.delete(b)
        #expect(committed() == ["A"] && c.hiddenID == b.id && c.toastVisible)
        clock.advance(1)   // first timer must not have shortened the second toast
        #expect(c.toastVisible && committed() == ["A"])
        clock.advance(1)
        #expect(committed() == ["A", "B"])
    }

    @Test func flushOnBackgroundCommits() {
        let (c, clock, committed) = make()
        c.delete(item("A"))
        c.flush()
        #expect(committed() == ["A"] && !c.toastVisible)
        clock.advance(10)
        #expect(committed() == ["A"])
    }
}

private final class CommitBox { var items: [String] = [] }
