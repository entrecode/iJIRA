import Foundation
import Observation

/// Vorgeladenes Personen-Verzeichnis der Site (bis 300 Personen), lokal
/// gefiltert — keine Server-Roundtrips beim Tippen. Findet die lokale Suche
/// kaum etwas, fragt `lookUp` Jira und nimmt die Treffer ins Verzeichnis
/// auf (große Firmen passen nicht komplett hinein).
@MainActor
@Observable
final class UserDirectory {
    private(set) var users: [UserDTO] = []
    private var loaded = false
    private var client: JiraClient?
    private var lookedUp: Set<String> = []

    func preload(client: JiraClient) async {
        self.client = client
        guard !loaded else { return }
        do {
            let all = try await client.allUsers()
            users = all
                .filter { ($0.accountType ?? "atlassian") == "atlassian" && ($0.active ?? true) }
                .sorted { ($0.displayName ?? "") .localizedCaseInsensitiveCompare($1.displayName ?? "") == .orderedAscending }
            loaded = true
            Log.app.info("UserDirectory: \(self.users.count) Personen vorgeladen")
        } catch {
            Log.app.error("UserDirectory: Vorladen fehlgeschlagen: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Server-Suche für `query`, wenn lokal weniger als fünf Treffer da sind.
    /// Neue Personen landen im Verzeichnis, `matching` zeigt sie dann mit.
    func lookUp(_ query: String) async {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 2, matching(q).count < 5, !lookedUp.contains(q),
              let client else { return }
        lookedUp.insert(q)
        guard let found = try? await client.searchUsers(query: q) else { return }
        Log.app.info("UserDirectory: Server-Suche lieferte \(found.count) Personen")
        merge(found)
    }

    /// Personen ins Verzeichnis übernehmen (nur echte, aktive Konten).
    func merge(_ found: [UserDTO]) {
        let known = Set(users.map(\.accountId))
        let fresh = found.filter {
            ($0.accountType ?? "atlassian") == "atlassian" && ($0.active ?? true)
                && !known.contains($0.accountId)
        }
        guard !fresh.isEmpty else { return }
        users = (users + fresh).sorted {
            ($0.displayName ?? "").localizedCaseInsensitiveCompare($1.displayName ?? "") == .orderedAscending
        }
    }

    /// Lokale Tippsuche (Präfix gewinnt vor Substring).
    func matching(_ query: String) -> [UserDTO] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return users }
        let prefix = users.filter { ($0.displayName ?? "").lowercased().hasPrefix(q) }
        let contains = users.filter {
            let name = ($0.displayName ?? "").lowercased()
            return !name.hasPrefix(q) && name.contains(q)
        }
        return prefix + contains
    }
}
