import Foundation

/// Projekte der verbundenen Site: Keys und Projekttypen.
///
/// - Keys: Beim Senden wird aus einem nackten `ABC-123` nur dann eine
///   Ticket-Karte, wenn es das Projekt `ABC` wirklich gibt — „UTF-8",
///   „SHA-256" oder „ISO-9001" bleiben Text. Solange die Liste leer ist
///   (noch nicht geladen, Fehler), wird jedes Key-Muster zur Karte.
/// - Typen: Service-Management-Projekte bekommen beim Kommentieren die
///   Wahl zwischen interner Notiz und Antwort an Kunden.
///
/// Gefüllt vom Projekt-Katalog (`CreateIssueService.preload`); unbekannte
/// Projekttypen werden einzeln nachgefragt.
enum KnownProjects {
    private static let lock = NSLock()
    private static var keys: Set<String> = []
    private static var types: [String: String] = [:]

    static func update(_ projects: [ProjectSummaryDTO]) {
        let upper = Set(projects.map { $0.key.uppercased() })
        var byKey: [String: String] = [:]
        for project in projects {
            if let type = project.projectTypeKey { byKey[project.key.uppercased()] = type }
        }
        lock.withLock {
            keys = upper
            types.merge(byKey) { _, new in new }
        }
    }

    /// `true`, wenn `issueKey` zu einem bekannten Projekt gehört — oder wenn
    /// (noch) keine Projekte bekannt sind.
    static func mayBeIssueKey(_ issueKey: String) -> Bool {
        guard let project = projectKey(ofIssue: issueKey) else { return false }
        return lock.withLock { keys.isEmpty || keys.contains(project) }
    }

    /// Gehört das Issue zu einem Jira-Service-Management-Projekt? Fragt den
    /// Typ bei Jira nach, wenn er noch nicht bekannt ist. Im Fehlerfall
    /// `false` — dann verhält sich die App wie Jira selbst.
    static func isServiceDesk(issueKey: String, client: JiraClient) async -> Bool {
        guard let project = projectKey(ofIssue: issueKey) else { return false }
        if let known = lock.withLock({ types[project] }) {
            return known == "service_desk"
        }
        guard let fetched = try? await client.projectTypeKey(projectKey: project) else { return false }
        lock.withLock { types[project] = fetched }
        return fetched == "service_desk"
    }

    private static func projectKey(ofIssue issueKey: String) -> String? {
        guard let dash = issueKey.lastIndex(of: "-") else { return nil }
        return issueKey[..<dash].uppercased()
    }
}
