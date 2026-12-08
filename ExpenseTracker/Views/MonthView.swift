import SwiftUI
import SwiftData

struct MonthView: View {
    @Environment(\.modelContext) private var context
    @Query private var expenses: [Expense]
    @Query private var incomeEntries: [IncomeEntry]
    @Query private var allSettings: [MonthSettings]

    @State private var monthKey = MonthKey.key(for: Date())
    @State private var firstKey = MonthKey.key(for: Date())
    @State private var showManual = false
    @State private var showIncome = false
    @State private var editIncome = false
    @State private var incomeText = ""
    @State private var incomeExpanded = false
    @State private var budgetCategory: Category?
    @State private var editBudget = false
    @State private var budgetText = ""

    private var currentKey: String { MonthKey.key(for: Date()) }
    private var lastKey: String { MonthKey.adding(1, to: currentKey) }
    private var baseCurrency: String { AppDefaults.standard.baseCurrency }

    private var settings: MonthSettings {
        allSettings.first { $0.monthKey == monthKey } ?? MonthSettings(monthKey: monthKey)
    }

    private var monthIncome: [IncomeEntry] {
        incomeEntries.filter { MonthKey.key(for: $0.date) == monthKey }.sorted { $0.date > $1.date }
    }

    private var monthDateBounds: (from: Date, to: Date) {
        let start = MonthKey.startDate(monthKey)
        let next = MonthKey.startDate(MonthKey.adding(1, to: monthKey))
        let end = Calendar.current.date(byAdding: .day, value: -1, to: next) ?? start
        return (start, end)
    }

    private var recentMonthExpenses: [Expense] {
        let inMonth = expenses
            .filter { MonthKey.key(for: $0.date) == monthKey }
            .sorted { $0.date > $1.date }
        let variable = inMonth.filter { !$0.isFixed }
        return Array((variable.isEmpty ? inMonth : variable).prefix(5))
    }

