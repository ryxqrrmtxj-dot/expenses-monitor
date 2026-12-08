import SwiftUI
import SwiftData

/// Reusable in-stack drill-down view for Dashboard & Analysis taps (budgets, review inbox, category slices, merchants, days).
struct FilteredExpensesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @State private var deletion = PendingDeletion<Expense>()

    let title: String
    var subtitle: String? = nil
    let filter: ExpenseFilter

    private var baseCurrency: String { AppDefaults.standard.baseCurrency }

    var body: some View {
        let hiddenID = deletion.hiddenID
        let filtered = filter.apply(to: expenses).filter { $0.id != hiddenID }
        let countedTotal = filtered
            .filter { $0.currency == baseCurrency }
            .reduce(Decimal(0)) { $0 + $1.amount }

        List {
            if !filtered.isEmpty {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(filtered.count) \(filtered.count == 1 ? "expense" : "expenses")")
                                .font(.subheadline.weight(.semibold))
                            if let subtitle, !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(Formatters.base(countedTotal))
                            .font(.title3.bold())
                            .monospacedDigit()
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    ForEach(filtered) { expense in
                        NavigationLink {
                            ExpenseDetailView(expense: expense)
                        } label: {
                            ExpenseRow(expense: expense)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { deletion.delete(filtered[index]) }
                    }
                }
            }
        }
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView(
                    "No expenses",
                    systemImage: "tray",
                    description: Text("No expenses match this selection.")
                )
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if deletion.toastVisible {
                UndoToast(message: "Expense deleted") { withAnimation { deletion.undo() } }
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: deletion.fadeDuration), value: deletion.toastVisible)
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
