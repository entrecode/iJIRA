import AppKit
import UserNotifications

/// Spiegelt neue Timeline-Einträge als lokale macOS-Notifications ins
/// Notification Center und behandelt deren Actions.
///
/// Delegate-Callbacks der UNUserNotificationCenter laufen nonisolated; alle
/// Zugriffe auf den (Main-Actor-)Store werden dafür auf den Main-Actor gehoben.
final class PushPresenter: NSObject, UNUserNotificationCenterDelegate {
    private let store: NotificationStore
    private let center = UNUserNotificationCenter.current()

    /// Öffnet das Menüleisten-Popover — Tap auf die Sammel-Notification
    /// („N neue Benachrichtigungen") landet dort statt im Nichts.
    @MainActor var openPopover: (() -> Void)?

    private static let categoryId = "JIRA_NOTIFICATION"
    private static let actionOpen = "OPEN_WEB"
    private static let actionRead = "MARK_READ"

    /// Ab wie vielen neuen Einträgen wir zu einer Sammel-Notification bündeln.
    private static let coalesceThreshold = 5

    /// Öffnet die Menüleisten-Konversation eines Issues (Default-Tap).
    var openConversation: (@MainActor (String) -> Void)?

    init(store: NotificationStore) {
        self.store = store
        super.init()
    }

    // MARK: - Setup

    func registerCategories() {
        let open = UNNotificationAction(identifier: Self.actionOpen,
                                        title: String(localized: "Im Web öffnen"),
                                        options: [.foreground])
        let read = UNNotificationAction(identifier: Self.actionRead,
                                        title: String(localized: "Als gelesen", comment: "Mitteilungs-Aktion: als gelesen markieren"),
                                        options: [])
        let category = UNNotificationCategory(identifier: Self.categoryId,
                                              actions: [open, read],
                                              intentIdentifiers: [],
                                              options: [])
        center.setNotificationCategories([category])
    }

    func requestAuthorization() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            // Ohne Erlaubnis bleibt die In-App-Timeline + das Menüleisten-Badge.
        }
    }

    // MARK: - Presenting

    @MainActor
    func presentBatch(_ notifications: [JiraNotification]) {
        guard !notifications.isEmpty else { return }
        if notifications.count > Self.coalesceThreshold {
            presentSummary(count: notifications.count)
        } else {
            notifications.forEach(present)
        }
    }

    @MainActor
    private func present(_ notification: JiraNotification) {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.subtitle = "\(notification.issueKey) · \(notification.issueSummary)"
        content.body = notification.bodyPreview
        content.sound = .default
        content.categoryIdentifier = Self.categoryId
        content.userInfo = [
            "dedupKey": notification.dedupKey,
            "webURL": notification.webURLString,
            "issueKey": notification.issueKey,
        ]
        // dedupKey als Request-ID: verhindert Dubletten auch auf Systemebene.
        let request = UNNotificationRequest(identifier: notification.dedupKey,
                                            content: content,
                                            trigger: nil)
        center.add(request)
    }

    @MainActor
    private func presentSummary(count: Int) {
        let content = UNMutableNotificationContent()
        content.title = "iJIRA"
        content.body = String(localized: "\(count) neue Benachrichtigungen")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "summary",
                                            content: content,
                                            trigger: nil)
        center.add(request)
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Auch im Vordergrund als Banner zeigen.
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        let identifier = response.notification.request.identifier
        let urlString = userInfo["webURL"] as? String
        let dedupKey = userInfo["dedupKey"] as? String
        let issueKey = userInfo["issueKey"] as? String
        // Die Aktivierung durch den Notification-Tap löst ein Reopen aus,
        // das sonst das Hauptfenster öffnen würde — kurz unterdrücken.
        ReopenSuppressor.suppress(for: 2)
        Task { @MainActor in
            if identifier == "summary" {
                self.openPopover?()
            } else {
                self.handle(action: action, urlString: urlString,
                            dedupKey: dedupKey, issueKey: issueKey)
            }
        }
        completionHandler()
    }

    @MainActor
    private func handle(action: String, urlString: String?, dedupKey: String?, issueKey: String?) {
        switch action {
        case Self.actionRead:
            markRead(dedupKey)
        case Self.actionOpen:
            // Explizit „Im Web öffnen".
            if let urlString, let url = URL(string: urlString) {
                NSWorkspace.shared.open(url)
            }
            markRead(dedupKey)
        default:
            // Standard-Tap: Menüleisten-Popover mit der Konversation öffnen.
            // Fallback für ältere zugestellte Notifications ohne issueKey:
            // aus dem dedupKey ("comment:KEY:id") ableiten.
            let key = issueKey
                ?? dedupKey.flatMap { $0.split(separator: ":").dropFirst().first.map(String.init) }
            if let key {
                openConversation?(key)
            } else {
                openPopover?()
            }
            markRead(dedupKey)
        }
    }

    @MainActor
    private func markRead(_ dedupKey: String?) {
        guard let dedupKey, let notification = store.find(dedupKey: dedupKey) else { return }
        store.markRead(notification)
    }
}
