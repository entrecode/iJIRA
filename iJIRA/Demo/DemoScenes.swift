import AppKit

/// Szenen für Screenshots: `-DemoScene board|issue|review|feed|conversation|create|timelog`
/// öffnet nach dem ersten Sync genau eine Ansicht in fester Fenstergröße.
/// `timelog` ist das Issue mit geöffnetem Harvest-Popover.
/// `scripts/screenshots.sh` startet die Demo-App einmal pro Szene.
@MainActor
enum DemoScenes {
    static func start(menuBar: MenuBarController) {
        #if DEBUG
        guard DemoMode.isActive, let scene = UserDefaults.standard.string(forKey: "DemoScene") else { return }
        // Verbinden, Sync und Board-Laden brauchen gegen die Demo-Site
        // gut eine Sekunde.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            run(scene, menuBar: menuBar)
        }
        #endif
    }

    #if DEBUG
    /// Öffnet das Harvest-Popover des Zeit-Buttons (`TimeLogButton`).
    static let showTimeLog = Notification.Name("DemoShowTimeLog")

    private static let issueKey = "NOVA-142"

    private static func run(_ scene: String, menuBar: MenuBarController) {
        let main = MainWindowController.shared!
        switch scene {
        case "board": main.showBoard()
        case "issue": main.showIssue(key: issueKey)
        case "timelog":
            main.showIssue(key: issueKey)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                NotificationCenter.default.post(name: showTimeLog, object: nil)
            }
        case "review": main.showReviewTab()
        case "create": main.showCreateIssue()
        case "feed", "conversation":
            mainWindow?.orderOut(nil)
            if scene == "feed" { menuBar.showFeed() } else { menuBar.showConversation(issueKey: issueKey) }
            Log.app.info("Demo-Szene \(scene, privacy: .public)")
            return
        default:
            Log.app.error("Demo-Szene unbekannt: \(scene, privacy: .public)")
            return
        }
        if let window = mainWindow, let screen = window.screen ?? NSScreen.main {
            let size = NSSize(width: 1280, height: 820)
            let visible = screen.visibleFrame
            window.setFrame(NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                                   width: size.width, height: size.height), display: true)
            // Kein blinkender Cursor im Suchfeld auf dem Screenshot.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if scene != "create" { window.makeFirstResponder(nil) }
            }
        }
        Log.app.info("Demo-Szene \(scene, privacy: .public)")
    }

    private static var mainWindow: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue == "main" }
    }
    #endif
}
