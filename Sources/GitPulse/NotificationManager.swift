import AppKit
import Foundation
import UserNotifications

struct AppNotification {
    let title: String
    let body: String
    let url: URL
    var threadId: String?
    let threadIdentifier: String
}

/// What macOS currently allows GitPulse to show.
enum NotificationAccess: Equatable {
    case allowed, quiet, bannersOff, denied, notDetermined, unavailable

    var title: String {
        switch self {
        case .allowed: return "Banners are allowed"
        case .quiet: return "Delivered quietly"
        case .bannersOff: return "Banners are turned off"
        case .denied: return "Notifications are off"
        case .notDetermined: return "Not set up yet"
        case .unavailable: return "Unavailable"
        }
    }

    var detail: String {
        switch self {
        case .allowed: return "macOS shows GitPulse's banners."
        case .quiet: return "They go to Notification Center without a banner."
        case .bannersOff: return "Alerts are set to None in System Settings."
        case .denied: return "Turn on Allow notifications for GitPulse in System Settings."
        case .notDetermined: return "macOS hasn't asked yet whether GitPulse may notify you."
        case .unavailable: return "Run the .app bundle; the bare binary can't post banners."
        }
    }
}

/// Wraps UNUserNotificationCenter. Does nothing when there is no bundle identifier
/// (e.g. running the bare binary via `swift run`), because UN* APIs crash there.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private var available: Bool { Bundle.main.bundleIdentifier != nil }

    /// Called on the main actor when a clicked notification carries a thread id.
    var onThreadClicked: (@MainActor (String) -> Void)?

    /// Must be called early (applicationDidFinishLaunching) so click-launches are handled.
    func configure() {
        guard available else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func post(_ n: AppNotification) {
        guard available else { return }
        let content = UNMutableNotificationContent()
        content.title = n.title
        content.body = n.body
        content.sound = .default
        content.threadIdentifier = n.threadIdentifier
        var info: [String: String] = ["url": n.url.absoluteString]
        if let t = n.threadId { info["threadId"] = t }
        content.userInfo = info
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req) { err in
            if let err { NSLog("GitPulse: posting notification failed: %@", err.localizedDescription) }
        }
    }

    /// Reads the current permission; `done` runs on the main queue.
    func checkAccess(_ done: @escaping (NotificationAccess) -> Void) {
        guard available else { done(.unavailable); return }
        UNUserNotificationCenter.current().getNotificationSettings { s in
            let access: NotificationAccess
            switch s.authorizationStatus {
            case .notDetermined: access = .notDetermined
            case .denied: access = .denied
            case .provisional: access = .quiet
            default: access = s.alertStyle == .none ? .bannersOff : .allowed
            }
            DispatchQueue.main.async { done(access) }
        }
    }

    /// Shows the macOS prompt (only possible while not determined), then reports the result.
    func requestAccess(_ done: @escaping (NotificationAccess) -> Void) {
        guard available else { done(.unavailable); return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] _, _ in
            self?.checkAccess(done)
        }
    }

    /// Opens GitPulse's page in System Settings → Notifications.
    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        let candidates = [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)",
            "x-apple.systempreferences:com.apple.preference.notifications",
        ]
        for c in candidates {
            if let url = URL(string: c), NSWorkspace.shared.open(url) { return }
        }
    }

    func authorizationSummary(_ done: @escaping (String) -> Void) {
        guard available else { done("unavailable (no bundle id)"); return }
        UNUserNotificationCenter.current().getNotificationSettings { s in
            let auth: String
            switch s.authorizationStatus {
            case .authorized: auth = "authorized"
            case .denied: auth = "denied"
            case .notDetermined: auth = "notDetermined"
            case .provisional: auth = "provisional"
            default: auth = "other(\(s.authorizationStatus.rawValue))"
            }
            let alert = s.alertStyle == .banner ? "banner" : s.alertStyle == .alert ? "alert" : "none"
            DispatchQueue.main.async { done("authorization=\(auth) alertStyle=\(alert)") }
        }
    }

    func postTest() {
        post(AppNotification(
            title: "GitPulse test",
            body: "Click to open github.com/notifications",
            url: URL(string: "https://github.com/notifications")!,
            threadId: nil,
            threadIdentifier: "gitpulse-test"))
    }

    // MARK: UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let urlString = info["url"] as? String
        let threadId = info["threadId"] as? String
        DispatchQueue.main.async { [weak self] in
            if let urlString, let url = URL(string: urlString) {
                NSWorkspace.shared.open(url)
            }
            if let threadId {
                MainActor.assumeIsolated { self?.onThreadClicked?(threadId) }
            }
        }
        completionHandler()
    }
}
