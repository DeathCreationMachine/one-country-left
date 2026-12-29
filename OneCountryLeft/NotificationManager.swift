import Foundation
import UserNotifications

enum NotificationManager {
    private static let identifier = "ocl.dailyReveal"

    /// Clear the icon badge whenever the app becomes active.
    static func clearBadge() {
        UNUserNotificationCenter.current().setBadgeCount(0)
    }

    /// Permission is only requested when the user taps the bell.
    static func setEnabled(_ enabled: Bool, completion: @escaping (Bool) -> Void) {
        let center = UNUserNotificationCenter.current()
        if !enabled {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            completion(false)
            return
        }
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                if granted { schedule(center: center) }
                completion(granted)
            }
        }
    }

    /// If the daily alert is already scheduled, re-schedule it so its
    /// text follows a language change. No-op when alerts are off.
    static func refreshLanguage() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            guard requests.contains(where: { $0.identifier == identifier }) else { return }
            schedule(center: center)
        }
    }

    private static func schedule(center: UNUserNotificationCenter) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let content = UNMutableNotificationContent()
        content.title = L10n.t("notif.title")
        content.body = L10n.t("notif.body")
        content.sound = .default
        var components = DateComponents()
        components.hour = 0
        components.minute = 0
        components.timeZone = TimeZone(secondsFromGMT: 0)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }
}
