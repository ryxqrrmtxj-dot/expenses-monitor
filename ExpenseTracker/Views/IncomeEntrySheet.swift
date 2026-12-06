import SwiftUI
import SwiftData

struct IncomeEntrySheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var source = ""
    @State private var note = ""
    @State private var amountText = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Date", selection: $date, displayedComponents: .date)
                TextField("Source", text: $source)
                TextField("Note", text: $note)
                TextField("Amount (e.g. 50,00)", text: $amountText)
                    .keyboardType(.numbersAndPunctuation)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("Add income")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
        }
    }

    private func save() {
        do {
            let amount = try AmountParser.parse(amountText).value
            context.insert(IncomeEntry(date: date, source: source, note: note, amount: amount))
            try context.save()
            DataChangeHandler.schedule(context: context)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
