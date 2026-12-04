import Foundation

/// Die eine Stelle für den Datenordner der App.
enum AppPaths {
    /// `~/Library/Application Support/iJIRA` — Notification-Store, Board- und
    /// Review-Snapshots. Der Demo-Modus bekommt einen eigenen Ordner, damit er
    /// die echten Daten nie berührt.
    static var supportDirectory: URL {
        let name = DemoMode.isActive ? "iJIRA Demo" : "iJIRA"
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
