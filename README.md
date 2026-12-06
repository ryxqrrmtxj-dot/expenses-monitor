# Expense Tracker

A private, offline iPhone app that logs card payments automatically. A Shortcuts automation fires when you pay with Wallet and hands the merchant, amount and card to the app, which files the expense, shows a monthly budget overview, keeps a widget up to date and writes an Excel file. No accounts, no network access, no third-party code.

## Requirements

- Xcode 27 or newer, an iPhone on iOS 26 or newer, a free Apple ID (Personal Team).
- Language English; money in EUR with German formats (12,34 €, dd.MM.yyyy).

## First install (free Personal Team)

1. Xcode > Settings > Accounts: add your Apple ID.
2. Open `ExpenseTracker.xcodeproj`. For all three targets (ExpenseTracker, ExpenseWidget, ExpenseTrackerTests) set Signing > Team to your Personal Team.
3. On the iPhone: Settings > Privacy & Security > Developer Mode > On (restart).
4. Select your iPhone and press Run. Then trust the profile under Settings > General > VPN & Device Management.
5. **Never change the bundle ID `com.aminabbes.expensetracker`.** A different ID is a different app with a different data store, and the old data is lost.

## The 7-day routine

Free provisioning expires after 7 days, so reinstall weekly:

- Wireless install: once, with the phone cabled, open Xcode > Window > Devices and Simulators, select the iPhone and tick "Connect via network". Afterwards Run works over the same Wi-Fi.
- Settings > App expiry shows the remaining days. A local notification arrives 24 h before expiry.
- Installing over the existing app keeps your data. **Deleting the app deletes the data**: use Settings > Backup > Back up now first.
- Free accounts allow at most 3 apps per device and 10 App IDs per 7 days.

## Shortcut automation

1. Shortcuts app > Automation > + > Wallet.
2. Choose all cards (and passes).
3. Select Run Immediately and turn off Notify When Run, then tap Next.
4. New Blank Automation > add the action "Log Expense" (Expense Tracker).
5. Tap Merchant > Shortcut Input > change the property to Merchant.
6. Amount > Shortcut Input > property Amount.
7. Card > Shortcut Input > property Card or Pass. Tap Done.
8. Settings > Mobile Service (Mobile Data): make sure Wallet is ON.

The Setup screen in the app (Settings > Setup) repeats these steps and has a "Log test expense" button.

## Categories

- Rules live in `ExpenseTracker/Resources/CategoryRules.json`. Keywords match whole words only, ignoring case and accents. If several match, the one appearing earliest in the merchant name wins, then the longest. Edit the file and rebuild the app.
- Learned mappings (set by changing a category on an expense) beat the rules. On supported devices Apple Intelligence is a last-resort fallback for unknown merchants (never saved as a learned mapping).
- Merchant names are cleaned (payment prefixes, legal forms, store numbers, trailing city) before matching.

## Excel export

After every change the app writes `Expenses.xlsx` to its Documents folder (visible in Files > On My iPhone > Expense Tracker, and via the share buttons). One sheet per month, oldest first: summary (income, expenses, left over), a category table (budget, spent, left) driven by formulas, the income list, the expense list (fixed costs first) and, if present, a "Not counted - needs review" section for non-EUR payments.

## Backup and restore

Settings > Backup > Back up now writes a JSON file to Documents/Backups (visible in Files) and offers to share it. "Restore from backup..." validates the file first, asks for confirmation and then replaces all data (expenses, learned mappings, months, income, fixed costs and settings). Intent logs are not included.

## Known limits

- Only Wallet card payments are captured. Online purchases, bank transfers and cash are not: add them with the + button (manual entry).
- Non-EUR payments are stored but not counted until you enter the EUR amount and mark them reviewed.
- The Wallet automation can occasionally fail, run late or time out. Check Settings > Debug log.
- Apple Intelligence categorization only works on supported devices with Apple Intelligence turned on.
- Widgets refresh after every change, but iOS may delay widget updates.
- Face ID lock (optional) only covers the app UI; shortcuts, notifications, widgets and export keep working while locked.
