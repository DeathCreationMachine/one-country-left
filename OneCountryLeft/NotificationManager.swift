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

    private static func schedule(center: UNUserNotificationCenter) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let content = UNMutableNotificationContent()
        content.title = "Tonight's country is out"
        content.body = "The daily reveal just landed. See who got voted out — and make today's picks."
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
