import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    private let lock = AppLock.shared

    var body: some View {
        TabView {
            MonthView()
                .tabItem { Label("Month", systemImage: "calendar") }
            ExpensesView()
                .tabItem { Label("Expenses", systemImage: "list.bullet") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gear") }
        }
        .overlay {
            if lock.isLocked { LockView(lock: lock) }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .background { lock.lockIfNeeded() }
            if phase == .active {
                DataChangeHandler.schedule(context: context)
                if lock.isLocked { Task { await lock.unlock() } }
            }
        }
    }
}

private struct LockView: View {
    let lock: AppLock

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.system(size: 48))
                Text("Expense Tracker is locked")
                Button("Unlock") { Task { await lock.unlock() } }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
