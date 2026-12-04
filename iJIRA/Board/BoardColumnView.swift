import SwiftUI
import UniformTypeIdentifiers

/// Eine Status-Spalte des Boards. Drop-Ziel für Issue-Karten (DnD-Statuswechsel).
struct BoardColumnView: View {
    @Bindable var store: BoardStore
    let column: BoardStore.ColumnSnapshot

    @State private var dropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(column.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .kerning(0.3)
                Text("\(column.issues.count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.quaternary.opacity(0.5), in: Capsule())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(column.issues) { issue in
                        IssueCardView(issue: issue)
                            .draggable(issue.key)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
        .frame(width: 264)
        .frame(maxHeight: .infinity, alignment: .top)
        .panelFill(.quaternary, base: dropTargeted ? 0.4 : 0.14,
                   in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(dropTargeted ? Color.accentColor : .clear, lineWidth: 2)
        )
        .dropDestination(for: String.self) { keys, _ in
            guard let key = keys.first else { return false }
            Task { await store.move(issueKey: key, toColumn: column.name) }
            return true
        } isTargeted: { dropTargeted = $0 }
    }
}

/// Issue-Karte: kopierbarer Key, Summary, Typ/Priorität/Alter.
/// Klick → Detailview (⌘-/⌥-Klick → Einzelfenster), ziehbar für Statuswechsel.
struct IssueCardView: View {
    let issue: BoardIssueDTO
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                IssueTypeIcon(type: issue.fields.issuetype)
                CopyableKeyLabel(key: issue.key)
                Spacer(minLength: 0)
                PriorityIcon(priority: issue.fields.priority)
            }
            Text(issue.fields.summary)
                .font(.callout)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let updated = issue.updatedDate {
                RelativeTimeText(date: updated)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .panelFill(.background, base: hovering ? 0.8 : 0.45,
                   in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(hovering ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.06),
                        lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            IssueWindowManager.shared.open(issueKey: issue.key)
        }
    }
}

// MARK: - Kleinteile

/// Key mit Mini-Copy-Button (kompakter als der große IssueKeyChip).
struct CopyableKeyLabel: View {
    let key: String
    @State private var copied = false

    var body: some View {
        HStack(spacing: 3) {
            Text(key)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundStyle(.tint)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(key, forType: .string)
                copied = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    copied = false
                }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 9))
                    .foregroundStyle(copied ? .green : .secondary)
            }
            .buttonStyle(.plain)
            .help("Key kopieren")
        }
    }
}

/// Issue-Typ als natives SF-Symbol (Jiras Icon-URLs sind SVG — statt sie zu
/// laden, mappen wir auf Symbole: schneller und passt zum System-Look).
///
/// Jira übersetzt die Namen der Standard-Typen in die Sprache des Nutzers.
/// Deshalb zuerst die Hierarchie-Ebene (Epic, Sub-Task), dann Namen in den
/// Sprachen der App, zuletzt das Standard-Icon von Jira.
struct IssueTypeIcon: View {
    let typeName: String?
    private var hierarchyLevel: Int?
    private var iconUrl: String?

    init(typeName: String?) {
        self.typeName = typeName
    }

    init(type: IssueTypeDTO?) {
        typeName = type?.name
        hierarchyLevel = type?.hierarchyLevel ?? (type?.subtask == true ? -1 : nil)
        iconUrl = type?.iconUrl
    }

    var body: some View {
        Image(systemName: symbol.name)
            .font(.caption)
            .foregroundStyle(symbol.color)
            .help(typeName ?? "")
    }

    private enum Kind { case bug, story, epic, task, subtask }

    private static let namesByKind: [Kind: Set<String>] = [
        .bug: ["bug", "fehler", "bogue", "error", "バグ"],
        .story: ["story", "user story", "récit", "historia", "história", "ストーリー"],
        .epic: ["epic", "épica", "エピック"],
        .task: ["task", "aufgabe", "tâche", "tarea", "tarefa", "タスク"],
        .subtask: ["sub-task", "subtask", "unteraufgabe", "sous-tâche",
                   "subtarea", "subtarefa", "サブタスク"],
    ]

    private var kind: Kind? {
        if let hierarchyLevel {
            if hierarchyLevel < 0 { return .subtask }
            if hierarchyLevel >= 1 { return .epic }
        }
        if let name = typeName?.lowercased(),
           let match = Self.namesByKind.first(where: { $0.value.contains(name) }) {
            return match.key
        }
        // Standard-Icons: …/icons/issuetypes/story.svg bzw. das Bug-Avatar.
        let icon = iconUrl?.lowercased() ?? ""
        if icon.contains("/issuetypes/bug") || icon.hasSuffix("/avatar/10303?size=medium") { return .bug }
        if icon.contains("/issuetypes/story") { return .story }
        if icon.contains("/issuetypes/epic") { return .epic }
        if icon.contains("/issuetypes/subtask") { return .subtask }
        if icon.contains("/issuetypes/task") { return .task }
        return nil
    }

    private var symbol: (name: String, color: Color) {
        switch kind {
        case .bug: return ("ladybug.fill", .red)
        case .story: return ("bookmark.fill", .green)
        case .epic: return ("bolt.fill", .purple)
        case .task: return ("checkmark.square.fill", .blue)
        case .subtask: return ("arrow.turn.down.right", .teal)
        case nil: return ("square.fill", .secondary)
        }
    }
}

/// Priorität als Symbol (gleiche Begründung wie IssueTypeIcon). Erkennt die
/// fünf Standard-Prioritäten am Icon von Jira, sonst am Namen; andere
/// Prioritäten (z. B. „Trivial") bleiben ohne Symbol.
struct PriorityIcon: View {
    let priorityName: String?
    private var iconUrl: String?

    init(priority: PriorityDTO?) {
        priorityName = priority?.name
        iconUrl = priority?.iconUrl
    }

    var body: some View {
        if let symbol {
            Image(systemName: symbol.name)
                .font(.caption)
                .foregroundStyle(symbol.color)
                .help(priorityName ?? "")
        }
    }

    private var level: String? {
        // Dateiname ohne Endung und ohne Varianten-Suffix ("high_new.svg").
        if let iconUrl, let file = URL(string: iconUrl)?.deletingPathExtension().lastPathComponent,
           let base = file.split(separator: "_").first.map(String.init),
           ["highest", "high", "medium", "low", "lowest"].contains(base) {
            return base
        }
        switch priorityName?.lowercased() {
        case "highest", "höchste": return "highest"
        case "high", "hoch": return "high"
        case "medium", "mittel": return "medium"
        case "low", "niedrig": return "low"
        case "lowest", "niedrigste": return "lowest"
        default: return nil
        }
    }

    private var symbol: (name: String, color: Color)? {
        switch level {
        case "highest": return ("chevron.up.2", .red)
        case "high": return ("chevron.up", .orange)
        case "low": return ("chevron.down", .cyan)
        case "lowest": return ("chevron.down.2", .blue)
        default: return nil // Medium ist der Normalfall — kein visuelles Rauschen
        }
    }
}
