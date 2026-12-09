#if canImport(SwiftUI)
import UIKit
import UserNotifications

/// Avisos locales de las descargas: número en el icono de la app y notificación al terminar.
/// No necesita servidor ni cuenta de pago; solo el permiso de notificaciones.
@MainActor
final class DownloadNotifier {
    static let shared = DownloadNotifier()

    private let center = UNUserNotificationCenter.current()

    /// Pide permiso la primera vez que se descarga algo (iOS solo pregunta una vez).
    func requestAuthorizationIfNeeded() {
        Task {
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .notDetermined else { return }
            _ = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        }
    }

    /// Número rojo en el icono: capítulos que faltan por descargar.
    func setBadge(_ count: Int) {
        Task {
            try? await center.setBadgeCount(max(0, count))
        }
    }

    /// Termina la tanda: quita el número del icono y, si la app no está en pantalla,
    /// avisa con una notificación.
    func batchFinished(summary: String?) {
        setBadge(0)
        guard let summary, UIApplication.shared.applicationState != .active else { return }

        let content = UNMutableNotificationContent()
        content.title = "Descargas terminadas"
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
