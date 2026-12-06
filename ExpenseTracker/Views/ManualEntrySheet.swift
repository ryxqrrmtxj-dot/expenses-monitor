import SwiftUI
import SwiftData

struct ManualEntrySheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var description = ""
    @State private var amountText = ""
    @State private var category: Category = .uncategorized
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Date", selection: $date, displayedComponents: .date)
                TextField("Description", text: $description)
                TextField("Amount (e.g. 12,34)", text: $amountText)
                    .keyboardType(.numbersAndPunctuation)
                Picker("Category", selection: $category) {
                    ForEach(Category.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("Manual entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
        }
    }

    private func save() {
        do {
            try ExpenseLogger(context: context).addManual(date: date, description: description, amountText: amountText, category: category)
            DataChangeHandler.schedule(context: context, dates: [date])
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
