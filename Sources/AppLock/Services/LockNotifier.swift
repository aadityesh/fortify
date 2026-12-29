import AppKit
import UserNotifications

/// The "‹App› locked" notification after the lock shortcut.
///
/// Permission is asked while Fortify's own window is in front (the app list,
/// after onboarding), not when the shortcut is pressed: by then Fortify is a
/// background app that has just put the locked app away, and macOS refused that
/// request with an error instead of showing its prompt. Pressing the shortcut
/// still asks if it never was asked; denied stays silent.
@MainActor
final class LockNotifier: NSObject, UNUserNotificationCenterDelegate {
    private static let identifier = "lock-shortcut"
    private static var center: UNUserNotificationCenter { .current() }
    /// Asked (or found decided) in this run: never ask twice per launch.
    private static var askedThisLaunch = false
    /// "Not allowed" is logged once per launch, not on every press.
    private static var deniedLogged = false

    override init() {
        super.init()
        Self.center.delegate = self
    }

    /// Asks for permission if the user has never been asked. Call while
    /// Fortify is the active app so the prompt appears in context.
    static func askIfUndecided() {
        guard !askedThisLaunch else { return }
        askedThisLaunch = true
        Task { _ = await authorize() }
    }

    func appLocked(_ app: NSRunningApplication) {
        let name = app.localizedName ?? "The app"
        Task {
            guard await Self.authorize() else {
                if !Self.deniedLogged {
                    Self.deniedLogged = true
                    lockLog.notice("Lock shortcut notification not shown: notifications aren't allowed")
                }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "\(name) locked"
            content.body = "Opening it again asks for your PIN."
            // One identifier: a newer lock replaces the last banner instead of stacking.
            do {
                try await Self.center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
            } catch {
                lockLog.error("Lock shortcut notification failed: \(Self.describe(error), privacy: .public)")
                return
            }
            // A confirmation, not something to keep: clear it from Notification Center.
            try? await Task.sleep(for: .seconds(8))
            Self.center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
        }
    }

    /// Whether notifications may be shown, asking first if the user never decided.
    private static func authorize() async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            break
        @unknown default:
            break
        }
        do {
            let granted = try await center.requestAuthorization(options: [.alert])
            lockLog.notice("Notification permission \(granted ? "granted" : "declined", privacy: .public)")
            return granted
        } catch {
            // The error used to be swallowed; keep it so a refusal can be diagnosed.
            lockLog.error("Notification permission request failed: \(describe(error), privacy: .public)")
            return false
        }
    }

    private static func describe(_ error: Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code): \(ns.localizedDescription)"
    }

    /// Shown as a banner even when Fortify is the active app.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner]
    }
}
