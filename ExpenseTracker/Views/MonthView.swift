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
            List {
                Section { switcher }
                totalsSection(summary)
                categorySection(summary)
                incomeSection
                chartsSection(summary)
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
            .sheet(isPresented: $showManual) { ManualEntrySheet() }
            .sheet(isPresented: $showIncome) { IncomeEntrySheet() }
            .alert("Monthly income", isPresented: $editIncome) {
                TextField("Amount", text: $incomeText).keyboardType(.numbersAndPunctuation)
                Button("Save") {
                    if let v = try? AmountParser.parse(incomeText).value { settings.income = v; try? context.save(); DataChangeHandler.schedule(context: context) }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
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

    private func totalsSection(_ summary: MonthSummary) -> some View {
        Section {
            HStack {
                totalCell("Income", summary.totalIncome, .primary)
                totalCell("Expenses", summary.totalExpenses, .primary)
                totalCell("Left over", summary.leftOver, summary.leftOver < 0 ? .red : .green)
            }
        }
    }

    private func totalCell(_ title: String, _ value: Decimal, _ color: Color) -> some View {
        VStack {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(Formatters.base(value)).font(.subheadline.bold()).foregroundStyle(color)
                .minimumScaleFactor(0.7).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func color(_ status: BudgetStatus) -> Color {
        switch status {
        case .ok: return .primary
        case .warning: return .orange
        case .over: return .red
        }
    }

    private func categorySection(_ summary: MonthSummary) -> some View {
        Section {
            HStack {
                Text("Category").frame(maxWidth: .infinity, alignment: .leading)
                Text("Budget").frame(width: 76, alignment: .trailing)
                Text("Spent").frame(width: 76, alignment: .trailing)
                Text("Left").frame(width: 76, alignment: .trailing)
            }
            .font(.caption).foregroundStyle(.secondary)
            ForEach(summary.rows, id: \.category) { row in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(row.category.rawValue).font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(Formatters.base(row.budget)).frame(width: 76, alignment: .trailing)
                        Text(Formatters.base(row.spent)).frame(width: 76, alignment: .trailing)
                        Text(Formatters.base(row.left)).frame(width: 76, alignment: .trailing)
                            .foregroundStyle(color(row.status))
                    }
                    .font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                    if row.budget > 0 {
                        ProgressView(value: min(max(fraction(row), 0), 1))
                            .tint(color(row.status) == .primary ? .accentColor : color(row.status))
                    }
                }
            }
        }
    }

    private func fraction(_ row: CategoryRow) -> Double {
        guard row.budget > 0 else { return 0 }
        return NSDecimalNumber(decimal: row.spent / row.budget).doubleValue
    }

    private var incomeSection: some View {
        Section("Income") {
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
                    Text([Formatters.date.string(from: entry.date), entry.note].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .onDelete { offsets in
                for i in offsets { context.delete(monthIncome[i]) }
                try? context.save()
                DataChangeHandler.schedule(context: context)
            }
            Button("Add income") { showIncome = true }
        }
    }

    private func chartsSection(_ summary: MonthSummary) -> some View {
        Section("Charts") {
            Text("Spent per category").font(.subheadline)
            Chart(summary.rows.filter { $0.category != .uncategorized || $0.spent != 0 }, id: \.category) { row in
                BarMark(x: .value("Category", row.category.rawValue), y: .value("Spent", NSDecimalNumber(decimal: row.spent).doubleValue))
            }
            .frame(height: 180)
            Text("Total spending, last 6 months").font(.subheadline)
            Chart(MonthCalculator.monthlyTotals(expenses: expenses, endingAt: monthKey), id: \.key) { item in
                BarMark(x: .value("Month", MonthKey.shortTitle(item.key)), y: .value("Spent", NSDecimalNumber(decimal: item.total).doubleValue))
            }
            .frame(height: 180)
        }
    }
}
