import Foundation
import LocalAuthentication
import Observation

@MainActor
@Observable
final class AppLock {
    static let shared = AppLock()
    static let defaultsKey = "requireFaceID"

    private(set) var enabled: Bool
    private(set) var isLocked: Bool
    private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        let on = store.bool(forKey: Self.defaultsKey)
        enabled = on
        isLocked = on
    }

    func reloadFromDefaults() {
        enabled = store.bool(forKey: Self.defaultsKey)
        if !enabled { isLocked = false }
    }

    func lockIfNeeded() {
        if enabled { isLocked = true }
    }

    /// Turning ON requires a successful authentication first.
    func setEnabled(_ on: Bool) async {
        if on {
            guard await authenticate() else { return }
        }
        store.set(on, forKey: Self.defaultsKey)
        enabled = on
        if !on { isLocked = false }
    }

    func unlock() async {
        if await authenticate() { isLocked = false }
    }

    private func authenticate() async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock your expense data.")) ?? false
    }
}
