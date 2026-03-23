import Foundation
import UserNotifications

/// Manages local notifications for processing events.
enum NotificationService {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func notifyProcessingComplete(fileName: String, outputCount: Int) {
        let content = UNMutableNotificationContent()
        content.title = "Processing Complete"
        content.body = "\(fileName) — \(outputCount) output\(outputCount == 1 ? "" : "s") generated"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "processing-complete-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    static func notifyProcessingError(fileName: String, error: String) {
        let content = UNMutableNotificationContent()
        content.title = "Processing Error"
        content.body = "\(fileName): \(error)"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "processing-error-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
