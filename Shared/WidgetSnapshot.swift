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
