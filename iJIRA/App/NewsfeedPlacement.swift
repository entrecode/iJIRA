import Foundation
import Observation

/// Wo der Newsfeed (Notification-Timeline) erreichbar ist: über das
/// Menüleisten-Symbol, über die Glocke oben rechts im Hauptfenster oder über
/// beides. Einstellbar unter Einstellungen → Allgemein.
enum NewsfeedPlacement: String, CaseIterable, Identifiable {
    case menuBar
    case mainWindow
    case both

    static let defaultsKey = "newsfeedPlacement"

    /// Ohne gespeicherte Wahl bleibt es beim bisherigen Verhalten (Menüleiste).
    static var current: NewsfeedPlacement {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(Self.init(rawValue:)) ?? .menuBar
    }

    var id: String { rawValue }

    var showsMenuBarIcon: Bool { self != .mainWindow }
    var showsBell: Bool { self != .menuBar }

    var title: String {
        switch self {
        case .menuBar: return String(localized: "Menüleisten-Symbol")
        case .mainWindow: return String(localized: "Glocke im Hauptfenster")
        case .both: return String(localized: "Beides")
        }
    }
}

extension UserDefaults {
    /// KVO-Zugang zur Einstellung (der Name muss dem Defaults-Schlüssel
    /// `NewsfeedPlacement.defaultsKey` entsprechen).
    @objc dynamic var newsfeedPlacement: String? {
        string(forKey: NewsfeedPlacement.defaultsKey)
    }
}

/// Was die Glocke im Hauptfenster für den Newsfeed braucht. Wird nachgereicht,
/// sobald die Sync-Engine steht (`MainWindowController.attachFeed`).
@MainActor
@Observable
final class FeedContext {
    let appState: AppState
    let store: NotificationStore
    let syncEngine: SyncEngine
    /// Eigene Navigation, unabhängig vom Menüleisten-Popover.
    let navigation = PopoverNavigation()
    var unreadCount: Int
    var isPresented = false

    init(appState: AppState, store: NotificationStore, syncEngine: SyncEngine) {
        self.appState = appState
        self.store = store
        self.syncEngine = syncEngine
        unreadCount = store.unreadCount
    }
}
