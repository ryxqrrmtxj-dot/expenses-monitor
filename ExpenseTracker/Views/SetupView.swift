import SwiftUI
import SwiftData

struct SetupView: View {
    @Environment(\.modelContext) private var context
    @State private var alertMessage: String?

    private let steps = [
        "Open the Shortcuts app and go to the Automation tab.",
        "Tap + and choose Wallet.",
        "Choose all cards (and passes).",
        "Select Run Immediately and turn off Notify When Run, then tap Next.",
        "Tap New Blank Automation.",
        "Add the action Log Expense (Expense Tracker).",
        "Tap the Merchant parameter, select Shortcut Input, then change the property to Merchant.",
        "Amount: select Shortcut Input, then change the property to Amount.",
        "Card: select Shortcut Input, then change the property to Card or Pass.",
        "Tap Done.",
    ]

    var body: some View {
        Group {
            List {
                Section("Wallet automation (iOS 26)") {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        Text("\(index + 1). \(step)")
                    }
                }
                Section("Mobile data") {
                    Text("Open Settings > Mobile Service (Mobile Data) and make sure Wallet is switched ON.")
                }
                Section("Test") {
                    Button("Log test expense") { Task { await logTest() } }
                }
            }
            .navigationTitle("Setup")
            .alert("Test result", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    private func logTest() async {
        do {
            let outcome = try await ExpenseLogger(context: context)
                .log(merchant: "TEST REWE", amountText: "€12,34", date: Date(), card: nil, source: .test)
            switch outcome {
            case .logged: alertMessage = "Logged test expense."
            case .duplicate: alertMessage = "Ignored duplicate (same expense within 60 seconds)."
            }
        } catch {
            alertMessage = "Error: \(error.localizedDescription)"
        }
    }
}