    var body: some View {
        let summary = MonthCalculator.summary(expenses: expenses, incomeEntries: incomeEntries, settings: settings)
        let forecast = AnalyticsCalculator.forecast(expenses: expenses, incomeEntries: incomeEntries, settings: settings)
        let reviewCount = AnalyticsCalculator.reviewCount(expenses: expenses)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    switcherCard
                    if reviewCount > 0 {
                        reviewBanner(count: reviewCount)
                    }
                    heroCard(summary: summary, forecast: forecast)
                    budgetsCard(summary: summary, forecast: forecast)
                    if !recentMonthExpenses.isEmpty {
                        recentExpensesCard
                    }
                    incomeCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if FileManager.default.fileExists(atPath: ExportService.fileURL.path) {
                    ToolbarItem(placement: .secondaryAction) {
                        ShareLink(item: ExportService.fileURL) { Image(systemName: "square.and.arrow.up") }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showManual = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add expense")
                }
            }
            .task(id: monthKey) { ensure() }
            .sheet(isPresented: $showManual) { ManualEntrySheet() }
            .sheet(isPresented: $showIncome) { IncomeEntrySheet() }
            .alert("Edit budget for \(MonthKey.title(monthKey))", isPresented: $editBudget) {
                TextField("Amount", text: $budgetText).keyboardType(.numbersAndPunctuation)
                Button("Save") { saveBudget() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(budgetCategory?.rawValue ?? "") \u{00B7} applies to this month only.")
            }
            .alert("Monthly income", isPresented: $editIncome) {
                TextField("Amount", text: $incomeText).keyboardType(.numbersAndPunctuation)
                Button("Save") {
                    if let v = try? AmountParser.parse(incomeText).value {
                        settings.income = v
                        try? context.save()
                        DataChangeHandler.schedule(context: context)
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    // MARK: - Month Switcher

    private var switcherCard: some View {
        HStack(spacing: 12) {
            Button {
                monthKey = MonthKey.adding(-1, to: monthKey)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .disabled(monthKey <= firstKey)
            .accessibilityLabel("Previous month")

            Spacer()

            VStack(spacing: 2) {
                Text(MonthKey.title(monthKey))
                    .font(.headline)
                if monthKey != currentKey {
                    Button("Back to current") { monthKey = currentKey }
                        .font(.caption.weight(.semibold))
                }
            }

            Spacer()

            Button {
                monthKey = MonthKey.adding(1, to: monthKey)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .disabled(monthKey >= lastKey)
            .accessibilityLabel("Next month")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassSurface(.capsule)
    }

    // MARK: - Needs Review Banner

    private func reviewBanner(count: Int) -> some View {
        NavigationLink {
            FilteredExpensesView(
                title: "Needs review",
                subtitle: "Uncategorized or foreign-currency items",
                filter: ExpenseFilter(reviewOnly: true)
            )
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(count) \(count == 1 ? "expense needs" : "expenses need") review")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Tap to categorize or enter \(baseCurrency) amount")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .glassSurface(.rect(cornerRadius: 16), tint: Color.orange.opacity(0.14), interactive: true)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Hero Balance Card

    private func heroCard(summary: MonthSummary, forecast: MonthForecast?) -> some View {
        let allowance = MonthCalculator.dailyAllowance(leftOver: summary.leftOver, monthKey: monthKey, today: Date())
        let used = summary.totalIncome > 0
            ? NSDecimalNumber(decimal: summary.totalExpenses / summary.totalIncome).doubleValue
            : (summary.totalExpenses > 0 ? 1 : 0)
        let leftDouble = NSDecimalNumber(decimal: summary.leftOver).doubleValue
        let currencyFormat = FloatingPointFormatStyle<Double>.Currency(code: baseCurrency).locale(Formatters.locale)

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("LEFT OVER")
                    .font(.caption.weight(.semibold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)

                Odometer(value: leftDouble, format: currencyFormat, showsDelta: false)
                    .font(.system(size: 38, weight: .semibold, design: .rounded))
                    .foregroundStyle(summary.leftOver < 0 ? Color.red : Color.primary)
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
            }

            UsageBar(
                fraction: used,
                tint: used > 1 ? .red : .accentColor,
                paceFraction: forecast?.monthProgress,
                height: 10
            )

            HStack(spacing: 12) {
                metricPill(
                    title: "Income",
                    value: Formatters.base(summary.totalIncome),
                    dotColor: .green
                )
                Spacer(minLength: 8)
                metricPill(
                    title: "Spent",
                    value: Formatters.base(summary.totalExpenses),
                    dotColor: used > 1 ? .red : .accentColor,
                    alignment: .trailing
                )
            }

            if allowance != nil || forecast != nil {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    if let allowance {
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("\(allowance.daysLeft) \(allowance.daysLeft == 1 ? "day" : "days") left \u{00B7} \u{2248} \(Formatters.base(allowance.perDay)) / day")
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                        }
                    }
                    if let forecast {
                        forecastPill(forecast)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.rect(cornerRadius: 20))
    }

    private func metricPill(title: String, value: String, dotColor: Color, alignment: HorizontalAlignment = .leading) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(dotColor).frame(width: 7, height: 7)
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }

    private func forecastPill(_ forecast: MonthForecast) -> some View {
        let positive = forecast.projectedLeftOver >= 0
        let rounded = forecast.projectedLeftOver.rounded(0)
        let prefix = positive ? "+" : ""
        let tint: Color = positive ? .teal : .red

        return HStack(spacing: 6) {
            Image(systemName: positive ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis")
                .font(.caption.weight(.semibold))
            Text("Projected month-end:")
                .font(.caption.weight(.medium))
            Text("\(prefix)\(Formatters.base(rounded))")
                .font(.caption.weight(.bold))
                .monospacedDigit()
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(tint.opacity(0.14), in: Capsule())
    }

    // MARK: - Budgets Card

    private func budgetsCard(summary: MonthSummary, forecast: MonthForecast?) -> some View {
        let bounds = monthDateBounds
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Budgets")
                    .font(.headline)
                Spacer()
                Text("Hold to edit")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(summary.rows.enumerated()), id: \.element.category) { index, row in
                    let isVariableBudgeted = budget(for: row.category) != nil
                    let pace = isVariableBudgeted ? forecast?.monthProgress : nil
                    let filter = ExpenseFilter(category: row.category, from: bounds.from, to: bounds.to)

                    NavigationLink {
                        FilteredExpensesView(
                            title: row.category.rawValue,
                            subtitle: MonthKey.title(monthKey),
                            filter: filter
                        )
                    } label: {
                        BudgetRow(row: row, paceFraction: pace)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if isVariableBudgeted {
                            Button { beginEditBudget(row.category) } label: {
                                Label("Edit budget for \(MonthKey.title(monthKey))", systemImage: "pencil")
                            }
                        }
                    }
                    .accessibilityAction(named: isVariableBudgeted ? "Edit budget for \(MonthKey.title(monthKey))" : "View expenses") {
                        if isVariableBudgeted { beginEditBudget(row.category) }
                    }

                    if index < summary.rows.count - 1 {
                        Divider().padding(.vertical, 6)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.rect(cornerRadius: 20))
    }

    // MARK: - Recent Expenses Card

    private var recentExpensesCard: some View {
        let bounds = monthDateBounds
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent expenses")
                    .font(.headline)
                Spacer()
                NavigationLink {
                    FilteredExpensesView(
                        title: MonthKey.title(monthKey),
                        subtitle: "All expenses this month",
                        filter: ExpenseFilter(from: bounds.from, to: bounds.to)
                    )
                } label: {
                    HStack(spacing: 3) {
                        Text("See all")
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                    }
                    .font(.subheadline.weight(.medium))
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(recentMonthExpenses.enumerated()), id: \.element.id) { index, expense in
                    NavigationLink {
                        ExpenseDetailView(expense: expense)
                    } label: {
                        ExpenseRow(expense: expense)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < recentMonthExpenses.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.rect(cornerRadius: 20))
    }

    // MARK: - Income Card

    private var incomeCard: some View {
        let totalIncome = monthIncome.reduce(settings.income) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.22)) { incomeExpanded.toggle() }
            } label: {
                HStack {
                    Text("Income")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(Formatters.base(totalIncome))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(incomeExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if incomeExpanded {
                Divider()

                Button {
                    incomeText = Formatters.plain(settings.income)
                    editIncome = true
                } label: {
                    HStack {
                        Text("Monthly income").foregroundStyle(.primary)
                        Spacer()
                        Text(Formatters.base(settings.income))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Image(systemName: "pencil")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)

                ForEach(monthIncome) { entry in
                    Divider()
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.source.isEmpty ? "Income" : entry.source)
                                .font(.subheadline.weight(.medium))
                            Text([Formatters.date.string(from: entry.date), entry.note].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("+" + Formatters.base(entry.amount))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.green)
                        Button(role: .destructive) {
                            context.delete(entry)
                            try? context.save()
                            DataChangeHandler.schedule(context: context)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete income entry")
                    }
                    .padding(.vertical, 2)
                }

                Divider()

                Button {
                    showIncome = true
                } label: {
                    Label("Add income", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.top, 2)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.rect(cornerRadius: 20))
    }

    // MARK: - Helpers

    private func budget(for category: Category) -> Decimal? {
        switch category {
        case .groceries: return settings.budgetGroceries
        case .leisure: return settings.budgetLeisure
        case .household: return settings.budgetHousehold
        default: return nil
        }
    }

    private func saveBudget() {
        guard let category = budgetCategory, let value = try? AmountParser.parse(budgetText).value, value >= 0 else { return }
        let s = settings
        switch category {
        case .groceries: s.budgetGroceries = value
        case .leisure: s.budgetLeisure = value
        case .household: s.budgetHousehold = value
        default: return
        }
        try? context.save()
        DataChangeHandler.schedule(context: context)
    }

    private func beginEditBudget(_ category: Category) {
        guard let current = budget(for: category) else { return }
        budgetCategory = category
        budgetText = Formatters.plain(current)
        editBudget = true
    }

    private func ensure() {
        let service = MonthService(context: context)
        _ = try? service.ensureMonth(monthKey)
        if let f = try? service.firstUseMonth() { firstKey = f }
    }
}

private extension Decimal {
    func rounded(_ scale: Int) -> Decimal {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }
}

private struct UsageBar: View {
    let fraction: Double
    let tint: Color
    var paceFraction: Double? = nil
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.18))
                Capsule().fill(tint)
                    .frame(width: max(geo.size.width * min(max(fraction, 0), 1), fraction > 0 ? height : 0))
                if let pace = paceFraction, pace > 0, pace < 1 {
                    Capsule()
                        .fill(Color.primary.opacity(0.55))
                        .frame(width: 2, height: height + 4)
                        .offset(x: max(0, min(geo.size.width * pace - 1, geo.size.width - 2)))
                }
            }
        }
        .frame(height: height + (paceFraction != nil ? 4 : 0))
        .accessibilityHidden(true)
    }
}

private struct BudgetRow: View {
    let row: CategoryRow
    var paceFraction: Double? = nil

    private var fraction: Double {
        guard row.budget > 0 else { return 0 }
        return NSDecimalNumber(decimal: row.spent / row.budget).doubleValue
    }

    private var barTint: Color {
        switch row.status {
        case .ok: return row.category.tint
        case .warning: return .orange
        case .over: return .red
        }
    }

    private var isPaid: Bool { row.category == .fixed && row.budget > 0 && row.spent >= row.budget && row.status == .ok }

    private var leftText: String {
        if row.category == .fixed && row.left > 0 { return "\(Formatters.base(row.left)) due" }
        if isPaid { return "Paid" }
        return row.left < 0 ? "\(Formatters.base(-row.left)) over" : "\(Formatters.base(row.left)) left"
    }

    private var isAheadOfPace: Bool {
        guard row.status == .ok, row.budget > 0, let pace = paceFraction else { return false }
        return fraction > pace + 0.10
    }

    private var statusLabel: (text: String, symbol: String, color: Color)? {
        switch row.status {
        case .ok:
            return isAheadOfPace ? ("Ahead of pace", "gauge.with.needle.fill", .secondary) : nil
        case .warning:
            return ("Close to limit", "exclamationmark.triangle.fill", .orange)
        case .over:
            return ("Over budget", "xmark.octagon.fill", .red)
        }
    }

    private var spentText: String {
        row.budget > 0
            ? "\(Formatters.base(row.spent)) of \(Formatters.base(row.budget))"
            : "\(Formatters.base(row.spent)) spent"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                CategoryIcon(category: row.category)
                Text(row.category.rawValue)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                if isPaid {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Paid")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                } else if row.budget > 0 {
                    Text(leftText)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(row.status == .over ? Color.red : Color.primary)
                } else {
                    Text(Formatters.base(row.spent))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            if row.budget > 0 {
                UsageBar(fraction: fraction, tint: barTint, paceFraction: paceFraction, height: 8)
            }
            HStack {
                Text(spentText).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let label = statusLabel {
                    HStack(spacing: 4) {
                        Image(systemName: label.symbol)
                        Text(label.text)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(label.color)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [row.category.rawValue]
        if row.budget > 0 { parts.append(leftText) }
        parts.append(spentText)
        if let label = statusLabel { parts.append(label.text) }
        return parts.joined(separator: ", ")
    }
}
