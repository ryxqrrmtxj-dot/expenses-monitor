import SwiftUI
import SwiftData

struct ExpensesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @State private var filter: ExpenseFilter = {
        var f = ExpenseFilter()
        #if DEBUG
        if let raw = DemoData.argument("-filterCategory") { f.category = Category(rawValue: raw) }
        switch DemoData.argument("-filterPreset") {
        case "thisMonth": let r = DateRangePreset.thisMonth.range(); f.from = r.from; f.to = r.to
        case "lastMonth": let r = DateRangePreset.lastMonth.range(); f.from = r.from; f.to = r.to
        case "last3Months": let r = DateRangePreset.last3Months.range(); f.from = r.from; f.to = r.to
        default: break
        }
        #endif
        return f
    }()
    /// Month keys whose default expanded state was flipped by the user.
    @State private var toggled: Set<String> = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-collapseCurrent") { return [MonthKey.key(for: Date())] }
        #endif
        return []
    }()
    @State private var showManual = false
    @State private var showFilters = false
    @State private var deletion = PendingDeletion<Expense>()

    private var currentKey: String { MonthKey.key(for: Date()) }

    private func isExpanded(_ key: String) -> Bool {
        (filter.isActive || key == currentKey) != toggled.contains(key)
    }

    var body: some View {
        let hiddenID = deletion.hiddenID
        let filtered = filter.apply(to: expenses).filter { $0.id != hiddenID }
        NavigationStack {
            List {
                if filter.hasChips { Section { chips }.listRowSeparator(.hidden) }
                ForEach(MonthGrouping.group(filtered)) { group in
                    let expanded = isExpanded(group.key)
                    Section {
                        if expanded {
                            ForEach(group.expenses) { expense in
                                NavigationLink {
                                    ExpenseDetailView(expense: expense)
                                } label: {
                                    ExpenseRow(expense: expense)
                                }
                            }
                            .onDelete { offsets in
                                let items = group.expenses
                                for index in offsets { deletion.delete(items[index]) }
                            }
                        }
                    } header: {
                        monthHeader(group, expanded: expanded)
                    }
                }
            }
            .overlay { emptyState(filtered: filtered) }
            .searchable(text: $filter.search, prompt: "Merchant")
            .navigationTitle("Expenses")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showFilters = true } label: {
                        Image(systemName: filter.hasChips ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filters")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showManual = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add expense")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if deletion.toastVisible {
                    UndoToast(message: "Expense deleted") { withAnimation { deletion.undo() } }
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: deletion.fadeDuration), value: deletion.toastVisible)
            .sheet(isPresented: $showManual) { ManualEntrySheet() }
            .sheet(isPresented: $showFilters) { ExpenseFilterSheet(filter: $filter) }
            .onChange(of: filter.isActive) { _, _ in toggled = [] }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { deletion.flush() }
            }
            .onAppear {
                deletion.commit = { [context] expense in
                    let date = expense.date
                    context.delete(expense)
                    try? context.save()
                    DataChangeHandler.schedule(context: context, dates: [date])
                }
            }
            .onDisappear { deletion.flush() }
        }
    }

    private func monthHeader(_ group: ExpenseMonthGroup, expanded: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) {
                if toggled.contains(group.key) { toggled.remove(group.key) } else { toggled.insert(group.key) }
            }
        } label: {
            HStack(spacing: 8) {
                Text(group.title).font(.headline)
                Spacer()
                Text(Formatters.base(group.total)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.footnote.bold()).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(expanded ? 90 : 0))
            }
            .foregroundStyle(.primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .textCase(nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(group.title), total \(Formatters.base(group.total))")
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .accessibilityHint("Double tap to \(expanded ? "collapse" : "expand")")
        .accessibilityAddTraits(.isHeader)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let category = filter.category {
                    chip(category.rawValue) { filter.category = nil }
                }
                if let title = filter.dateChipTitle() {
                    chip(title) { filter.from = nil; filter.to = nil }
                }
                if filter.reviewOnly {
                    chip("Needs review") { filter.reviewOnly = false }
                }
                Button("Clear all") { filter.clearChips() }
                    .font(.subheadline)
            }
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        .listRowBackground(Color.clear)
    }

    private func chip(_ title: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack(spacing: 4) {
                Text(title)
                Image(systemName: "xmark").font(.caption2.bold())
            }
            .font(.subheadline)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) filter")
        .accessibilityHint("Double tap to remove")
    }

    @ViewBuilder
    private func emptyState(filtered: [Expense]) -> some View {
        if filtered.isEmpty {
            if expenses.isEmpty {
                ContentUnavailableView("No expenses yet", systemImage: "tray",
                    description: Text("Tap + to add one, or set up the Wallet automation in Settings."))
            } else if !filter.hasChips && !filter.search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentUnavailableView.search(text: filter.search)
            } else if filter.isActive {
                ContentUnavailableView("No results", systemImage: "line.3.horizontal.decrease.circle",
                    description: Text("No expenses match the current filters."))
            }
        }
    }
}

private struct ExpenseRow: View {
    let expense: Expense

    private var amountText: String {
        expense.amount < 0
            ? "+" + Formatters.currency(-expense.amount, code: expense.currency)
            : Formatters.currency(expense.amount, code: expense.currency)
    }

    private var dayText: String {
        expense.date.formatted(.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US")))
    }

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: expense.categoryValue)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.displayMerchant).font(.headline)
                Text(expense.categoryValue.rawValue).font(.subheadline).foregroundStyle(.secondary)
                Text(dayText).font(.caption).foregroundStyle(.secondary)
                if expense.needsReview {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.circle.fill")
                        Text("Needs review")
                    }
                        .font(.caption2.bold())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.orange.opacity(0.2), in: Capsule())
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 8)
            Text(amountText)
                .monospacedDigit()
                .foregroundStyle(expense.amount < 0 ? Color.green : Color.primary)
        }
        .accessibilityElement(children: .combine)
    }
}
