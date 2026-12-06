import Foundation
import Security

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

enum SharedConfig {
    static let appGroupID = "group.com.aminabbes.expensetracker"
    static let keychainService = "ExpenseTrackerWidget"
}

protocol SnapshotStore {
    func load() -> WidgetSnapshot?
    func save(_ snapshot: WidgetSnapshot)
}

/// JSON file in the shared App Group container. No-op / nil if the container is unavailable.
struct AppGroupSnapshotStore: SnapshotStore {
    static let fileName = "widget-snapshot.json"
    let directory: URL?

    init(groupID: String) {
        directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    init(directory: URL?) {
        self.directory = directory
    }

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

/// Alternative backend (shared keychain access group). Not wired by default.
struct KeychainSnapshotStore: SnapshotStore {
    let accessGroup: String?
    var service = SharedConfig.keychainService
    private let account = "snapshot"

    init(accessGroup: String?) {
        self.accessGroup = accessGroup
    }

    private func baseQuery() -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let accessGroup { q[kSecAttrAccessGroup as String] = accessGroup }
        return q
    }

    func load() -> WidgetSnapshot? {
        var q = baseQuery()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? WidgetSnapshot.decoder().decode(WidgetSnapshot.self, from: data)
    }

    func save(_ snapshot: WidgetSnapshot) {
        guard let data = try? WidgetSnapshot.encoder().encode(snapshot) else { return }
        let update = [kSecValueData as String: data]
        if SecItemUpdate(baseQuery() as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = baseQuery()
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}

enum SnapshotStores {
    /// The single choice point for the storage backend.
    static var current: SnapshotStore { AppGroupSnapshotStore(groupID: SharedConfig.appGroupID) }
}
