# Finanzguru-Inspired Dashboard & Analysis Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade Expense Tracker with a Finanzguru-inspired card-based Dashboard (with month-end forecast, budget pacing, and drill-downs), a dedicated Analysis tab powered by 7 vendored SwiftPieces UI components, and real simulator demo screenshots showcased in `README.md`.

**Architecture:** All financial math lives in a pure, stateless `AnalyticsCalculator` struct/enum in `ExpenseTracker/Core/` with zero SwiftData schema changes. Seven standalone SwiftPieces components are vendored under `ExpenseTracker/Views/Components/SwiftPieces/` (with a locale-aware decimal-separator patch for `de_DE` currency formatting) and composed into redesigned `MonthView` (Dashboard) and new `AnalysisView` (Analysis), both drilling down via a reusable in-stack `FilteredExpensesView`.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Swift Charts, Swift Testing (`import Testing`), Xcode 27.2 (`iPhone 18 Pro`, iOS 27.2 Simulator), zero third-party packages.

**Spec:** `docs/superpowers/specs/2026-12-08-finanzguru-dashboard-analysis-design.md`

## Global Constraints

- Platform: Xcode 27+, iOS 26+, SwiftUI, SwiftData, Swift Charts.
- Zero third-party packages: all SwiftPieces files vendored directly under `ExpenseTracker/Views/Components/SwiftPieces/` as standalone `.swift` files (auto-included via Xcode `PBXFileSystemSynchronizedRootGroup`).
- Zero SwiftData schema changes: existing `Expense`, `IncomeEntry`, `MonthSettings`, `FixedCostItem`, `LearnedMapping`, `IntentLog` models, JSON backups (`BackupService`), Excel export (`WorkbookBuilder`), `ExpenseWidget`, and `LogExpenseIntent` stay untouched.
- Language & formatting: English UI copy; currency formatted in `AppDefaults.standard.baseCurrency` (default `EUR`) using `Formatters.locale` (`de_DE`, e.g. `1.234,56 €`).
- Counting rules: only expenses where `currency == baseCurrency` count in totals/analytics; negative refund amounts net naturally.
- No audio noise: `GlassSegmentsStyle(sounds: false)` everywhere.
- All existing unit tests must continue passing; `DemoData.initialTab` keeps `"month"` mapped to tag `0` and adds `"analysis"` -> `1`, `"expenses"` -> `2`, `"settings"` -> `3`.
- Git rule: never add `Co-Authored-By` or AI names to commits.

## Review Focus

