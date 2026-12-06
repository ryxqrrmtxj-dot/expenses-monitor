import SwiftUI
import SwiftData
import Charts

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
    @State private var selectedLabel: String?

    private var currentKey: String { MonthKey.key(for: Date()) }
    private var lastKey: String { MonthKey.adding(1, to: currentKey) }

    private var settings: MonthSettings {
        allSettings.first { $0.monthKey == monthKey } ?? MonthSettings(monthKey: monthKey)
    }

    private var monthIncome: [IncomeEntry] {
        incomeEntries.filter { MonthKey.key(for: $0.date) == monthKey }.sorted { $0.date > $1.date }
    }

    var body: some View {
        let summary = MonthCalculator.summary(expenses: expenses, incomeEntries: incomeEntries, settings: settings)
        NavigationStack {
            ScrollViewReader { proxy in
            List {
                Section { switcher }
                summarySection(summary)
                categorySection(summary)
                trendSection
                incomeSection
            }
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-monthScrollTo") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { proxy.scrollTo("trend", anchor: .top) }
                }
                #endif
            }
            .navigationTitle("Month")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if FileManager.default.fileExists(atPath: ExportService.fileURL.path) {
                    ToolbarItem(placement: .secondaryAction) {
                        ShareLink(item: ExportService.fileURL) { Image(systemName: "square.and.arrow.up") }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showManual = true } label: { Image(systemName: "plus") }
                }
            }
            .task(id: monthKey) { ensure() }
            }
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
                    if let v = try? AmountParser.parse(incomeText).value { settings.income = v; try? context.save(); DataChangeHandler.schedule(context: context) }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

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

    /// Chart tap: jump to that month if within the first-use ... next-month limits.
    private func jump(toLabel label: String, in totals: [(key: String, total: Decimal)]) {
        selectedLabel = nil
        guard let key = totals.first(where: { MonthKey.shortTitle($0.key) == label })?.key,
              key >= firstKey, key <= lastKey else { return }
        monthKey = key
    }

    private func ensure() {
        let service = MonthService(context: context)
        _ = try? service.ensureMonth(monthKey)
        if let f = try? service.firstUseMonth() { firstKey = f }
    }

    private var switcher: some View {
        HStack {
            Button { monthKey = MonthKey.adding(-1, to: monthKey) } label: { Image(systemName: "chevron.left") }
                .disabled(monthKey <= firstKey)
            Spacer()
            Text(MonthKey.title(monthKey)).font(.title2.bold())
            Spacer()
            Button { monthKey = MonthKey.adding(1, to: monthKey) } label: { Image(systemName: "chevron.right") }
                .disabled(monthKey >= lastKey)
        }
        .buttonStyle(.borderless)
    }

    private func summarySection(_ summary: MonthSummary) -> some View {
        let allowance = MonthCalculator.dailyAllowance(leftOver: summary.leftOver, monthKey: monthKey, today: Date())
        let used = summary.totalIncome > 0
            ? NSDecimalNumber(decimal: summary.totalExpenses / summary.totalIncome).doubleValue : (summary.totalExpenses > 0 ? 1 : 0)
        return Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Left over").font(.subheadline).foregroundStyle(.secondary)
                Text(Formatters.base(summary.leftOver))
                    .font(.system(.largeTitle, design: .rounded).bold())
                    .foregroundStyle(summary.leftOver < 0 ? Color.red : Color.primary)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Text("of \(Formatters.base(summary.totalIncome)) income \u{00B7} \(Formatters.base(summary.totalExpenses)) spent")
                    .font(.caption).foregroundStyle(.secondary)
                UsageBar(fraction: used, tint: used > 1 ? .red : .accentColor)
                if let allowance {
                    Text("\(allowance.daysLeft) \(allowance.daysLeft == 1 ? "day" : "days") left \u{00B7} \u{2248} \(Formatters.base(allowance.perDay)) per day")
                        .font(.subheadline)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }

    private func categorySection(_ summary: MonthSummary) -> some View {
        Section("Budgets") {
            ForEach(summary.rows, id: \.category) { row in
                if budget(for: row.category) != nil {
                    BudgetRow(row: row)
                        .contentShape(Rectangle())
                        .contextMenu {
                            Button { beginEditBudget(row.category) } label: {
                                Label("Edit budget for \(MonthKey.title(monthKey))", systemImage: "pencil")
                            }
                        }
                        .accessibilityAction(named: "Edit budget for \(MonthKey.title(monthKey))") { beginEditBudget(row.category) }
                } else {
                    BudgetRow(row: row)
                }
            }
        }
    }

    private var trendSection: some View {
        let totals = MonthCalculator.monthlyTotals(expenses: expenses, endingAt: monthKey)
        let values = totals.map { NSDecimalNumber(decimal: $0.total).doubleValue }
        let nonZero = values.filter { $0 > 0 }
        let average = nonZero.isEmpty ? nil : nonZero.reduce(0, +) / Double(nonZero.count)
        let top = max(values.max() ?? 0, average ?? 0, 1)
        let code = AppDefaults.standard.baseCurrency
        return Section {
            Chart {
                ForEach(totals, id: \.key) { item in
                    BarMark(x: .value("Month", MonthKey.shortTitle(item.key)),
                            y: .value("Spent", NSDecimalNumber(decimal: item.total).doubleValue))
                        .foregroundStyle(item.key == monthKey ? Color.accentColor : Color.gray.opacity(0.4))
                        .cornerRadius(4)
                        .annotation(position: .top) {
                            if item.key == monthKey {
                                Text(Formatters.base(item.total.rounded(0)))
                                    .font(.caption2.bold()).monospacedDigit()
                            }
                        }
                }
                if let average {
                    RuleMark(y: .value("Average", average))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(.secondary)
                        .annotation(position: .top, alignment: .leading) {
                            Text("Avg \(Formatters.base(Decimal(average).rounded(0)))")
                                .font(.caption2).foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                        }
                }
            }
            .chartXSelection(value: $selectedLabel)
            .onChange(of: selectedLabel) { _, label in
                if let label { jump(toLabel: label, in: totals) }
            }
            .chartYScale(domain: 0...(top * 1.25))
            .chartXAxis { AxisMarks { _ in AxisValueLabel() } }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(v, format: .currency(code: code).locale(Formatters.locale).precision(.fractionLength(0)))
                        }
                    }
                }
            }
            .frame(height: 200)
            .padding(.vertical, 4)
        } header: {
            Text("Spending, last 6 months").id("trend")
        }
    }

    private var incomeSection: some View {
        Section {
            DisclosureGroup(isExpanded: $incomeExpanded) {
                Button {
                    incomeText = Formatters.plain(settings.income)
                    editIncome = true
                } label: {
                    HStack {
                        Text("Monthly income").foregroundStyle(.primary)
                        Spacer()
                        Text(Formatters.base(settings.income)).foregroundStyle(.secondary)
                    }
                }
                ForEach(monthIncome) { entry in
                    VStack(alignment: .leading) {
                        HStack {
                            Text(entry.source.isEmpty ? "Income" : entry.source)
                            Spacer()
                            Text(Formatters.base(entry.amount)).foregroundStyle(.green)
                        }
                        Text([Formatters.date.string(from: entry.date), entry.note].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    for i in offsets { context.delete(monthIncome[i]) }
                    try? context.save()
                    DataChangeHandler.schedule(context: context)
                }
                Button("Add income") { showIncome = true }
            } label: {
                HStack {
                    Text("Income").font(.headline)
                    Spacer()
                    Text(Formatters.base(monthIncome.reduce(settings.income) { $0 + $1.amount }))
                        .foregroundStyle(.secondary)
                }
            }
        }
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
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2))
                Capsule().fill(tint)
                    .frame(width: max(geo.size.width * min(max(fraction, 0), 1), fraction > 0 ? height : 0))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

private struct BudgetRow: View {
    let row: CategoryRow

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

    private var statusLabel: (text: String, symbol: String, color: Color)? {
        switch row.status {
        case .ok: return nil
        case .warning: return ("Close to limit", "exclamationmark.triangle.fill", .orange)
        case .over: return ("Over budget", "xmark.octagon.fill", .red)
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
                Text(row.category.rawValue).font(.body)
                Spacer(minLength: 8)
                if isPaid {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Paid")
                    }
                    .font(.body.bold()).foregroundStyle(.secondary)
                } else if row.budget > 0 {
                    Text(leftText).font(.body.bold().monospacedDigit())
                        .foregroundStyle(row.status == .over ? Color.red : Color.primary)
                } else {
                    Text(Formatters.base(row.spent)).font(.body.bold().monospacedDigit())
                }
            }
            if row.budget > 0 {
                UsageBar(fraction: fraction, tint: barTint, height: 8)
            }
            HStack {
                Text(spentText).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let label = statusLabel {
                    HStack(spacing: 4) {
                        Image(systemName: label.symbol)
                        Text(label.text)
                    }
                    .font(.caption.bold()).foregroundStyle(label.color)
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
