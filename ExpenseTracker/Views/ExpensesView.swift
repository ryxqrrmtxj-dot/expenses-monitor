import SwiftUI
import SwiftData

struct ExpensesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @State private var search = ""
    @State private var categoryFilter: Category?
    @State private var monthFilter: String?
    @State private var reviewOnly = false

    private var months: [String] {
        Array(Set(expenses.map { MonthKey.key(for: $0.date) })).sorted(by: >)
    }

    private var filtered: [Expense] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return expenses.filter { e in
            if let c = categoryFilter, e.category != c.rawValue { return false }
            if let m = monthFilter, MonthKey.key(for: e.date) != m { return false }
            if reviewOnly && !e.needsReview { return false }
            if !q.isEmpty,
               !e.merchant.localizedCaseInsensitiveContains(q),
               !e.merchantNormalized.localizedCaseInsensitiveContains(q) { return false }
            return true
        }
    }

    var body: some View {
        let filtered = filtered
        NavigationStack {
            List {
                ForEach(filtered) { expense in
                    NavigationLink {
                        ExpenseDetailView(expense: expense)
                    } label: {
                        ExpenseRow(expense: expense)
                    }
                }
                .onDelete { offsets in
                    let items = filtered
                    let dates = offsets.map { items[$0].date }
                    for index in offsets { context.delete(items[index]) }
                    try? context.save()
                    DataChangeHandler.schedule(context: context, dates: dates)
                }
            }
            .overlay {
                if filtered.isEmpty {
                    ContentUnavailableView("No expenses", systemImage: "tray")
                }
            }
            .searchable(text: $search, prompt: "Merchant")
            .navigationTitle("Expenses")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Category", selection: $categoryFilter) {
                            Text("All categories").tag(Category?.none)
                            ForEach(Category.allCases, id: \.self) { Text($0.rawValue).tag(Category?.some($0)) }
                        }
                        Picker("Month", selection: $monthFilter) {
                            Text("All months").tag(String?.none)
                            ForEach(months, id: \.self) { Text(MonthKey.title($0)).tag(String?.some($0)) }
                        }
                        Toggle("Needs review only", isOn: $reviewOnly)
                    } label: {
                        Image(systemName: categoryFilter != nil || monthFilter != nil || reviewOnly
                              ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                }
            }
        }
    }
}

private struct ExpenseRow: View {
    let expense: Expense

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.displayMerchant).font(.headline)
                Text(Formatters.date.string(from: expense.date))
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text(expense.category).font(.caption)
                    Text(expense.categorySource)
                        .font(.system(size: 9).bold())
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.2), in: Capsule())
                }
                .foregroundStyle(.secondary)
                if let card = expense.card, !card.isEmpty {
                    Text(card).font(.caption).foregroundStyle(.secondary)
                }
                if expense.needsReview {
                    Text("Needs review")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.orange.opacity(0.2), in: Capsule())
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            Text(Formatters.currency(expense.amount, code: expense.currency))
                .monospacedDigit()
                .foregroundStyle(expense.amount < 0 ? Color.green : Color.primary)
        }
    }
}
