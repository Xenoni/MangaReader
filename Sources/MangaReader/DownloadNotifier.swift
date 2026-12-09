#if canImport(SwiftUI)
import UIKit
import UserNotifications
import MangaCore

/// Local download alerts: the number on the app icon, and a notification when done.
/// Needs no server or paid account; only the notifications permission.
@MainActor
final class DownloadNotifier {
    static let shared = DownloadNotifier()

    private let center = UNUserNotificationCenter.current()

    /// Asks for permission the first time something downloads (iOS only asks once).
    func requestAuthorizationIfNeeded() {
        Task {
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .notDetermined else { return }
            _ = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        }
    }

    /// Red number on the icon: chapters left to download.
    func setBadge(_ count: Int) {
        Task {
            try? await center.setBadgeCount(max(0, count))
        }
    }

    /// Ends the batch: clears the icon number and, if the app isn't on screen,
    /// posts a notification.
    func batchFinished(summary: String?) {
        setBadge(0)
        guard let summary, UIApplication.shared.applicationState != .active else { return }

        let content = UNMutableNotificationContent()
        content.title = L("Downloads finished")
        content.body = summary
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "downloads-finished",
            content: content,
            trigger: nil
        )
        Task {
            try? await center.add(request)
        }
    }
}
#endif
