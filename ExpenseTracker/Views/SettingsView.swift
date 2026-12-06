import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FixedCostItem.order) private var items: [FixedCostItem]
    @State private var notificationStatus = "…"
    @State private var denied = false
    @State private var exportTick = 0
    private let lock = AppLock.shared
    @AppStorage(NotificationSettingsKey.notifyEachExpense) private var notifyEach = true
    @AppStorage(NotificationSettingsKey.budgetAlerts) private var budgetAlerts = true
    @AppStorage(NotificationSettingsKey.monthlyReminder) private var monthlyReminder = true
    @State private var incomeText = ""
    @State private var groceriesText = ""
    @State private var leisureText = ""
    @State private var householdText = ""
    @State private var currencyText = ""
    @State private var thresholdText = ""
    @State private var editing: FixedCostItem?
    @State private var showAdd = false

    private let defaults = AppDefaults.standard
    private var service: MonthService { MonthService(context: context) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    field("Default income", $incomeText, \.income)
                    field("Groceries", $groceriesText, \.budgetGroceries)
                    field("Leisure & eating out", $leisureText, \.budgetLeisure)
                    field("Household & other", $householdText, \.budgetHousehold)
                } header: {
                    Text("Income and budgets")
                } footer: {
                    Text("Changes apply to the current and future months.")
                }

                Section {
                    HStack {
                        Text("Base currency")
                        TextField("ISO code", text: $currencyText)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .onChange(of: currencyText) { _, new in
                                let code = String(new.uppercased().filter { $0.isLetter }.prefix(3))
                                if code != new { currencyText = code }
                                guard Locale.commonISOCurrencyCodes.contains(code), code != defaults.baseCurrency else { return }
                                defaults.baseCurrency = code
                                DataChangeHandler.schedule(context: context)
                            }
                    }
                    HStack {
                        Text("Budget warning at")
                        TextField("80", text: $thresholdText)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                            .onChange(of: thresholdText) { _, new in
                                guard let percent = Int(new), (1...100).contains(percent) else { return }
                                let threshold = Decimal(percent) / 100
                                guard threshold != defaults.warningThreshold else { return }
                                defaults.warningThreshold = threshold
                                DataChangeHandler.schedule(context: context)
                            }
                        Text("%").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Currency and warnings")
                } footer: {
                    Text("Only expenses in the base currency count towards totals. Use a 3-letter ISO code, e.g. EUR or USD.")
                }

                Section {
                    ForEach(items) { item in
                        Button {
                            editing = item
                        } label: {
                            HStack {
                                Text(item.name).foregroundStyle(.primary)
                                Spacer()
                                Text(Formatters.base(item.amount)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete(perform: deleteItems)
                    .onMove(perform: moveItems)
                    Button("Add fixed cost") { showAdd = true }
                    LabeledContent("Total", value: Formatters.base(items.reduce(Decimal(0)) { $0 + $1.amount }))
                        .bold()
                } header: {
                    HStack {
                        Text("Fixed costs template")
                        Spacer()
                        EditButton().font(.caption)
                    }
                } footer: {
                    Text("Changes apply to the current and future months.")
                }

                Section("App expiry") {
                    switch ProvisioningProfile.current {
                    case .expires(let date):
                        let days = Calendar.current.dateComponents([.day], from: Date(), to: date).day ?? 0
                        Text("App expires in \(days) days")
                        Text(Formatters.date.string(from: date)).foregroundStyle(.secondary)
                    case .unavailable(let reason):
                        Text("Expiry date unavailable").foregroundStyle(.secondary)
                        Text(reason).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Security") {
                    Toggle("Require Face ID", isOn: Binding(
                        get: { lock.enabled },
                        set: { on in Task { await lock.setEnabled(on) } }))
                }
                Section("Apple Intelligence") {
                    LabeledContent("Apple Intelligence", value: AICategorizer.statusText)
                }
                BackupSection()
                Section("Excel export") {
                    if let err = UserDefaults.standard.string(forKey: ExportService.lastErrorKey) {
                        Text("Last export failed: \(err)").foregroundStyle(.red)
                    } else if let d = UserDefaults.standard.object(forKey: ExportService.lastDateKey) as? Date {
                        LabeledContent("Last updated", value: Formatters.dateTime.string(from: d))
                    } else {
                        Text("Not exported yet").foregroundStyle(.secondary)
                    }
                    Button("Export now") {
                        ExportService.export(context: context)
                        exportTick += 1
                    }
                    if FileManager.default.fileExists(atPath: ExportService.fileURL.path) {
                        ShareLink("Share Expenses.xlsx", item: ExportService.fileURL)
                    }
                }
                Section("Notifications") {
                    LabeledContent("Permission", value: notificationStatus)
                    Toggle("Notify after each expense", isOn: $notifyEach)
                    Toggle("Budget alerts", isOn: $budgetAlerts)
                    Toggle("Monthly reminder", isOn: $monthlyReminder)
                        .onChange(of: monthlyReminder) { _, _ in
                            Task { await NotificationService.standard.refreshMonthlyReminder() }
                        }
                    if denied {
                        Text("Notifications are turned off for this app. Enable them in the iOS Settings to receive alerts.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Open iOS Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                }
                Section {
                    NavigationLink("Setup") { SetupView() }
                    NavigationLink("Debug log") { DebugLogView() }
                }
            }
            .navigationTitle("Settings")
            .task {
                notificationStatus = await ExpiryNotifications.authorizationStatus()
                denied = notificationStatus == "Denied"
                incomeText = Formatters.plain(defaults.income)
                groceriesText = Formatters.plain(defaults.budgetGroceries)
                leisureText = Formatters.plain(defaults.budgetLeisure)
                householdText = Formatters.plain(defaults.budgetHousehold)
                currencyText = defaults.baseCurrency
                thresholdText = "\(NSDecimalNumber(decimal: defaults.warningThreshold * 100).intValue)"
                try? service.seedFixedItemsIfNeeded()
            }
            .sheet(isPresented: $showAdd) {
                FixedCostEditor(item: nil, nextOrder: (items.last?.order ?? -1) + 1) { templateChanged() }
            }
            .sheet(item: $editing) { item in
                FixedCostEditor(item: item, nextOrder: item.order) { templateChanged() }
            }
        }
    }

    private func field(_ title: String, _ text: Binding<String>, _ key: WritableKeyPath<AppDefaults, Decimal>) -> some View {
        HStack {
            Text(title)
            TextField("0,00", text: text)
                .multilineTextAlignment(.trailing)
                .keyboardType(.numbersAndPunctuation)
                .onChange(of: text.wrappedValue) { _, new in
                    // Only real edits: the initial fill in .task must not overwrite this month's custom values.
                    guard let v = try? AmountParser.parse(new).value, v != defaults[keyPath: key] else { return }
                    var d = defaults
                    d[keyPath: key] = v
                    try? service.applyDefaultsChange()
                    DataChangeHandler.schedule(context: context)
                }
            Text(defaults.baseCurrency).foregroundStyle(.secondary)
        }
    }

    private func templateChanged() {
        try? service.applyTemplateChange()
        DataChangeHandler.schedule(context: context)
    }

    private func deleteItems(_ offsets: IndexSet) {
        for i in offsets { context.delete(items[i]) }
        try? context.save()
        templateChanged()
    }

    private func moveItems(from source: IndexSet, to destination: Int) {
        var reordered = items
        reordered.move(fromOffsets: source, toOffset: destination)
        for (i, item) in reordered.enumerated() { item.order = i }
        try? context.save()
        templateChanged()
    }
}

private struct FixedCostEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let item: FixedCostItem?
    let nextOrder: Int
    let onSave: () -> Void
    @State private var name = ""
    @State private var amountText = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Amount (e.g. 410,00)", text: $amountText).keyboardType(.numbersAndPunctuation)
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle(item == nil ? "Add fixed cost" : "Edit fixed cost")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .onAppear {
                if let item { name = item.name; amountText = Formatters.plain(item.amount) }
            }
        }
    }

    private func save() {
        do {
            let amount = try AmountParser.parse(amountText).value
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { errorMessage = "Name is empty."; return }
            if let item {
                item.name = trimmed
                item.amount = amount
            } else {
                context.insert(FixedCostItem(name: trimmed, amount: amount, order: nextOrder))
            }
            try context.save()
            onSave()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
