import SwiftUI
import SwiftData

@main
struct ExpenseTrackerApp: App {
    init() {
        Onboarding.resolveAtLaunch(context: Persistence.container.mainContext)
        AppDefaults.standard.migrateLegacyDefaultsIfNeeded()
        #if DEBUG
        if DemoData.isRequested { DemoData.seed(into: Persistence.container.mainContext) }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .task {
                    #if DEBUG
                    if DemoData.isRequested { return }
                    #endif
                    await ExpiryNotifications.setUpOnLaunch()
                    await NotificationService.standard.refreshMonthlyReminder()
                }
        }
        .modelContainer(Persistence.container)
    }
}
