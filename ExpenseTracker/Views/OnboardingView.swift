import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var incomeText = ""
    @State private var rows: [OnboardingFixedRow] = [
        OnboardingFixedRow(), OnboardingFixedRow(),
    ]
    @State private var errorMessage: String?
    @FocusState private var focused: UUID?

    private var input: OnboardingInput? { Onboarding.parse(incomeText: incomeText, rows: rows) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "eurosign.circle.fill")
                            .font(.system(size: 44)).foregroundStyle(.tint)
                            .accessibilityHidden(true)
                        Text("Welcome to Expense Tracker").font(.largeTitle.bold())
                        Text("Set your monthly income and fixed expenses so your budget is ready from day one.")
                            .foregroundStyle(.secondary)
                        Label("You can change all of this later in Settings.", systemImage: "gearshape")
                            .font(.subheadline.bold())
                            .foregroundStyle(.tint)
                            .padding(.top, 4)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .padding(.vertical, 8)
                }
                Section("Monthly income") {
                    TextField("Amount (e.g. 2.000,00)", text: $incomeText)
                        .keyboardType(.numbersAndPunctuation)
                        .accessibilityLabel("Monthly income")
                }
                Section {
                    ForEach($rows) { $row in
                        HStack(spacing: 12) {
                            TextField("Name (e.g. Rent)", text: $row.name)
                                .focused($focused, equals: row.id)
                            TextField("Amount", text: $row.amountText)
                                .keyboardType(.numbersAndPunctuation)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 110)
                        }
                    }
                    .onDelete { rows.remove(atOffsets: $0) }
                    Button {
                        let row = OnboardingFixedRow()
                        rows.append(row)
                        focused = row.id
                    } label: {
                        Label("Add fixed expense", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("Fixed expenses")
                } footer: {
                    Text("Costs that repeat every month, like rent or phone. Swipe a row to remove it.")
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button { start() } label: {
                        Text("Get started").font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(input == nil)
                    Button("Skip") { Onboarding.skip(); dismiss() }
                        .controlSize(.large)
                }
                .padding(.horizontal).padding(.vertical, 12)
                .background(.bar)
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled()
    }

    private func start() {
        guard let input else { return }
        do {
            try Onboarding.save(input, context: context)
            DataChangeHandler.schedule(context: context)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
