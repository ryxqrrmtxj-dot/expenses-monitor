import Foundation
import SwiftData

struct BackupDecimal: Codable, Equatable {
    var value: Decimal

    init(_ value: Decimal) { self.value = value }

    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let d = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
            throw BackupError.invalid("Invalid number \"\(text)\".")
        }
        value = d
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode("\(value)")
    }
}

enum BackupError: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        switch self { case .invalid(let m): return "Invalid backup: \(m)" }
    }
}

struct BackupFile: Codable, Equatable {
    struct ExpenseRecord: Codable, Equatable {
        var id: UUID
        var date: Date
        var merchant: String
        var merchantNormalized: String
        var amount: BackupDecimal
        var currency: String
        var card: String?
        var category: String
        var categorySource: String
        var needsReview: Bool
        var rawInput: String
        var createdAt: Date
        var isFixed: Bool
        var originalAmount: BackupDecimal?
        var originalCurrency: String?
    }
    struct LearnedRecord: Codable, Equatable {
        var merchantKey: String
        var category: String
        var updatedAt: Date
    }
    struct MonthRecord: Codable, Equatable {
        var monthKey: String
        var income: BackupDecimal
        var budgetGroceries: BackupDecimal
        var budgetLeisure: BackupDecimal
        var budgetHousehold: BackupDecimal
        var fixedGenerated: Bool
    }
    struct IncomeRecord: Codable, Equatable {
        var id: UUID
        var date: Date
        var source: String
        var note: String
        var amount: BackupDecimal
    }
    struct FixedRecord: Codable, Equatable {
        var id: UUID
        var name: String
        var amount: BackupDecimal
        var order: Int
    }
    struct DefaultsRecord: Codable, Equatable {
        var income: BackupDecimal
        var budgetGroceries: BackupDecimal
        var budgetLeisure: BackupDecimal
        var budgetHousehold: BackupDecimal
        var firstUseMonth: String?
        var fixedSeeded: Bool
        var notifyEachExpense: Bool
        var budgetAlerts: Bool
        var monthlyReminder: Bool
        var requireFaceID: Bool
        var baseCurrency: String?
        var warningThreshold: BackupDecimal?
    }

    var formatVersion: Int
    var exportedAt: Date
    var expenses: [ExpenseRecord]
    var learnedMappings: [LearnedRecord]
    var monthSettings: [MonthRecord]
    var incomeEntries: [IncomeRecord]
    var fixedCostItems: [FixedRecord]
    var defaults: DefaultsRecord
}

enum BackupService {
    static let currentVersion = 1

    // MARK: Pure encode / decode

    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let plain = ISO8601DateFormatter()

