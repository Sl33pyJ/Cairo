import AppKit
import UserNotifications

final class ReleaseNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReleaseNotifications()
    private let center = UNUserNotificationCenter.current()
    var openSeries: ((UUID) -> Void)?

    func configure() {
        center.delegate = self
        let view = UNNotificationAction(identifier: "VIEW_RELEASES", title: "View releases", options: [.foreground])
        let dismiss = UNNotificationAction(identifier: "DISMISS_RELEASE", title: "Not now", options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: "NEW_EPISODE", actions: [view, dismiss], intentIdentifiers: [])])
    }
    func authorize() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }
    func send(series: Series) async throws {
        let content = UNMutableNotificationContent()
        content.title = "New episode available"
        content.body = "\(series.title) · Episode \(series.nextEpisode)"
        content.sound = .default
        content.categoryIdentifier = "NEW_EPISODE"
        content.userInfo = ["seriesID": series.id.uuidString]
        try await center.add(UNNotificationRequest(identifier: "\(series.id)-\(series.nextEpisode)", content: content, trigger: nil))
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == "VIEW_RELEASES" || response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let value = response.notification.request.content.userInfo["seriesID"] as? String,
              let id = UUID(uuidString: value) else { return }
        await MainActor.run {
            NSApplication.shared.activate(ignoringOtherApps: true)
            self.openSeries?(id)
        }
    }
}
