import Foundation

/// Projektkeys der verbundenen Site. Damit wird beim Senden aus einem nackten
/// `ABC-123` nur dann eine Ticket-Karte, wenn es das Projekt `ABC` wirklich
/// gibt — „UTF-8", „SHA-256" oder „ISO-9001" bleiben Text.
///
/// Gefüllt vom Projekt-Katalog (`CreateIssueService.preload`). Solange die
/// Liste leer ist (noch nicht geladen, Fehler), gilt das alte Verhalten:
/// jedes Key-Muster wird zur Karte.
enum KnownProjects {
    private static let lock = NSLock()
    private static var keys: Set<String> = []

    static func update(_ projectKeys: [String]) {
        let upper = Set(projectKeys.map { $0.uppercased() })
        lock.withLock { keys = upper }
    }

    /// `true`, wenn `issueKey` zu einem bekannten Projekt gehört — oder wenn
    /// (noch) keine Projekte bekannt sind.
    static func mayBeIssueKey(_ issueKey: String) -> Bool {
        guard let dash = issueKey.lastIndex(of: "-") else { return false }
        let project = issueKey[..<dash].uppercased()
        return lock.withLock { keys.isEmpty || keys.contains(project) }
    }
}
