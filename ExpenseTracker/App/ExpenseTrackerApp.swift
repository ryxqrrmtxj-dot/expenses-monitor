import SwiftUI
import SwiftData

@main
struct ExpenseTrackerApp: App {
    init() {
        AppDefaults.standard.migrateLegacyDefaultsIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .task {
                    await ExpiryNotifications.setUpOnLaunch()
                    await NotificationService.standard.refreshMonthlyReminder()
                }
        }
        .modelContainer(Persistence.container)
    }
}