1. **Foreign-currency expenses & negative refunds in analytics:** Non-base-currency expenses must be excluded from every metric (`forecast`, `kpis`, `categoryBreakdown`, `trendSeries`, `dailyVariableSpending`, `topMerchants`), while negative EUR refunds must reduce totals and never produce negative slices in `RingBreakdown` or negative entries in `ActivityHeatmap`. *(Pinned in Task 1 tests.)*
2. **Early-month / day-1 forecast distortion & next-month fixed-cost leakage:** On day 1–3 of a month after fixed costs post, `forecast` must keep `fixedTotal` flat and extrapolate only `variableSpent`, and `AnalysisPeriod.dateRange` must cap at the end of `today`'s calendar month so pre-materialized next-month fixed expenses (`lastKey`) never leak into `Month / 3M / 6M / 1Y` breakdowns. *(Pinned in Task 1 tests.)*
3. **Zero income & zero previous-month edge cases:** When `totalIncome == 0` or previous month's spend is `0`, `kpis` must never divide by zero or produce `NaN`/`Infinity` in `savingsRate`, `fixedShare`, or MoM `delta`. *(Pinned in Task 1 tests.)*
4. **German decimal separator on non-German device locale:** When formatting `de_DE` currency (`1.234,56 €`) on an `en_US` simulator/device, vendored `Odometer`, `RingBreakdown`, and `ScrubChart` must split decimals at `,` (from the format's locale), never `.` (which is the German thousands separator!). *(Pinned in Task 2 tests.)*
5. **Exact merchant drill-down vs. substring collisions:** Tapping merchant `"REWE"` in Top Merchants must not accidentally show `"REWE City"` or fixed template expenses if filtered via `merchantNormalizedExact` + `excludeFixed`. *(Pinned in Task 1 tests.)*

---

## File Structure

- **Create:**
  - `ExpenseTracker/Core/AnalyticsCalculator.swift` — Pure analytics engine (`AnalysisPeriod`, `MonthForecast`, `KPIMetric`, `AnalysisKPIs`, `CategoryBreakdownItem`, `TrendPoint`, `TrendRangeSeries`, `TrendDatasets`, `DailySpendingReport`, `MerchantSummary`, `AnalyticsCalculator`)
  - `ExpenseTracker/Core/LocaleDecimalSplitter.swift` — Tiny shared helper for extracting a `FormatStyle`'s decimal separator (used by vendored SwiftPieces + unit-tested directly)
  - `ExpenseTracker/Views/Components/SwiftPieces/Odometer.swift`
  - `ExpenseTracker/Views/Components/SwiftPieces/LiveStat.swift`
  - `ExpenseTracker/Views/Components/SwiftPieces/RingBreakdown.swift`
  - `ExpenseTracker/Views/Components/SwiftPieces/ScrubChart.swift`
  - `ExpenseTracker/Views/Components/SwiftPieces/ActivityHeatmap.swift`
  - `ExpenseTracker/Views/Components/SwiftPieces/GlassSegments.swift`
  - `ExpenseTracker/Views/Components/SwiftPieces/GlassSurface.swift`
  - `ExpenseTracker/Views/ExpenseRow.swift` — Extracted reusable transaction row
  - `ExpenseTracker/Views/FilteredExpensesView.swift` — Reusable in-stack drill-down list with total header, swipe-delete + undo
  - `ExpenseTracker/Views/AnalysisView.swift` — Dedicated Finanzguru-style Analysis tab
  - `ExpenseTrackerTests/AnalyticsTests.swift` — Swift Testing suite for `AnalyticsCalculator`, `ExpenseFilter` extensions, and `LocaleDecimalSplitter`
  - `docs/screenshots/dashboard.png`, `docs/screenshots/analysis.png`, `docs/screenshots/expenses.png` — Real simulator screenshots
- **Modify:**
  - `ExpenseTracker/Core/ExpenseFilter.swift` — Add optional `merchantNormalizedExact: String?` and `excludeFixed: Bool` (default `nil`/`false`)
  - `ExpenseTracker/Views/ExpensesView.swift` — Use shared `ExpenseRow`
  - `ExpenseTracker/Views/MonthView.swift` — Redesign into card-based Finanzguru Dashboard
  - `ExpenseTracker/Views/RootView.swift` — Update to 4 tabs (`Dashboard`, `Analysis`, `Expenses`, `Settings`)
  - `ExpenseTracker/Services/DemoData.swift` — Enrich demo data with multi-week daily variable spending & realistic merchants
  - `README.md` — Embed screenshots and expand feature showcase while preserving install/Shortcuts docs

---

### Task 1: Pure Analytics Engine & Filter Extensions

**Files:**
- Create: `ExpenseTracker/Core/AnalyticsCalculator.swift`
- Modify: `ExpenseTracker/Core/ExpenseFilter.swift`
- Create: `ExpenseTrackerTests/AnalyticsTests.swift`

**Interfaces:**
- Consumes: `Expense`, `IncomeEntry`, `MonthSettings`, `Category`, `MonthKey`, `MonthCalculator`, `ExpenseFilter`
- Produces:
  - `ExpenseFilter.merchantNormalizedExact: String? = nil` and `ExpenseFilter.excludeFixed: Bool = false`
  - `enum AnalysisPeriod: String, CaseIterable, Hashable { case month, threeMonths, sixMonths, year }` with `var title: String`, `var monthCount: Int`, `func dateRange(today: Date, calendar: Calendar) -> (from: Date, to: Date)`
  - `struct MonthForecast: Equatable { let dayOfMonth: Int; let daysInMonth: Int; let monthProgress: Double; let fixedTotal: Decimal; let variableSpent: Decimal; let dailyVariableBurn: Decimal; let projectedTotalExpenses: Decimal; let projectedLeftOver: Decimal }`
  - `struct KPIMetric: Equatable { let value: Double; let delta: Double?; let series: [Double] }`
  - `struct AnalysisKPIs: Equatable { let totalSpent: KPIMetric; let savingsRate: KPIMetric?; let dailyVariableAvg: KPIMetric; let fixedShare: KPIMetric }`
  - `struct CategoryBreakdownItem: Identifiable, Equatable { var id: Category { category }; let category: Category; let total: Decimal }`
  - `struct TrendPoint: Equatable { let monthKey: String; let date: Date; let value: Double }`
  - `struct TrendRangeSeries: Identifiable, Equatable { var id: String { label }; let label: String; let points: [TrendPoint] }`
  - `struct TrendDatasets: Equatable { let spending: [TrendRangeSeries]; let netSaved: [TrendRangeSeries] }`
  - `struct DailySpendingReport: Equatable { let byDay: [Date: Double]; let noSpendDays: Int; let spendDays: Int; let avgOnSpendDays: Decimal; let peakDay: (date: Date, amount: Decimal)? }` (with manual `Equatable` conformance)
  - `struct MerchantSummary: Identifiable, Equatable { let id: String; let displayName: String; let normalizedKey: String; let total: Decimal; let count: Int; let primaryCategory: Category }`
  - `enum AnalyticsCalculator` with static methods: `forecast(...)`, `kpis(...)`, `categoryBreakdown(...)`, `trendSeries(...)`, `dailyVariableSpending(...)`, `topMerchants(...)`, `reviewCount(expenses:)`

- [ ] **Step 1: Write failing tests in `ExpenseTrackerTests/AnalyticsTests.swift`**

Write Swift Testing (`import Testing`) suites covering:
  - `forecastSeparatesFixedFromVariable`: On day 10 of a 30-day month with `income = 2000`, `fixed = 800`, `variable = 300`, expects `dailyVariableBurn == 30`, `projectedTotalExpenses == 1700`, `projectedLeftOver == 300`, `monthProgress == 10.0 / 30.0`; non-current month returns `nil`.
  - `forecastExcludesForeignCurrencyAndNetsRefunds`: USD expense ignored; `-50` EUR refund reduces `variableSpent`.
  - `analysisPeriodDateRangeIsCalendarAlignedAndCapsAtMonthEnd`: For `today = 2026-12-08`, `.month` is `2026-12-01...2026-12-31`, `.threeMonths` is `2026-10-01...2026-12-31`, `.sixMonths` is `2026-07-01...2026-12-31`, `.year` is `2026-01-01...2026-12-31`. Pre-materialized `2027-01-01` fixed expense is excluded from `categoryBreakdown`.
  - `kpisHandleZeroIncomeAndZeroPreviousMonth`: Returns `savingsRate == nil` when `totalIncome == 0`, `delta == nil` when previous month spend is `0`, no `NaN`/`Infinity` values anywhere, 6-point series oldest-first.
  - `categoryBreakdownSkipsZeroAndNegativeNets`: Refund larger than spend in a category omits that category; remaining categories sorted descending.
  - `dailyVariableSpendingExcludesFixedAndComputesSummary`: Fixed cost on day 1 is excluded from `byDay` and `peakDay`; multiple variable expenses on the same day sum together; negative net day is omitted from `byDay`; 30-day `noSpendDays` + `spendDays == 30` and `avgOnSpendDays` / `peakDay` match.
  - `topMerchantsGroupsByNormalizedAndSortsDescending`: Excludes fixed and foreign currency, merges `"REWE"` + `"REWE"` transactions, sorts descending, caps at `limit`.
  - `reviewCountMatchesNeedsReviewGlobally`: Counts `needsReview == true` across multiple months regardless of currency.
  - `expenseFilterExactMerchantAndExcludeFixed`: `merchantNormalizedExact = "REWE"` matches `"REWE"` (case-insensitive) and rejects `"REWE City"`; `excludeFixed = true` rejects `isFixed == true`.

- [ ] **Step 2: Run tests to verify failure**

Run: `xcodebuild test -project ExpenseTracker.xcodeproj -scheme ExpenseTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:ExpenseTrackerTests/AnalyticsTests`
Expected: FAIL (missing `AnalyticsCalculator` symbols).

- [ ] **Step 3: Extend `ExpenseFilter` and implement `AnalyticsCalculator.swift`**

  - In `ExpenseTracker/Core/ExpenseFilter.swift`: add `var merchantNormalizedExact: String?` and `var excludeFixed = false`; check them in `matches(_:calendar:)` (exact case-insensitive match on `merchantNormalized` or `displayMerchant` fallback when `merchantNormalized` is empty; skip when `excludeFixed && e.isFixed`). Keep `hasChips` and `isActive` behavior unchanged for existing callers unless set.
  - In `ExpenseTracker/Core/AnalyticsCalculator.swift`: implement all types and static functions matching the Interfaces block and spec formulas.

- [ ] **Step 4: Run full test suite to verify pass**

Run: `xcodebuild test -project ExpenseTracker.xcodeproj -scheme ExpenseTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: ALL tests PASS (including all existing Phase tests + new `AnalyticsTests`).

- [ ] **Step 5: Commit**

```bash
git add ExpenseTracker/Core/AnalyticsCalculator.swift ExpenseTracker/Core/ExpenseFilter.swift ExpenseTrackerTests/AnalyticsTests.swift
git commit -m "feat: add pure AnalyticsCalculator engine and filter extensions"
```

---

### Task 2: Vendor & Locale-Patch the 7 SwiftPieces Components

**Files:**
- Create: `ExpenseTracker/Core/LocaleDecimalSplitter.swift`
- Create: `ExpenseTracker/Views/Components/SwiftPieces/Odometer.swift`
- Create: `ExpenseTracker/Views/Components/SwiftPieces/LiveStat.swift`
- Create: `ExpenseTracker/Views/Components/SwiftPieces/RingBreakdown.swift`
- Create: `ExpenseTracker/Views/Components/SwiftPieces/ScrubChart.swift`
- Create: `ExpenseTracker/Views/Components/SwiftPieces/ActivityHeatmap.swift`
- Create: `ExpenseTracker/Views/Components/SwiftPieces/GlassSegments.swift`
- Create: `ExpenseTracker/Views/Components/SwiftPieces/GlassSurface.swift`
- Modify: `ExpenseTrackerTests/AnalyticsTests.swift`

**Interfaces:**
- Produces:
  - `enum LocaleDecimalSplitter` with `static func separator<F: FormatStyle>(of format: F) -> String` and `static func split(_ text: String, separator: String) -> (whole: String, fraction: String)`
  - Public SwiftPieces views: `Odometer`, `LiveStat`, `RingBreakdown`, `ScrubChart`, `ActivityHeatmap`, `GlassSegments`, `.glassSurface(...)` / `GlassSurface.Group`

- [ ] **Step 1: Write failing unit tests for `LocaleDecimalSplitter` in `ExpenseTrackerTests/AnalyticsTests.swift`**

Test that:
  - `LocaleDecimalSplitter.separator(of: FloatingPointFormatStyle<Double>.Currency(code: "EUR").locale(Locale(identifier: "de_DE")))` returns `","` (even on an `en_US` host).
  - `LocaleDecimalSplitter.split("1.234,56\u{00A0}€", separator: ",")` returns `whole == "1.234"`, `fraction == ",56\u{00A0}€"`.
  - `LocaleDecimalSplitter.split("1.234\u{00A0}€", separator: ",")` returns `whole == "1.234\u{00A0}€"`, `fraction == ""` (never splits on the `.` thousands separator!).

- [ ] **Step 2: Create `LocaleDecimalSplitter.swift` and copy the 7 SwiftPieces files into `ExpenseTracker/Views/Components/SwiftPieces/`**

  - Copy from `/tmp/swiftpieces_inspect/` (downloading any missing file if needed from `Saivion/SwiftPieces/main/registry/swift/...`).
  - Patch `Odometer.swift` (`layout(for:format:)`), `RingBreakdown.swift` (`splitDecimals`), and `ScrubChart.swift` (`splitDecimals`) to use `LocaleDecimalSplitter.separator(of: format)` instead of `Locale.current.decimalSeparator`.
  - Also in `ScrubChart.swift`: ensure monthly series (points spaced ~30 days apart) show readable month labels (`MMM` / `MMM yy`) cleanly without crashing on 1–2 point datasets.

- [ ] **Step 3: Build & run full test suite**

Run: `xcodebuild test -project ExpenseTracker.xcodeproj -scheme ExpenseTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: Clean Swift 6 compilation with zero errors and ALL tests PASS.

- [ ] **Step 4: Commit**

```bash
git add ExpenseTracker/Core/LocaleDecimalSplitter.swift ExpenseTracker/Views/Components/SwiftPieces ExpenseTrackerTests/AnalyticsTests.swift
git commit -m "feat: vendor 7 SwiftPieces UI components with de_DE locale fix"
```

---

### Task 3: Shared `ExpenseRow` & Reusable `FilteredExpensesView`

**Files:**
- Create: `ExpenseTracker/Views/ExpenseRow.swift`
- Create: `ExpenseTracker/Views/FilteredExpensesView.swift`
- Modify: `ExpenseTracker/Views/ExpensesView.swift`

**Interfaces:**
- Consumes: `Expense`, `ExpenseFilter`, `CategoryIcon`, `ExpenseDetailView`, `PendingDeletion`, `UndoToast`, `DataChangeHandler`, `Formatters`, `AppDefaults`
- Produces:
  - `struct ExpenseRow: View { let expense: Expense }` (internal)
  - `struct FilteredExpensesView: View { let title: String; var subtitle: String? = nil; let filter: ExpenseFilter }`

- [ ] **Step 1: Extract `ExpenseRow` from `ExpensesView.swift` into `ExpenseTracker/Views/ExpenseRow.swift`**

Remove `private struct ExpenseRow` from `ExpensesView.swift` and place `struct ExpenseRow: View` in `ExpenseTracker/Views/ExpenseRow.swift` with identical layout and accessibility.

- [ ] **Step 2: Create `ExpenseTracker/Views/FilteredExpensesView.swift`**

Implement a clean `List`-based drill-down screen driven by `@Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]`:
  - Applies `filter.apply(to: expenses)` minus `deletion.hiddenID`.
  - Top compact summary header showing transaction count + counted total in base currency (plus `subtitle` if provided).
  - Rows link to `ExpenseDetailView(expense:)` using `ExpenseRow(expense:)`, supporting swipe-to-delete with `PendingDeletion` + `UndoToast` + `DataChangeHandler.schedule`.
  - Empty state using `ContentUnavailableView("No expenses", systemImage: "tray", description: ...)`.

- [ ] **Step 3: Build & run tests**

Run: `xcodebuild test -project ExpenseTracker.xcodeproj -scheme ExpenseTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: PASS.

- [ ] **Step 4: Commit**

```bash
git add ExpenseTracker/Views/ExpenseRow.swift ExpenseTracker/Views/FilteredExpensesView.swift ExpenseTracker/Views/ExpensesView.swift
git commit -m "refactor: extract ExpenseRow and add reusable FilteredExpensesView"
```

---

### Task 4: Redesigned Finanzguru-Style Dashboard (`MonthView.swift`)

**Files:**
- Modify: `ExpenseTracker/Views/MonthView.swift`

**Interfaces:**
- Consumes: `MonthCalculator`, `AnalyticsCalculator.forecast`, `AnalyticsCalculator.reviewCount`, `MonthService`, `Odometer`, `.glassSurface`, `FilteredExpensesView`, `ExpenseRow`, `ExpenseDetailView`, `ManualEntrySheet`, `IncomeEntrySheet`, `ExportService`
- Produces: Redesigned `MonthView` keeping all existing alerts/sheets/actions (`ManualEntrySheet`, `IncomeEntrySheet`, budget edit alert, income edit alert, ShareLink).

- [ ] **Step 1: Redesign `MonthView.swift` into card-based Finanzguru Dashboard**

Replace the plain `List` with `ScrollView` over `Color(.systemGroupedBackground)` and 16 pt spacing:
  1. **Month switcher card/pill:** `< December 2026 >` respecting `firstKey...lastKey`, with a compact `"Today"` pill button whenever `monthKey != currentKey`.
  2. **Needs review banner (conditional):** Shown when `AnalyticsCalculator.reviewCount(expenses: expenses) > 0`. Orange indicator + `"N expense(s) need review"` + chevron, wrapped in `NavigationLink` to `FilteredExpensesView(title: "Needs review", filter: ExpenseFilter(reviewOnly: true))`.
  3. **Hero Balance card (`.glassSurface(.rect(cornerRadius: 20))`):**
     - `"LEFT OVER"` overline + SwiftPieces `Odometer(value: NSDecimalNumber(decimal: summary.leftOver).doubleValue, format: .currency(code: code).locale(Formatters.locale), showsDelta: false)` styled in `.system(size: 38, weight: .semibold, design: .rounded)` (red when `summary.leftOver < 0`).
     - Income / Spent summary line + `UsageBar`.
     - Current month footer: daily allowance line + **Month-end forecast pill** from `AnalyticsCalculator.forecast(...)` (e.g., `"Projected finish: +412 €"` in green/teal or `"Projected finish: −45 €"` in red).
  4. **Budgets card:** Header `"Budgets"`, divider-separated tappable rows (`NavigationLink` to `FilteredExpensesView` for that category + month date range). Variable budgeted rows (`groceries`, `leisure`, `household`) render a 2 pt vertical day-of-month pace tick at `forecast.monthProgress` on `UsageBar` and show `"Ahead of pace"` when `status == .ok && fraction > forecast.monthProgress + 0.10`. Retain long-press `.contextMenu` + `.accessibilityAction` for editing per-month budgets.
  5. **Recent Expenses card:** Shows up to 5 latest variable expenses in `monthKey` (falling back to any expenses in `monthKey` if only fixed exist), each linking to `ExpenseDetailView`, plus `"See all"` `NavigationLink` to `FilteredExpensesView` for the month.
  6. **Collapsible Income card:** Clean card with expand/collapse toggle showing total income, editable base monthly income row, extra `IncomeEntry` rows (with delete button / context action), and `"Add income"` button.

- [ ] **Step 2: Build & run tests**

Run: `xcodebuild test -project ExpenseTracker.xcodeproj -scheme ExpenseTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: PASS.

- [ ] **Step 3: Commit**

```bash
git add ExpenseTracker/Views/MonthView.swift
git commit -m "feat: redesign MonthView as Finanzguru-style Dashboard with Odometer and forecast"
```

---

### Task 5: Dedicated `Analysis` Tab, 4-Tab Navigation & Enriched Demo Data

**Files:**
- Create: `ExpenseTracker/Views/AnalysisView.swift`
- Modify: `ExpenseTracker/Views/RootView.swift`
- Modify: `ExpenseTracker/Services/DemoData.swift`

**Interfaces:**
- Consumes: `AnalyticsCalculator`, `AnalysisPeriod`, `LiveStat`, `RingBreakdown`, `ScrubChart`, `ActivityHeatmap`, `GlassSegments`, `.glassSurface`, `FilteredExpensesView`, `ManualEntrySheet`, `Category.tint`
- Produces: `AnalysisView`, updated 4-tab `RootView` (`Dashboard`, `Analysis`, `Expenses`, `Settings`)

- [ ] **Step 1: Create `ExpenseTracker/Views/AnalysisView.swift`**

Implement the Finanzguru-inspired Analysis screen:
  - `@Query` for `Expense`, `IncomeEntry`, `MonthSettings`.
  - Toolbar `+` button for `ManualEntrySheet`.
  - Empty state (`ContentUnavailableView`) when `expenses.isEmpty`.
  - **Top Scope Picker:** `GlassSegments(options: AnalysisPeriod.allCases, selection: $period, style: GlassSegmentsStyle(sounds: false)) { $0.title }`.
  - **KPI 2×2 Grid (`LazyVGrid`):** 4 `LiveStat` tiles with 6-month sparklines & MoM deltas:
    1. *Spent* (currency, inverted delta style: down = teal, up = red)
    2. *Savings rate* (percent, standard style: up = teal, down = red; omitted/fallback `"—"` card when `savingsRate == nil`)
    3. *Daily avg* (currency, inverted delta style)
    4. *Fixed share* (percent, inverted delta style)
  - **Category Breakdown card (`.glassSurface(.rect(cornerRadius: 20))`):**
    - `RingBreakdown` with `Category.tint` colors, German currency format (0 fraction digits for clean ring readability), `selection: $selectedCategoryName`.
    - When a slice is selected, show a tappable `NavigationLink` pill `"View <Category> expenses"` pushing `FilteredExpensesView` for that category + `period.dateRange`.
  - **Cashflow & Spending Trend card:**
    - Header with `GlassSegments` (`Spending` / `Net saved`, `sounds: false`) and a compact bar/line mode toggle button.
    - `ScrubChart` fed by `AnalyticsCalculator.trendSeries(...)`, `mode: chartMode`, German currency format, inverted delta style when `.spending` and standard style when `.netSaved`.
  - **Spending Rhythm card:**
    - Custom finance header showing `noSpendDays` ("No-spend"), `avgOnSpendDays` ("Avg spend day"), `peakDay` ("Peak") over the last 30 days.
    - `ActivityHeatmap(report.byDay, weeks: 16, showsSummary: false, selection: $selectedDay, messages: .init(title: "Daily spending", noActivity: "No spending"), valueLabel: { Formatters.base(Decimal($0)) })`.
    - Caption `"Daily variable spending · excludes fixed costs"`.
    - When `selectedDay` has spending, show inline `NavigationLink` bar `"<dd.MM.yyyy> · <Amount> · View expenses"` pushing `FilteredExpensesView` for that single day (`excludeFixed: true`).
  - **Top Merchants card:**
    - Up to 5 `MerchantSummary` rows for `period` with rank, merchant display name, category dot, transaction count, EUR total, and proportional capsule bar. Each row is a `NavigationLink` to `FilteredExpensesView` with `merchantNormalizedExact: item.normalizedKey`, `excludeFixed: true`, and `period.dateRange`.

- [ ] **Step 2: Update `RootView.swift` to 4 tabs and enrich `DemoData.swift`**

  - In `ExpenseTracker/Views/RootView.swift`:
    - Tag 0: `MonthView()` — `Label("Dashboard", systemImage: "rectangle.grid.2x2")`
    - Tag 1: `AnalysisView()` — `Label("Analysis", systemImage: "chart.bar.xaxis")`
    - Tag 2: `ExpensesView()` — `Label("Expenses", systemImage: "list.bullet")`
    - Tag 3: `SettingsView()` — `Label("Settings", systemImage: "gear")`
    - Update `DemoData.initialTab` switch: `"analysis"` -> `1`, `"expenses"` -> `2`, `"settings"` -> `3`, default (`"month"`, `"dashboard"`, `nil`) -> `0`.
  - In `ExpenseTracker/Services/DemoData.swift`:
    - Keep all existing demo data structure and settings valid, and seed realistic daily variable transactions spread across the last ~14 weeks (REWE, Lidl, DM, Bäckerei Müller, Cafe Einstein, Starbucks, Deutsche Bahn, IKEA, Amazon, Cinema Cubix) so the Dashboard forecast, Category Ring, 6M/1Y Trend, 16-week Heatmap, and Top Merchants look rich and authentic.

- [ ] **Step 3: Build & run full test suite**

Run: `xcodebuild test -project ExpenseTracker.xcodeproj -scheme ExpenseTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: ALL tests PASS.

- [ ] **Step 4: Commit**

```bash
git add ExpenseTracker/Views/AnalysisView.swift ExpenseTracker/Views/RootView.swift ExpenseTracker/Services/DemoData.swift
git commit -m "feat: add Finanzguru-style Analysis tab, 4-tab navigation, and rich demo data"
```

---

### Task 6: Simulator Demo Screenshots & Feature Showcase `README.md`

**Files:**
- Create: `docs/screenshots/dashboard.png`
- Create: `docs/screenshots/analysis.png`
- Create: `docs/screenshots/expenses.png`
- Modify: `README.md`

**Interfaces:**
- Consumes: Built `ExpenseTracker.app` with `-demoData -initialTab <tab>` launch flags.

- [ ] **Step 1: Build app for iOS Simulator and capture real screenshots**

  - Build `ExpenseTracker` for `iPhone 18 Pro` (`EC445994-FD1F-4F54-8D94-9E2EDC60DD52`).
  - Boot simulator, set clean status bar (`xcrun simctl status_bar booted override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3`), install app.
  - Launch with `-demoData -initialTab month`, wait for animations to settle, capture `docs/screenshots/dashboard.png`.
  - Launch with `-demoData -initialTab analysis`, wait for animations to settle, capture `docs/screenshots/analysis.png`.
  - Launch with `-demoData -initialTab expenses`, wait for animations to settle, capture `docs/screenshots/expenses.png`.
  - Inspect all three screenshots with `read_file` to verify layout, readability, formatting (`de_DE` EUR), and absence of clipping/glitches. Fix any visual bug discovered before continuing.

- [ ] **Step 2: Upgrade `README.md` into a feature-rich showcase**

Update `README.md` to:
  - Open with a punchy overview and an inline 3-column screenshot gallery (`Dashboard`, `Analysis`, `Expenses`) referencing `docs/screenshots/dashboard.png`, `docs/screenshots/analysis.png`, `docs/screenshots/expenses.png`.
  - Add a clear **Features** section highlighting:
    - Automatic Apple Pay / Wallet logging via Shortcuts + smart merchant cleanup & hybrid categorization (rules + learned mappings + on-device Apple Intelligence)
    - Finanzguru-inspired Dashboard (rolling `Odometer` balance, month-end forecast, budget pacing markers, review inbox, drill-downs)
    - Dedicated Analysis tab (KPI `LiveStat` sparkline tiles, scrubbable `RingBreakdown`, multi-range `ScrubChart`, 16-week `ActivityHeatmap`, Top Merchants)
    - Home & Lock Screen widgets, Face ID lock, automatic `.xlsx` Excel export, and JSON backup/restore
    - 100% private, offline, zero third-party dependencies
  - Keep all existing sections (`Requirements`, `First install`, `The 7-day routine`, `Shortcut automation`, `Categories`, `Excel export`, `Backup and restore`, `Known limits`) accurate and intact.

- [ ] **Step 3: Final verification & commit**

Run: `xcodebuild test -project ExpenseTracker.xcodeproj -scheme ExpenseTracker -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: ALL tests PASS.
Commit screenshots and `README.md`:
```bash
git add docs/screenshots README.md
git commit -m "docs: add app demo screenshots and feature showcase to README"
```
