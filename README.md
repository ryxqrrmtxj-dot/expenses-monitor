# Expense Tracker

A private, offline iOS expense tracker inspired by Finanzguru and built with native SwiftUI, SwiftData, Swift Charts, and iOS 26 Liquid Glass components from [SwiftPieces](https://swiftpieces.com).

An Apple Shortcuts automation fires whenever you pay with Apple Pay / Wallet and hands the merchant, amount, and card straight to the app—no bank logins, no cloud accounts, no network access, and zero third-party package dependencies.

<p align="center">
  <img src="docs/screenshots/dashboard.png" alt="Dashboard with rolling Odometer balance, month-end forecast, review inbox, and budget pace markers" width="23%" />
  &nbsp;
  <img src="docs/screenshots/analysis.png" alt="Analysis tab with LiveStat KPI sparkline tiles and interactive RingBreakdown category donut" width="23%" />
  &nbsp;
  <img src="docs/screenshots/analysis-charts.png" alt="Cashflow trend ScrubChart and 16-week daily Spending rhythm heatmap" width="23%" />
  &nbsp;
  <img src="docs/screenshots/expenses.png" alt="Searchable Expenses ledger with category icons and Needs review badges" width="23%" />
</p>

## Features

### Dashboard & Month-End Forecast
- **Rolling balance hero:** Mechanical digit-rolling `Odometer` balance showing what is left over this month, paired with income vs. spent totals and a daily spending allowance (`days left · ≈ per day`).
- **Month-end forecast (*Prognose*):** Keeps fixed costs flat and extrapolates your daily variable burn rate to project where you will finish the month.
- **Budget pace tracking & drill-downs:** Category progress bars include a day-of-month pace marker so you can spot overspending early. Tap any budget row to inspect its expenses, or long-press to adjust that month's budget.
- **Review inbox:** Surfaces uncategorized and foreign-currency payments right at the top of the Dashboard for quick triage.

### Interactive Spending Analysis
- **2×2 KPI tiles (`LiveStat`):** Tracks monthly spend, savings rate, daily variable average, and fixed-cost share—each with month-over-month delta chips and hold-to-scrub, tap-to-expand 6-month sparklines.
- **Category breakdown (`RingBreakdown`):** Scrub around the ring with haptic ticks to isolate any category's share and jump directly into its transactions across `Month`, `3M`, `6M`, or `1Y`.
- **Cashflow & spending trend (`ScrubChart`):** Switch between **Spending** and **Net saved** in bar or line mode across `3M / 6M / 1Y / All`, scrub individual months, or hold-and-drag to measure the delta between any two points.
- **Daily spending rhythm (`ActivityHeatmap`):** 16-week calendar heatmap of daily variable spending (excluding fixed costs so day-1 rent doesn't wash out daily habits) with 30-day no-spend days, average spend day, and peak day metrics.
- **Top merchants:** Ranked list of where your variable spending goes most, with one-tap drill-down to each merchant's history.

### Automatic Logging, Privacy & Export
- **Wallet / Apple Pay automation:** Logs card payments automatically via an App Intent (`Log Expense`) triggered by iOS Shortcuts, plus fast manual entry for cash, transfers, and online orders.
- **Smart categorization:** Cleans noisy merchant strings, applies keyword rules (`CategoryRules.json`), learns from your manual category edits, and falls back to on-device Apple Intelligence when available.
- **Home & Lock Screen widgets:** Keeps remaining balance and top category budgets visible at a glance.
- **Offline Excel & JSON backups:** Automatically maintains a formula-driven `Expenses.xlsx` workbook (one sheet per month) in the Files app, plus one-tap validated JSON backup & restore.
- **Optional Face ID lock:** Locks the app UI while allowing Shortcuts, notifications, widgets, and export to keep running seamlessly.

## Requirements

- Xcode 27 or newer, an iPhone on iOS 26 or newer, and a free Apple ID (Personal Team).
- English UI; money formatted in EUR with German conventions (`1.234,56 €`, `dd.MM.yyyy`) — base currency and warning threshold are configurable in Settings.

## First install (free Personal Team)

1. Xcode > Settings > Accounts: add your Apple ID.
2. Open `ExpenseTracker.xcodeproj`. For all three targets (`ExpenseTracker`, `ExpenseWidget`, `ExpenseTrackerTests`), set **Signing & Capabilities > Team** to your Personal Team.
3. On the iPhone: **Settings > Privacy & Security > Developer Mode > On** (restart).
4. Select your iPhone and press **Run**. Then trust the profile under **Settings > General > VPN & Device Management**.
5. **Never change the bundle ID `com.aminabbes.expensetracker`.** A different ID creates a separate app container and data store.

## The 7-day routine

Free provisioning expires after 7 days, so reinstall weekly:

- **Wireless install:** Once, with the phone cabled, open Xcode > Window > Devices and Simulators, select the iPhone, and tick **Connect via network**. Afterwards Run works over Wi-Fi.
- **Settings > App expiry** shows the remaining days, and a local notification arrives 24 h before expiry.
- Installing over the existing app keeps your data. **Deleting the app deletes the data** — run **Settings > Backup > Back up now** first.
- Free Apple accounts allow at most 3 apps per device and 10 App IDs per 7 days.

## Shortcut automation

1. Shortcuts app > **Automation** > **+** > **Wallet**.
2. Choose all cards (and passes).
3. Select **Run Immediately** and turn off **Notify When Run**, then tap **Next**.
4. **New Blank Automation** > add the action **Log Expense** (Expense Tracker).
5. Tap **Merchant** > Shortcut Input > change the property to **Merchant**.
6. **Amount** > Shortcut Input > property **Amount**.
7. **Card** > Shortcut Input > property **Card or Pass**. Tap **Done**.
8. **Settings > Mobile Service (Mobile Data)**: make sure **Wallet** is ON.

The Setup screen in the app (**Settings > Setup**) repeats these steps and includes a **Log test expense** button.

## Categories

- Rules live in `ExpenseTracker/Resources/CategoryRules.json`. Keywords match whole words only, ignoring case and accents. If several match, the one appearing earliest in the merchant name wins, then the longest.
- Learned mappings (created when you change an expense's category) beat the rules. On supported devices, on-device Apple Intelligence acts as a last-resort fallback for unknown merchants (never saved as a learned mapping).
- Merchant names are cleaned (payment prefixes, legal forms, store numbers, trailing city) before matching.

## Excel export

After every change, the app writes `Expenses.xlsx` to its Documents folder (visible in **Files > On My iPhone > Expense Tracker**, and via the share button). One sheet per month, oldest first: summary (income, expenses, left over), a formula-driven category table (budget, spent, left), the income list, the expense list (fixed costs first), and—when present—a "Not counted - needs review" section for non-base-currency payments.

## Backup and restore

**Settings > Backup > Back up now** writes a JSON snapshot to `Documents/Backups` (visible in Files) and offers to share it. **Restore from backup...** validates the file first, asks for confirmation, and atomically replaces all data (expenses, learned mappings, months, income, fixed costs, and settings). Intent logs are excluded.

## Known limits

- Only Wallet card payments are captured automatically; online purchases, bank transfers, and cash can be added manually via the **+** button.
- Foreign-currency payments are stored and flagged for review, and excluded from totals until you enter the base-currency amount and mark them reviewed.
- iOS Wallet automations can occasionally run late or time out; inspect **Settings > Debug log** to review or retry entries.
- Apple Intelligence categorization requires a supported device with Apple Intelligence enabled.
- Widgets refresh after every change, though iOS may throttle background widget updates.
- Face ID lock covers the app UI only; shortcuts, notifications, widgets, and export continue working while locked.
