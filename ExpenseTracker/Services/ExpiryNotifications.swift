import Foundation
import UserNotifications

enum ExpiryNotifications {
    static let expiryID = "expiry"
    static let rebuildID = "rebuild-reminder"
    private static let buildStampKey = "lastBuildStamp"

    static func setUpOnLaunch() async {
        let center = UNUserNotificationCenter.current()
        #if DEBUG
        let skipPrompt = ProcessInfo.processInfo.arguments.contains("-skipNotificationPrompt")
        #else
        let skipPrompt = false
        #endif
        if !skipPrompt { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }

        switch ProvisioningProfile.current {
        case .expires(let date):
            await schedule(id: expiryID, at: date.addingTimeInterval(-24 * 3600),
                           body: "Expense Tracker expires tomorrow — reinstall from Xcode")
        case .unavailable:
            let stamp = currentBuildStamp()
            if UserDefaults.standard.string(forKey: buildStampKey) != stamp {
                UserDefaults.standard.set(stamp, forKey: buildStampKey)
                await schedule(id: rebuildID, at: Date().addingTimeInterval(6 * 24 * 3600),
                               body: "Expense Tracker was installed 6 days ago — reinstall from Xcode soon")
            }
        }
    }

    private static func currentBuildStamp() -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        var modified = 0.0
        if let url = Bundle.main.executableURL,
           let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let date = attrs[.modificationDate] as? Date {
            modified = date.timeIntervalSince1970
        }
        return "\(version)-\(modified)"
    }

    private static func schedule(id: String, at date: Date, body: String) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Expense Tracker"
        content.body = body
        content.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func authorizationStatus() async -> String {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: return "Not yet requested"
        case .denied: return "Denied"
        case .authorized: return "Allowed"
        case .provisional: return "Provisional"
        case .ephemeral: return "Ephemeral"
        @unknown default: return "Unknown"
        }
    }
}
