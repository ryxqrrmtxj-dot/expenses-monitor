import Foundation

struct CategoryLeft: Codable, Equatable {
    var name: String
    var left: Decimal
    var budget: Decimal
}

/// Data handed from the app to the widget. Deliberately free of SwiftData types.
struct WidgetSnapshot: Codable, Equatable {
    var monthKey: String
    var monthTitle: String
    var moneyLeft: Decimal
    var top: [CategoryLeft]
    var updatedAt: Date
    var currencyCode: String = "EUR"

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}

extension WidgetSnapshot {
    /// Snapshots written before `currencyCode` existed decode with "EUR".
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        monthKey = try c.decode(String.self, forKey: .monthKey)
        monthTitle = try c.decode(String.self, forKey: .monthTitle)
        moneyLeft = try c.decode(Decimal.self, forKey: .moneyLeft)
        top = try c.decode([CategoryLeft].self, forKey: .top)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        currencyCode = try c.decodeIfPresent(String.self, forKey: .currencyCode) ?? "EUR"
    }
}

/// JSON file in the shared App Group container. No-op / nil if the container is unavailable.
struct AppGroupSnapshotStore {
    static let fileName = "widget-snapshot.json"
    static let shared = AppGroupSnapshotStore(directory: FileManager.default
        .containerURL(forSecurityApplicationGroupIdentifier: "group.com.aminabbes.expensetracker"))
    let directory: URL?

    private var fileURL: URL? { directory?.appendingPathComponent(Self.fileName) }

    func load() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? WidgetSnapshot.decoder().decode(WidgetSnapshot.self, from: data)
    }

    func save(_ snapshot: WidgetSnapshot) {
        guard let url = fileURL, let data = try? WidgetSnapshot.encoder().encode(snapshot) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