    static func encode(_ file: BackupFile) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .custom { date, enc in
            var c = enc.singleValueContainer()
            try c.encode(fractional.string(from: date))
        }
        return try e.encode(file)
    }

    /// Decodes and validates completely; throws before anything could be changed.
    static func decode(_ data: Data) throws -> BackupFile {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let text = try dec.singleValueContainer().decode(String.self)
            guard let date = fractional.date(from: text) ?? plain.date(from: text) else {
                throw BackupError.invalid("Invalid date \"\(text)\".")
            }
            return date
        }
        let file: BackupFile
        do { file = try d.decode(BackupFile.self, from: data) }
        catch let e as BackupError { throw e }
        catch { throw BackupError.invalid("The file is not a valid backup (\(error.localizedDescription)).") }
        try validate(file)
        return file
    }

    static func validate(_ file: BackupFile) throws {
        guard file.formatVersion == currentVersion else {
            throw BackupError.invalid("Unsupported format version \(file.formatVersion).")
        }
        let categories = Set(Category.allCases.map(\.rawValue))
        let sources = Set(CategorySource.allCases.map(\.rawValue))
        for e in file.expenses {
            guard categories.contains(e.category) else { throw BackupError.invalid("Unknown category \"\(e.category)\".") }
            guard sources.contains(e.categorySource) else { throw BackupError.invalid("Unknown category source \"\(e.categorySource)\".") }
        }
        for l in file.learnedMappings where !categories.contains(l.category) {
            throw BackupError.invalid("Unknown category \"\(l.category)\" in learned mappings.")
        }
        guard Set(file.learnedMappings.map(\.merchantKey)).count == file.learnedMappings.count else {
            throw BackupError.invalid("Duplicate learned mappings.")
        }
        let keyPattern = "^[0-9]{4}-(0[1-9]|1[0-2])$"
        for m in file.monthSettings where m.monthKey.range(of: keyPattern, options: .regularExpression) == nil {
            throw BackupError.invalid("Invalid month key \"\(m.monthKey)\".")
        }
        guard Set(file.monthSettings.map(\.monthKey)).count == file.monthSettings.count else {
            throw BackupError.invalid("Duplicate months.")
        }
        if let f = file.defaults.firstUseMonth, f.range(of: keyPattern, options: .regularExpression) == nil {
            throw BackupError.invalid("Invalid first-use month.")
        }
    }

    // MARK: SwiftData

    @MainActor
    static func snapshot(context: ModelContext, defaults: AppDefaults = .standard, store: UserDefaults = .standard, now: Date = Date()) throws -> BackupFile {
        func flag(_ key: String) -> Bool { store.object(forKey: key) as? Bool ?? true }
        return BackupFile(
            formatVersion: currentVersion,
            exportedAt: now,
            expenses: try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)])).map {
                .init(id: $0.id, date: $0.date, merchant: $0.merchant, merchantNormalized: $0.merchantNormalized,
                      amount: BackupDecimal($0.amount), currency: $0.currency, card: $0.card, category: $0.category,
                      categorySource: $0.categorySource, needsReview: $0.needsReview, rawInput: $0.rawInput,
                      createdAt: $0.createdAt, isFixed: $0.isFixed,
                      originalAmount: $0.originalAmount.map(BackupDecimal.init), originalCurrency: $0.originalCurrency)
            },
            learnedMappings: try context.fetch(FetchDescriptor<LearnedMapping>(sortBy: [SortDescriptor(\.merchantKey)])).map {
                .init(merchantKey: $0.merchantKey, category: $0.category, updatedAt: $0.updatedAt)
            },
            monthSettings: try context.fetch(FetchDescriptor<MonthSettings>(sortBy: [SortDescriptor(\.monthKey)])).map {
                .init(monthKey: $0.monthKey, income: BackupDecimal($0.income), budgetGroceries: BackupDecimal($0.budgetGroceries),
                      budgetLeisure: BackupDecimal($0.budgetLeisure), budgetHousehold: BackupDecimal($0.budgetHousehold),
                      fixedGenerated: $0.fixedGenerated)
            },
            incomeEntries: try context.fetch(FetchDescriptor<IncomeEntry>(sortBy: [SortDescriptor(\.date)])).map {
                .init(id: $0.id, date: $0.date, source: $0.source, note: $0.note, amount: BackupDecimal($0.amount))
            },
            fixedCostItems: try context.fetch(FetchDescriptor<FixedCostItem>(sortBy: [SortDescriptor(\.order)])).map {
                .init(id: $0.id, name: $0.name, amount: BackupDecimal($0.amount), order: $0.order)
            },
            defaults: .init(
                income: BackupDecimal(defaults.income), budgetGroceries: BackupDecimal(defaults.budgetGroceries),
                budgetLeisure: BackupDecimal(defaults.budgetLeisure), budgetHousehold: BackupDecimal(defaults.budgetHousehold),
                firstUseMonth: defaults.firstUseMonth, fixedSeeded: defaults.fixedSeeded,
                notifyEachExpense: flag(NotificationSettingsKey.notifyEachExpense),
                budgetAlerts: flag(NotificationSettingsKey.budgetAlerts),
                monthlyReminder: flag(NotificationSettingsKey.monthlyReminder),
                requireFaceID: store.bool(forKey: AppLock.defaultsKey),
                baseCurrency: defaults.baseCurrency, warningThreshold: BackupDecimal(defaults.warningThreshold))
        )
    }

    /// Writes `Backups/Expenses-Backup-yyyy-MM-dd-HHmm.json` below `directory` (default: Documents).
    @MainActor
    static func writeBackup(context: ModelContext, directory: URL? = nil, defaults: AppDefaults = .standard,
                            store: UserDefaults = .standard, now: Date = Date()) throws -> URL {
        let data = try encode(try snapshot(context: context, defaults: defaults, store: store, now: now))
        let dir = (directory ?? ExportService.documentsURL).appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmm"
        let url = dir.appendingPathComponent("Expenses-Backup-\(f.string(from: now)).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Replaces all data with the (already validated) backup. Rolls back on failure.
    @MainActor
    static func restore(_ file: BackupFile, into context: ModelContext, defaults: AppDefaults = .standard, store: UserDefaults = .standard) throws {
        try validate(file)
        do {
            try context.delete(model: Expense.self)
            try context.delete(model: LearnedMapping.self)
            try context.delete(model: MonthSettings.self)
            try context.delete(model: IncomeEntry.self)
            try context.delete(model: FixedCostItem.self)
            for e in file.expenses {
                context.insert(Expense(
                    id: e.id, date: e.date, merchant: e.merchant, merchantNormalized: e.merchantNormalized,
                    amount: e.amount.value, currency: e.currency, card: e.card, category: e.category,
                    categorySource: e.categorySource, needsReview: e.needsReview, rawInput: e.rawInput,
                    createdAt: e.createdAt, isFixed: e.isFixed, originalAmount: e.originalAmount?.value,
                    originalCurrency: e.originalCurrency))
            }
            for l in file.learnedMappings {
                context.insert(LearnedMapping(merchantKey: l.merchantKey, category: l.category, updatedAt: l.updatedAt))
            }
            for m in file.monthSettings {
                context.insert(MonthSettings(monthKey: m.monthKey, income: m.income.value, budgetGroceries: m.budgetGroceries.value,
                                             budgetLeisure: m.budgetLeisure.value, budgetHousehold: m.budgetHousehold.value,
                                             fixedGenerated: m.fixedGenerated))
            }
            for i in file.incomeEntries {
                context.insert(IncomeEntry(id: i.id, date: i.date, source: i.source, note: i.note, amount: i.amount.value))
            }
            for f in file.fixedCostItems {
                context.insert(FixedCostItem(id: f.id, name: f.name, amount: f.amount.value, order: f.order))
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        let d = file.defaults
        defaults.income = d.income.value
        defaults.budgetGroceries = d.budgetGroceries.value
        defaults.budgetLeisure = d.budgetLeisure.value
        defaults.budgetHousehold = d.budgetHousehold.value
        defaults.firstUseMonth = d.firstUseMonth
        defaults.fixedSeeded = d.fixedSeeded
        if let currency = d.baseCurrency { defaults.baseCurrency = currency }
        if let threshold = d.warningThreshold { defaults.warningThreshold = threshold.value }
        store.set(d.notifyEachExpense, forKey: NotificationSettingsKey.notifyEachExpense)
        store.set(d.budgetAlerts, forKey: NotificationSettingsKey.budgetAlerts)
        store.set(d.monthlyReminder, forKey: NotificationSettingsKey.monthlyReminder)
        store.set(d.requireFaceID, forKey: AppLock.defaultsKey)
    }
}
