import SwiftUI
import SwiftData

struct ExpenseDetailView: View {
    @Environment(\.modelContext) private var context
    @Bindable var expense: Expense
    @State private var pendingCategory: Category?
    @State private var similar: [Expense] = []
    @State private var showAlert = false
    @State private var eurText = ""
    @State private var amountText = ""
    @State private var errorMessage: String?

    private var categoryBinding: Binding<Category> {
        Binding(
            get: { Category(rawValue: expense.category) ?? .uncategorized },
            set: { newValue in
                guard newValue.rawValue != expense.category else { return }
                try? CategoryAssignment.setManually(newValue, for: expense, in: context)
                similar = (try? CategoryAssignment.similarExpenses(to: expense, category: newValue, in: context)) ?? []
                budgetCheck([expense.date])
                pendingCategory = newValue
                showAlert = !similar.isEmpty
            }
        )
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Merchant", value: expense.displayMerchant)
                LabeledContent("Normalized", value: expense.merchantNormalized)
                LabeledContent("Amount", value: Formatters.currency(expense.amount, code: expense.currency))
                LabeledContent("Currency", value: expense.currency)
                if let orig = expense.originalAmount, let cur = expense.originalCurrency {
                    LabeledContent("Original", value: "\(Formatters.plain(orig)) \(cur)")
                }
                if expense.isManualEntry {
                    DatePicker("Date", selection: $expense.date, displayedComponents: .date)
                    HStack {
                        TextField("Amount", text: $amountText).keyboardType(.numbersAndPunctuation)
                        Button("Set amount") { setAmount() }.buttonStyle(.borderless)
                    }
                } else {
                    LabeledContent("Date", value: Formatters.date.string(from: expense.date))
                }
            }
            if expense.currency != AppDefaults.standard.baseCurrency {
                Section("Review") {
                    TextField("Amount in \(AppDefaults.standard.baseCurrency)", text: $eurText).keyboardType(.numbersAndPunctuation)
                    Button("Mark reviewed") { markReviewed() }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red) }
            }
            Section {
                Picker("Category", selection: categoryBinding) {
                    ForEach(Category.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Toggle("Needs review", isOn: $expense.needsReview)
            }
            Section("Details") {
                LabeledContent("Categorized by", value: expense.categorySource.capitalized)
                LabeledContent("Card", value: expense.card.flatMap { $0.isEmpty ? nil : $0 } ?? "-")
            }
            Section("Raw input") {
                Text(expense.rawInput).font(.caption).textSelection(.enabled)
            }
        }
        .navigationTitle("Expense")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { amountText = Formatters.plain(expense.amount) }
        .onChange(of: expense.date) { _, _ in
            try? context.save()
            budgetCheck([expense.date])
        }
        .alert(
            "Also change \(similar.count) earlier expenses from \(expense.displayMerchant) to \(pendingCategory?.rawValue ?? "")?",
            isPresented: $showAlert
        ) {
            Button("Change all") {
                if let c = pendingCategory {
                    try? CategoryAssignment.apply(c, to: similar, in: context)
                    budgetCheck(similar.map(\.date))
                }
                similar = []
            }
            Button("Only this one", role: .cancel) { similar = [] }
        }
    }

    private func budgetCheck(_ dates: [Date]) {
        DataChangeHandler.schedule(context: context, dates: dates)
    }

    private func setAmount() {
        do {
            let parsed = try AmountParser.parse(amountText)
            expense.amount = parsed.value
            expense.currency = parsed.currency
            try context.save()
            budgetCheck([expense.date])
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func markReviewed() {
        do {
            let eur = try AmountParser.parse(eurText).value
            if expense.originalAmount == nil { expense.originalAmount = expense.amount }
            if expense.originalCurrency == nil { expense.originalCurrency = expense.currency }
            expense.amount = eur
            expense.currency = AppDefaults.standard.baseCurrency
            expense.needsReview = false
            try context.save()
            budgetCheck([expense.date])
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
