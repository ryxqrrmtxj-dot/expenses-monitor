import SwiftUI

struct ExpenseFilterSheet: View {
    @Binding var filter: ExpenseFilter
    @Environment(\.dismiss) private var dismiss

    private var fromEnabled: Binding<Bool> {
        Binding(get: { filter.from != nil }, set: { filter.from = $0 ? (filter.from ?? Date()) : nil })
    }
    private var toEnabled: Binding<Bool> {
        Binding(get: { filter.to != nil }, set: { filter.to = $0 ? (filter.to ?? Date()) : nil })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Category") {
                    Picker("Category", selection: $filter.category) {
                        Text("All categories").tag(Category?.none)
                        ForEach(Category.allCases, id: \.self) { category in
                            Label(category.rawValue, systemImage: category.symbol).tag(Category?.some(category))
                        }
                    }
                }
                Section("Date range") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(DateRangePreset.allCases, id: \.self) { preset in
                                Button(preset.title) {
                                    let range = preset.range()
                                    filter.from = range.from
                                    filter.to = range.to
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    Toggle("From", isOn: fromEnabled)
                    if let from = filter.from {
                        DatePicker("From date", selection: Binding(get: { from }, set: { filter.from = $0 }),
                                   displayedComponents: .date)
                    }
                    Toggle("To", isOn: toEnabled)
                    if let to = filter.to {
                        DatePicker("To date", selection: Binding(get: { to }, set: { filter.to = $0 }),
                                   displayedComponents: .date)
                    }
                }
                Section {
                    Toggle("Needs review only", isOn: $filter.reviewOnly)
                }
                if filter.hasChips {
                    Section {
                        Button("Clear all", role: .destructive) { filter.clearChips() }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
