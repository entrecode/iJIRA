import Foundation

/// Links aufs GitHub-Projekt: Problem melden, Ideen, Versionshinweise.
enum ProjectLinks {
    static let repository = URL(string: "https://github.com/entrecode/iJIRA")!
    static let releases = URL(string: "https://github.com/entrecode/iJIRA/releases")!

    enum Template: String {
        case bugReport = "bug_report.yml"
        case featureRequest = "feature_request.yml"
    }

    /// Neues GitHub-Issue mit der passenden Vorlage (`.github/ISSUE_TEMPLATE`).
    /// App-Version und macOS-Version werden vorausgefüllt (Query-Parameter =
    /// Feld-IDs der Vorlage) — Zugangsdaten oder Inhalte aus Jira nie.
    static func newIssue(_ template: Template) -> URL {
        var components = URLComponents(url: repository.appendingPathComponent("issues/new"),
                                       resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "template", value: template.rawValue),
            URLQueryItem(name: "version", value: Bundle.main.versionString),
            URLQueryItem(name: "macos", value: ProcessInfo.processInfo.operatingSystemVersionString),
        ]
        return components.url!
    }
}
