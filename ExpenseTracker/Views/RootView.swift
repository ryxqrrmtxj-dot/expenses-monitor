import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    private let lock = AppLock.shared
    @State private var tab: Int = {
        #if DEBUG
        switch DemoData.initialTab {
        case "expenses": return 1
        case "settings": return 2
        default: return 0
        }
        #else
        return 0
        #endif
    }()

    @State private var showOnboarding: Bool = {
        #if DEBUG
        if DemoData.forceOnboarding { return true }
        #endif
        return !AppDefaults.standard.onboardingCompleted
    }()

    var body: some View {
        TabView(selection: $tab) {
            MonthView()
                .tabItem { Label("Month", systemImage: "calendar") }
                .tag(0)
            ExpensesView()
                .tabItem { Label("Expenses", systemImage: "list.bullet") }
                .tag(1)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gear") }
                .tag(2)
        }
        .fullScreenCover(isPresented: $showOnboarding) { OnboardingView() }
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
