# Finanzguru-Inspired Dashboard & Analysis Redesign

**Date:** 2026-12-08  
**Project:** Expense Tracker (iOS 26+, SwiftUI + SwiftData)  
**Status:** Draft (pending review)

## Intent & Why

Expense Tracker already captures Apple Pay payments reliably and keeps monthly budgets, widgets, JSON backups, and Excel exports working offline. Right now, however, its UI is a utilitarian grouped `List`:
- You cannot tap a budget row to inspect the expenses behind it.
- There is no sense of **pace** or **month-end projection** (Finanzguru's signature *Prognose* / *Frei verfügbar* insight).
- Analytics are limited to a single static 6-month bar chart—no category composition breakdown, no savings rate or fixed-vs-variable KPIs, no top merchants, and no daily spending rhythm.

The goal is to upgrade Expense Tracker with a **Finanzguru-inspired Dashboard and dedicated Analysis experience** built with high-impact, copy-and-own UI elements from **SwiftPieces** (`swiftpieces.com` / `Saivion/SwiftPieces`), keeping the app's offline, zero-dependency, SwiftUI-native architecture completely intact.

## Goals, Non-Goals & Anti-Goals

### Goals
- Replace the plain grouped `List` in `MonthView` with a scannable, card-based **Dashboard** featuring a rolling balance hero, realistic month-end forecast, actionable review inbox, budget pacing markers, tappable drill-downs, recent activity, and full parity for editing budgets and income.
- Add a dedicated **Analysis** tab (Finanzguru's *Analysen*) with interactive, haptic-enabled visualizations: KPI stat tiles with sparklines, scrubbable category donut breakdown, scrubbable multi-range cashflow/spending trend chart, daily spending heatmap, and top merchants.
- Integrate the 7 highest-impact standalone SwiftPieces components (`Odometer`, `LiveStat`, `RingBreakdown`, `ScrubChart`, `ActivityHeatmap`, `GlassSegments`, `GlassSurface`) with native iOS 26 Liquid Glass styling.
- Keep all analytics calculations pure, deterministic, and thoroughly unit-tested (`AnalyticsCalculator`).
- Capture real iOS Simulator demo screenshots (Dashboard, Analysis, Expenses) using `-demoData` and upgrade `README.md` into a clear, visual showcase of the app's features alongside the existing install/Shortcuts instructions.

### Non-Goals
- Bank syncing / PSD2 / network access (app remains 100% offline).
- Contracts / subscriptions management with billing days, intervals, or cancellation reminders (deferred to a separate future project).
- User-defined saved custom analyses persisted in SwiftData (deferred).
- Changing `ExpenseWidget`, `WorkbookBuilder` (Excel export), `BackupService` format, `LogExpenseIntent`, or `CategoryRules.json`.

### Anti-Goals
- **Breaking existing user data or backups:** Zero SwiftData schema changes. Everything computes from existing `Expense`, `IncomeEntry`, `MonthSettings`, and `FixedCostItem` models.
- **Misleading math:** Never extrapolate fixed costs (which all post on the 1st of the month) linearly across the month, and never let fixed-cost spikes distort daily variable spending heatmaps.
- **Locale breakage:** Never split decimals on `.` when formatting German EUR (`de_DE`, `,` decimal separator) on an English-locale iPhone.
- **Visual bloat or noisy audio:** No sound effects (`GlassSegmentsStyle.sounds = false`), no gratuitous extra SwiftPieces beyond the 7 that directly serve Dashboard & Analysis, and full Reduce Motion / VoiceOver / Dynamic Type support.

## Constraints

- **Platform:** Xcode 27+, iOS 26+, SwiftUI, SwiftData, Swift Charts.
- **Zero third-party packages:** All SwiftPieces files are vendored directly under `ExpenseTracker/Views/Components/SwiftPieces/` as self-contained Swift files (each carries its own `private` `PieceMotion` / `PieceLiquid` copies, avoiding symbol collisions). Xcode uses `PBXFileSystemSynchronizedRootGroup`, so new files in `ExpenseTracker/` and `ExpenseTrackerTests/` join their targets automatically.
- **Language & Formatting:** English UI copy; currency formatted in the user's `AppDefaults.standard.baseCurrency` (default `EUR`) using `Formatters.locale` (`de_DE`, e.g., `1.234,56 €`).
- **Counting Rules:** Consistent with `MonthCalculator`—only expenses where `currency == baseCurrency` count in totals and analytics. Refunds (negative amounts) net naturally against category/month totals.
- **Existing Tests & Debug Flags:** All existing unit tests must continue passing. `DemoData.initialTab` must keep `"month"` mapped to tag `0` and add `"analysis"` support.

## Approaches Considered

1. **Redesigned Dashboard + Dedicated `Analysis` Tab *(Selected)***
   - Moves from 3 tabs to 4 (`Dashboard`, `Analysis`, `Expenses`, `Settings`), matching Finanzguru's core navigation.
   - Keeps the daily Dashboard fast and focused while giving interactive SwiftPieces charts full breathing room in `Analysis`.
   - Requires zero SwiftData schema migrations.
2. **Keep 3 Tabs — Segmented `Overview | Analysis` inside `Month`**
   - Preserves the 3-tab bar, but crowds the top header (month switcher + segmented toggle) and hides analytics behind an extra tap.
3. **Approach 1 + Persistent Custom Saved Analyses**
   - Adds Finanzguru's *"Neue Analyse erstellen"* persisted filter cards, but expands scope significantly and requires SwiftData + `BackupService` schema versioning before the core analytics experience is proven.

**Decision:** Approach 1 gives the strongest daily UX and cleanest separation between "how am I doing this month?" (`Dashboard`) and "where is my money actually going?" (`Analysis`), with zero migration risk.

## Selected SwiftPieces Components (Highest Impact)

All 7 files are copied from `Saivion/SwiftPieces` (`registry/swift/...`) into `ExpenseTracker/Views/Components/SwiftPieces/`:

| Piece | Source Path | Role in Expense Tracker |
|---|---|---|
| `Odometer.swift` | `data/Odometer.swift` | Dashboard hero "Left over" balance with mechanical digit roll and dimmed cents |
| `LiveStat.swift` | `data/LiveStat.swift` | Analysis 2×2 KPI grid (Spent, Savings Rate, Daily Avg, Fixed Share) with MoM delta chip, scrubbable sparkline, tap-to-expand min/max |
| `RingBreakdown.swift` | `data/RingBreakdown.swift` | Analysis interactive category breakdown donut with haptic scrub, morphing center pill, and legend chips |
| `ScrubChart.swift` | `data/ScrubChart.swift` | Analysis cashflow & spending trend chart with `3M / 6M / 1Y / All` picker, touch scrub, and hold-and-drag range comparison |
| `ActivityHeatmap.swift` | `data/ActivityHeatmap.swift` | Analysis 16-week daily variable spending heatmap with EUR callout scrub (`showsSummary: false`) |
| `GlassSegments.swift` | `glass/GlassSegments.swift` | Liquid glass segmented controls in Analysis (period scope + chart metric toggle, `sounds: false`) |
| `GlassSurface.swift` | `glass/GlassSurface.swift` | `.glassSurface(.rect(cornerRadius: 20))` card chrome so custom cards match SwiftPieces natively on iOS 26 |

### Required Adaptations to Vendored SwiftPieces
1. **Locale-aware decimal separator fix:** `Odometer.swift` (`layout`), `RingBreakdown.swift` (`splitDecimals`), and `ScrubChart.swift` (`splitDecimals`) currently read `Locale.current.decimalSeparator` instead of the `FormatStyle`'s locale. Update all three to resolve the separator from the format's locale (matching `LiveStat.RollingNumber.decimalSeparator(of:)`), so German-formatted currency (`1.234,56 €`) splits decimals cleanly on non-German iPhones.
2. **Metric-aware delta polarity:** `LiveStatStyle` and `ScrubChartStyle` default to green = up, red = down. For spending metrics (*Total Spent*, *Daily Avg*, *Fixed Share*, *Spending trend*), pass inverted styles where down = teal/green and up = red. For positive metrics (*Savings Rate*, *Net Saved*), keep up = green, down = red.
3. **Silent segments:** Pass `GlassSegmentsStyle(sounds: false)` so segment switching uses haptics only.
4. **Odometer negative styling:** When `leftOver < 0`, apply `.foregroundStyle(.red)` to the `Odometer` view (and set `showsDelta: false` on initial month switches unless desired, or keep `showsDelta: true` so switching months shows the difference cleanly—builder may disable `showsDelta` during month switches if it feels noisy, keeping it enabled for live balance updates).

## Architecture & Screen Design

### Navigation (`RootView.swift`)
Four tabs:
1. **Dashboard** (`MonthView`, tag `0`, SF Symbol `"rectangle.grid.2x2"`): daily/monthly command center.
2. **Analysis** (`AnalysisView`, tag `1`, SF Symbol `"chart.bar.xaxis"`): spending analytics & insights.
3. **Expenses** (`ExpensesView`, tag `2`, SF Symbol `"list.bullet"`): full searchable transaction ledger (unchanged).
4. **Settings** (`SettingsView`, tag `3`, SF Symbol `"gear"`): configuration, fixed templates, backup, export (unchanged).

### Reusable Drill-Down View (`FilteredExpensesView.swift`)
Rather than mutating the `Expenses` tab's filter state across tabs, tapping any drill-down target on `Dashboard` or `Analysis` pushes `FilteredExpensesView(title:subtitle:filter:)` onto the current `NavigationStack`:
- Reuses `ExpenseFilter` (extended with an optional `merchantNormalizedExact: String?` for exact Top Merchant drill-downs and optional `excludeFixed: Bool` for variable-only drill-downs—both default to `nil`/`false` so existing `Expenses` tab behavior and tests are unchanged), `ExpenseRow` (extracted from `ExpensesView` so both views share one row component), `ExpenseDetailView`, swipe-to-delete with `PendingDeletion` + `UndoToast`, and a compact total summary header.
- Gives instant native back navigation back to the exact scroll position on `Dashboard` or `Analysis`.

### Screen 1: Dashboard (`MonthView.swift`)

```
┌──────────────────────────────────────┐
│  <      December 2026      >   [+][↑]│  ← Month switcher pill (+ Today chip if not current month)
├──────────────────────────────────────┤
│ [!] 2 expenses need review         › │  ← Only shown when reviewCount > 0; pushes review list
├──────────────────────────────────────┤
│ LEFT OVER                            │
│ 1.247,30 €                           │  ← SwiftPieces Odometer
│ 2.750,00 € income · 1.502,70 € spent │
│ ████████████░░░░░░░░░░░░             │  ← Usage bar
│ 24 days left · ≈ 51,97 € / day       │
│ ● Projected finish: +412 €           │  ← Finanzguru-style Prognose pill (current month only)
├──────────────────────────────────────┤
│ BUDGETS                              │
│ [🏠] Fixed           810,00 € · Paid │
│ [🛒] Groceries     38,00 € left    › │  ← Tappable row + vertical day-of-month pace tick on bar
│      ██████████|░░  212 / 250 €      │     Long-press context menu still edits month budget
│ [🍴] Leisure       22,00 € left    › │
│ [🛋] Household     45,00 € left    › │
│ [🍃] Savings buf   840,00 € left   › │
├──────────────────────────────────────┤
│ RECENT EXPENSES            See all › │  ← Up to 5 latest non-fixed expenses in month
│ [☕] Starbucks  Today       5,60 € › │
│ [🥐] Bäckerei   Today       4,80 € › │
├──────────────────────────────────────┤
│ INCOME                  2.750,00 € ⌄ │  ← Collapsible card: edit base income, add/delete entries
└──────────────────────────────────────┘
```

Key behaviors:
- `ScrollView` over `Color(.systemGroupedBackground)` with `.glassSurface(.rect(cornerRadius: 20))` cards (16 pt horizontal padding, 16 pt card spacing).
- **Needs review banner (global):** Counts all expenses across all months where `expense.needsReview == true` (matching `ExpenseFilter.reviewOnly` exactly, so the banner count and pushed list always match 1:1 and never miss a late-month expense from yesterday's previous month). Tapping pushes `FilteredExpensesView` with `ExpenseFilter(reviewOnly: true)` and no date bounds.
- **Month switcher** keeps the exact `firstKey ... lastKey` bounds and `MonthService.ensureMonth(monthKey)` logic. Shows a small `"Today"` button when `monthKey != currentKey`.
- **Budget rows:** Tapping any row pushes `FilteredExpensesView` scoped to `(category, monthStart...monthEnd)`. Budget editing for `groceries`, `leisure`, and `household` remains available via long-press context menu (and accessibility action), preserving existing behavior.
- **Pace tick on variable budget bars (current month only):** A subtle 2 pt vertical indicator placed at `monthProgress = dayOfMonth / daysInMonth` across the `UsageBar`. When `spentFraction > monthProgress + 0.10` and `status == .ok`, show a calm secondary caption `"Ahead of pace"`; otherwise keep it clean.
- **Recent expenses:** Shows up to 5 latest expenses in `monthKey` (excluding `isFixed` template entries so real card/manual purchases are visible; falls back to showing fixed if no variable expenses exist yet). `"See all"` pushes all expenses for `monthKey`.
- **Income card:** Full parity with existing `MonthView`—tap base monthly income to edit via alert, add extra income via `IncomeEntrySheet`, swipe/button to delete extra income entries.

### Screen 2: Analysis (`AnalysisView.swift`)

```
┌──────────────────────────────────────┐
│ Analysis                             │
│ [ Month | 3M | 6M | 1Y ]             │  ← GlassSegments (drives Category Ring & Top Merchants)
├──────────────────────────────────────┤
│ ┌──────────────┐ ┌──────────────┐    │
│ │ SPENT   -8%  │ │ SAVED  +4%   │    │  ← 2×2 Grid of SwiftPieces LiveStat tiles
│ │ 1.502 €      │ │ 45,4 %       │    │     (current month value, MoM delta, 6M sparkline)
│ │ ∿∿∿∿∿●       │ │ ∿∿∿∿∿●       │    │
│ └──────────────┘ └──────────────┘    │
│ ┌──────────────┐ ┌──────────────┐    │
│ │ DAILY AVG    │ │ FIXED SHARE  │    │
│ │ 28,90 €      │ │ 29,5 %       │    │
│ └──────────────┘ └──────────────┘    │
├──────────────────────────────────────┤
│ CATEGORY BREAKDOWN                   │
│         ╭───────╮                    │  ← SwiftPieces RingBreakdown
│         │ [FOOD]│ [38%]              │     Colors from Category.tint
│         │ 212 € │                    │
│         ╰───────╯                    │
│  [■ Groceries   212 €   38%]         │  ← Built-in legend chips
│  [ View Groceries expenses → ]       │  ← Appears when a slice is selected; pushes drill-down
├──────────────────────────────────────┤
│ CASHFLOW TREND    [Spending|Saved]   │  ← GlassSegments metric toggle + bar/line toggle button
│  1.502 €   [-6,2%]                   │  ← SwiftPieces ScrubChart
│  ▁ ▄ ▆ ▃ ▅ █                         │     Built-in [ 3M | 6M | 1Y | All ] liquid picker
├──────────────────────────────────────┤
│ SPENDING RHYTHM                      │
│ 14 no-spend · 34 € avg · 98 € peak   │  ← Finance-appropriate header (last 30 days)
│ ░ ▒ ▓ █ ░ ▒ ░ ▓ ▒ ░ ...              │  ← SwiftPieces ActivityHeatmap (showsSummary: false)
│ Daily variable spend · tap to inspect│     Tap day or button to inspect that day's expenses
├──────────────────────────────────────┤
│ TOP MERCHANTS                        │
│ 1. REWE          4× · 127,20 €   ›   │  ← Top 5 variable merchants in selected scope
│    ████████████░░                    │     Tap row → pushes FilteredExpensesView for merchant
│ 2. Lidl          3× ·  84,80 €   ›   │
└──────────────────────────────────────┘
```

Key behaviors:
- **Empty states:** When there are no expenses yet, show a clean `ContentUnavailableView` explaining that analytics will appear once expenses are logged (with a `+` button in the toolbar to add a manual entry). Individual cards handle zero/partial history gracefully (e.g., `delta = nil` when previous month has no data, savings rate hides or shows `—` when income is 0).
- **Period scope (`AnalysisPeriod`: `.month`, `.threeMonths`, `.sixMonths`, `.year`):** Controls **Category Breakdown** and **Top Merchants** so users can inspect both "this month" and "last 12 months". Ranges are **calendar-month aligned** to match `DateRangePreset` in `ExpenseFilter.swift` and `ScrubChart`'s monthly buckets: from the 1st of the start month (0 / 2 / 5 / 11 months before `today`'s month) through the last day of `today`'s calendar month (so next month's pre-materialized fixed expenses never leak in, and `3M` always covers exactly 3 sets of monthly fixed costs). The 2×2 **KPI Grid** always summarizes the current month with 6-month sparkline history and MoM comparison. **Cashflow Trend** uses `ScrubChart`'s own built-in `3M / 6M / 1Y / All` range picker. **Spending Rhythm** displays the trailing 16 weeks ending today.
- **RingBreakdown drill-down:** Selecting a slice updates `selectedCategory`. A sleek action pill `"View <Category> expenses"` appears below the ring and pushes `FilteredExpensesView` filtered to that category and the active `AnalysisPeriod` date range.
- **Heatmap drill-down:** Binding `selectedDay: Date?` on `ActivityHeatmap` shows the scrub callout in EUR; when a day with spending is selected, a compact inline bar `"<Date> · <Amount> · View →"` lets the user jump straight to that day's expenses.

## Pure Calculation Layer (`ExpenseTracker/Core/AnalyticsCalculator.swift`)

All analytics math lives in `enum AnalyticsCalculator` (stateless, injectable `today: Date`, `calendar: Calendar`, `baseCurrency: String`):

1. **`forecast(expenses:incomeEntries:settings:monthKey:today:calendar:baseCurrency:) -> MonthForecast?`**
   - Returns `nil` unless `monthKey` matches `today`'s month.
   - `fixedTotal` = sum of counted expenses in `monthKey` where `isFixed == true`.
   - `variableSpent` = sum of counted expenses in `monthKey` where `isFixed == false`.
   - `dayOfMonth` = `calendar.component(.day, from: today)` (min 1); `daysInMonth` = calendar days in month.
   - `dailyVariableBurn` = `max(variableSpent, 0) / Decimal(dayOfMonth)`.
   - `projectedTotalExpenses` = `fixedTotal + dailyVariableBurn * Decimal(daysInMonth)`.
   - `projectedLeftOver` = `totalIncome - projectedTotalExpenses`.
   - `monthProgress` = `Double(dayOfMonth) / Double(daysInMonth)`.

2. **`kpis(expenses:incomeEntries:allSettings:monthKey:today:calendar:baseCurrency:) -> AnalysisKPIs`**
   - Computes 6-month trailing window ending at `monthKey` (oldest first).
   - For each month in the window, computes:
     - `totalSpent` (counted expenses)
     - `totalIncome` (`MonthSettings.income` + `IncomeEntry` sum for that month)
     - `netSaved = totalIncome - totalSpent`
     - `savingsRate = totalIncome > 0 ? Double(netSaved / totalIncome) : 0`
     - `dailyVariableAvg = max(variableSpent, 0) / Decimal(elapsedDays)` (`dayOfMonth` if current month, else `daysInMonth`)
     - `fixedShare = totalIncome > 0 ? Double(fixedTotal / totalIncome) : (totalSpent > 0 ? Double(fixedTotal / totalSpent) : 0)`
   - MoM `delta` for each KPI: `(current - previous) / abs(previous)` for ratios/amounts when `previous != 0`, or `current - previous` (percentage-point delta) for rates (`savingsRate`, `fixedShare`) so `LiveStat` displays intuitive deltas without divide-by-zero blowups.

3. **`categoryBreakdown(expenses:period:today:calendar:baseCurrency:) -> [CategoryBreakdownItem]`**
   - Filters counted expenses within `period.dateRange(today:calendar:)` (calendar-month aligned: inclusive from the 1st of `(currentMonth - (months - 1))` through the last day of `today`'s calendar month).
   - Sums net spend per `Category`, keeps categories with `total > 0`, sorted descending by `total`.

4. **`trendSeries(expenses:incomeEntries:allSettings:firstUseMonth:today:calendar:baseCurrency:) -> TrendDatasets`**
   - Produces `[TrendRangeSeries]` for `3M` (3 pts), `6M` (6 pts), `1Y` (12 pts), and `All` (from `firstUseMonth` to current month, min 2 pts) for both `.spending` and `.netSaved`.
   - Uses `MonthKey.startDate(key)` as each point's `Date` so `ScrubChart` formats month axis labels cleanly.

5. **`dailyVariableSpending(expenses:weeks:today:calendar:baseCurrency:) -> DailySpendingReport`**
   - Filters counted expenses where `!isFixed` within the trailing `weeks` (default 16) up to end of `today`.
   - Aggregates net daily total per `calendar.startOfDay(for: date)`, keeping days with net total `> 0` in `byDay: [Date: Double]`.
   - Computes trailing 30-day summary (or days since `firstUseMonth` if newer, capped at 30): `noSpendDays`, `spendDays`, `avgOnSpendDays`, `peakDay: (date: Date, amount: Decimal)?`.

6. **`topMerchants(expenses:period:limit:today:calendar:baseCurrency:) -> [MerchantSummary]`**
   - Filters counted expenses where `!isFixed` within `period.dateRange(today:calendar:)`.
   - Groups by normalized key (`merchantNormalized.isEmpty ? displayMerchant : merchantNormalized`), keeps display name from the most recent transaction in each group, tracks `total`, `count`, and most frequent `category`.
   - Keeps `total > 0`, sorts descending by `total`, returns top `limit` (default 5).

7. **`reviewCount(expenses:) -> Int`**
   - Counts all expenses where `needsReview == true` (globally across all months, matching `ExpenseFilter.reviewOnly` 1:1).

## What's Left to the Builder

- Exact spacing, typography sizes, and subtle light/dark color tuning for custom cards (while honoring Dynamic Type and maintaining WCAG contrast).
- Whether `ExpenseRow` is moved to its own file (`ExpenseTracker/Views/ExpenseRow.swift`) or shared from `FilteredExpensesView.swift`.
- Expanding `DemoData.swift` (if helpful for previews/screenshots) while keeping existing demo scenarios valid.
- Exact `ScrubChart` date-label tweak if monthly points need `"MMM"` / `"MMM yy"` formatting instead of day-level formatting.
- Writing comprehensive Swift Testing (`import Testing`) unit tests for `AnalyticsCalculator` and the German decimal-separator parsing helper in `ExpenseTrackerTests/AnalyticsTests.swift`.
- Capturing clean iOS Simulator screenshots (`docs/screenshots/dashboard.png`, `docs/screenshots/analysis.png`, `docs/screenshots/expenses.png`) with `-demoData` and updating `README.md` to embed them and highlight the app's core features (automatic Apple Pay logging, Dashboard & month-end forecast, Finanzguru-style Analysis, budgets & alerts, widgets, Face ID, offline Excel/JSON backup).
