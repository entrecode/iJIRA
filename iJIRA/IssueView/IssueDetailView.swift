import AppKit
import SwiftUI

/// Einzelfenster-Variante der Issue-Detail-Ansicht (⌘-/⌥-Klick):
/// eigener Header mit Suche, darunter der einbettbare Content.
struct IssueDetailWindowView: View {
    @Bindable var model: IssueDetailModel

    var body: some View {
        ZStack {
            WindowBackdrop().ignoresSafeArea()
            VStack(spacing: 0) {
                // zIndex: Such-Vorschläge über dem Inhalt halten.
                IssueWindowHeader(model: model)
                    .zIndex(10)
                Divider().opacity(0.4)
                IssueDetailContent(model: model, showsIdentityRow: false)
            }
        }
        .frame(minWidth: 560, minHeight: 480)
    }
}

/// Einbettbarer Kern der Issue-Detail-Ansicht (Hauptfenster-Tab UND
/// Einzelfenster): konzentriert aufs Wesentliche — Titel, Key, Parent,
/// Beschreibung, Assignee, verlinkte Vorgänge, Kommentare.
struct IssueDetailContent: View {
    @Bindable var model: IssueDetailModel
    /// Key/Status/Web-Link als Zeile über dem Titel zeigen (im Einzelfenster
    /// übernimmt das der Fenster-Header).
    var showsIdentityRow = true

    @State private var dropTargeted = false
    /// „+ Testplan" gedrückt — Karte zeigen, obwohl das Feld noch leer ist.
    @State private var addingTestPlan = false

    var body: some View {
        content
            .task(id: model.issueKey) { await model.load() }
            // Browse-Links (Ticket-Karten, Kommentar-Links) öffnen die
            // Detailview statt des Browsers; alles andere geht ins System.
            .environment(\.openURL, OpenURLAction { url in
                Log.app.info("Link-Klick: \(url.absoluteString, privacy: .public)")
                if url.absoluteString.contains("/browse/"),
                   let key = JiraKeyParser.key(from: url.lastPathComponent) {
                    IssueWindowManager.shared.open(issueKey: key)
                    return .handled
                }
                return .systemAction
            })
    }

    @ViewBuilder
    private var content: some View {
        if let error = model.loadError {
            ContentUnavailableView {
                Label("Konnte nicht laden", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Erneut versuchen") { Task { await model.load() } }
            }
        } else if model.detail == nil {
            ProgressView("Lade \(model.issueKey) …")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let detail = model.detail {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if showsIdentityRow {
                        identityRow(detail: detail)
                    }
                    if let archive = model.archiveStatus, archive.isArchived {
                        ArchivedBanner(model: model, status: archive)
                    }
                    IssueTitleSection(model: model, detail: detail)
                    IssueMetaSection(model: model, detail: detail)
                    IssueDescriptionSection(
                        model: model, detail: detail,
                        onAddTestPlan: model.testPlan == nil && !addingTestPlan
                            ? { addingTestPlan = true } : nil)
                    if model.testPlan != nil || addingTestPlan {
                        IssueTestPlanSection(model: model,
                                             startsEditing: addingTestPlan,
                                             onEditingEnded: { addingTestPlan = false })
                    }
                    if !model.attachments.isEmpty {
                        IssueAttachmentsSection(model: model)
                    }
                    if !model.children.isEmpty {
                        IssueChildrenSection(model: model)
                    }
                    IssueLinksSection(model: model, detail: detail)
                    IssueCommentsSection(model: model)
                }
                .padding(20)
            }
            // Dateien aus dem Finder auf das Fenster ziehen → Anhang-Upload.
            // Archivierte Issues nehmen keine Anhänge an.
            .dropDestination(for: URL.self) { urls, _ in
                guard !model.isArchived else { return false }
                Task { await model.uploadFiles(urls) }
                return true
            } isTargeted: { dropTargeted = $0 && !model.isArchived }
            .overlay {
                if dropTargeted {
                    DropHintOverlay()
                }
            }
            .overlay(alignment: .bottom) {
                if model.isUploading {
                    UploadingToast()
                } else if let actionError = model.actionError {
                    ErrorToast(message: actionError) { model.actionError = nil }
                }
            }
        }
    }

    /// Schmale Zeile über dem Titel: kopierbarer Key, Status, Web-Link,
    /// „als Einzelfenster öffnen".
    private func identityRow(detail: IssueDetailDTO) -> some View {
        HStack(spacing: 10) {
            IssueKeyChip(key: model.issueKey, webURL: model.webURL)
            if let status = detail.fields.status {
                StatusTransitionMenu(model: model, status: status)
            }
            Spacer()
            TimeLogButton(model: model)
            if let url = model.webURL {
                CopyLinkButton(key: model.issueKey, webURL: url)
                // Bewusst KEIN Link: der openURL-Interceptor dieser View fängt
                // Browse-URLs ab (und würde nur das Issue selbst „öffnen").
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Image(systemName: "safari")
                }
                .buttonStyle(.borderless)
                .help("Im Web öffnen")
            }
        }
    }
}

/// Hinweis über dem Titel, solange das Issue archiviert (und damit in Jira
/// schreibgeschützt) ist — samt Knopf zum Zurückholen.
private struct ArchivedBanner: View {
    @Bindable var model: IssueDetailModel
    let status: IssueArchiveStatus

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "archivebox.fill")
                .font(.title3)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Archiviert – nur lesbar")
                    .font(.callout.weight(.semibold))
                if let details {
                    Text(details)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if model.isRestoring {
                ProgressView().controlSize(.small)
            }
            Button("Aus dem Archiv holen") {
                Task { await model.restoreFromArchive() }
            }
            .disabled(model.isRestoring)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.35), lineWidth: 1))
    }

    /// „Archiviert am 05.10.2026 von Erika Mustermann" — Datum siehe `AppTime`.
    private var details: String? {
        let date = status.archivedOn.map {
            AppTime.displayFormatter(date: .medium, time: .none).string(from: $0)
        }
        switch (date, status.archivedBy) {
        case let (date?, name?): return String(localized: "Archiviert am \(date) von \(name)")
        case let (date?, nil): return String(localized: "Archiviert am \(date)")
        case let (nil, name?): return String(localized: "Archiviert von \(name)")
        case (nil, nil): return nil
        }
    }
}

/// Visuelles Feedback, solange ein Drag über dem Fenster schwebt.
private struct DropHintOverlay: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.accentColor.opacity(0.08))
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
            Label("Als Anhang hochladen", systemImage: "square.and.arrow.up.on.square")
                .font(.title3.weight(.medium))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(.regularMaterial, in: Capsule())
        }
        .padding(12)
        .allowsHitTesting(false)
    }
}

private struct UploadingToast: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Lade Anhang hoch …").font(.callout)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(.quaternary, lineWidth: 1))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
        .padding(.bottom, 14)
    }
}

// MARK: - Header (Key, Status, Suche, Web-Link)

private struct IssueWindowHeader: View {
    @Bindable var model: IssueDetailModel

    var body: some View {
        HStack(spacing: 10) {
            // Ganz links: Der Header liegt unterhalb der Titelleiste, die
            // Ampel-Buttons brauchen hier keinen Platz.
            IssueKeyChip(key: model.issueKey, webURL: model.webURL)

            if let status = model.detail?.fields.status {
                StatusTransitionMenu(model: model, status: status)
            }

            Spacer()

            IssueSearchField()
                .frame(width: 230)

            TimeLogButton(model: model)

            Button {
                Task { await model.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Aktualisieren")

            if let url = model.webURL {
                CopyLinkButton(key: model.issueKey, webURL: url)
                Link(destination: url) {
                    Image(systemName: "safari")
                }
                .help("Im Web öffnen")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        // Ganzer Header zieht das Fenster (nicht nur die schmale Titlebar);
        // das Bar-Material liegt als eigene Schicht dahinter (behält sein
        // Safe-Area-Verhalten — im ZStack wurde es weiß).
        .background(WindowDragArea())
        .background(.bar)
    }

}

/// Issue-Key als kopierbarer Chip (Klick kopiert, kurzes Häkchen-Feedback).
struct IssueKeyChip: View {
    let key: String
    /// Web-Link des Issues — ergänzt „Link kopieren" im Kontextmenü.
    var webURL: URL? = nil
    @State private var copied = false

    var body: some View {
        Button {
            copyWithFeedback(key, into: $copied)
        } label: {
            HStack(spacing: 5) {
                Text(key)
                    .font(.system(.callout, design: .monospaced).weight(.semibold))
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.caption)
                    .foregroundStyle(copied ? .green : .secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        }
        .buttonStyle(.plain)
        .glassChip()
        .help(webURL == nil
              ? String(localized: "Key kopieren")
              : String(localized: "Key kopieren — Rechtsklick für den Link"))
        .contextMenu {
            CopyMenuItems(key: key, webURL: webURL, copied: $copied)
        }
    }
}

/// Kopiert den Web-Link des Issues. Dasselbe wie „Link kopieren" (⌘⇧C) im
/// Menü — hier als sichtbarer Knopf neben dem „im Web öffnen"-Button.
struct CopyLinkButton: View {
    let key: String
    let webURL: URL
    @State private var copied = false

    var body: some View {
        Button {
            copyWithFeedback(webURL.absoluteString, into: $copied)
        } label: {
            // Nur im Erfolgsfall eingefärbt, sonst bleibt der Knopf im
            // Standard-Look seiner Nachbarn (Refresh, Safari).
            if copied {
                Image(systemName: "checkmark").foregroundStyle(.green)
            } else {
                Image(systemName: "link")
            }
        }
        .buttonStyle(.borderless)
        .help("Link kopieren (⌘⇧C)")
        .contextMenu {
            CopyMenuItems(key: key, webURL: webURL, copied: $copied)
        }
    }
}

/// Kontextmenü-Inhalt, an Key-Chip und Link-Button absichtlich identisch —
/// egal welchen der beiden man erwischt, beide Formen sind erreichbar.
private struct CopyMenuItems: View {
    let key: String
    let webURL: URL?
    @Binding var copied: Bool

    var body: some View {
        Button("Key kopieren") {
            copyWithFeedback(key, into: $copied)
        }
        if let webURL {
            Button("Link kopieren") {
                copyWithFeedback(webURL.absoluteString, into: $copied)
            }
        }
    }
}

/// Status-Badge mit Dropdown der möglichen Workflow-Übergänge — Statuswechsel
/// direkt aus der Detailview („In Arbeit" → „Fertig"), ohne Umweg übers Board.
struct StatusTransitionMenu: View {
    @Bindable var model: IssueDetailModel
    let status: StatusDTO

    @State private var isApplying = false

    var body: some View {
        Menu {
            ForEach(model.availableTransitions) { transition in
                Button {
                    Task {
                        isApplying = true
                        defer { isApplying = false }
                        _ = await model.applyTransition(transition)
                    }
                } label: {
                    if transition.to?.name == status.name {
                        Label(targetName(transition), systemImage: "checkmark")
                    } else {
                        Text(targetName(transition))
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                StatusBadge(status: status)
                if isApplying {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(model.availableTransitions.isEmpty || model.isArchived)
        .help("Status ändern")
    }

    private func targetName(_ transition: TransitionDTO) -> String {
        transition.to?.name ?? transition.name ?? "?"
    }
}

/// Farbige Status-Kapsel (Farbe aus der Jira-Statuskategorie).
struct StatusBadge: View {
    let status: StatusDTO

    var body: some View {
        Text(status.name)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var color: Color {
        switch status.statusCategory?.key {
        case "done": return .green
        case "indeterminate": return .blue
        default: return .secondary
        }
    }
}

// MARK: - Suchfeld mit Vorschlägen

/// Key/Link einfügen und Enter → Fenster öffnet direkt. Freitext zeigt
/// Issue-Vorschläge (Jira-Picker: Verlauf + Volltext).
struct IssueSearchField: View {
    @State private var query = ""
    @State private var suggestions: [IssuePickerResponse.Suggestion] = []
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("Key, Link oder Suche …", text: $query)
                .textFieldStyle(.plain)
                .font(.callout)
                .focused($focused)
                .onSubmit(openBest)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .glassChip()
        .onChange(of: query) { _, newValue in
            scheduleSearch(newValue)
        }
        .overlay(alignment: .topLeading) {
            if focused && !suggestions.isEmpty {
                suggestionList
                    .offset(y: 30)
            }
        }
        .onExitCommand {
            query = ""
            suggestions = []
            focused = false
        }
    }

    private var suggestionList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(suggestions.prefix(6)) { suggestion in
                Button {
                    open(key: suggestion.key)
                } label: {
                    HStack(spacing: 6) {
                        Text(suggestion.key)
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .foregroundStyle(.tint)
                        Text(suggestion.summaryText ?? "")
                            .font(.caption)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if suggestion.id != suggestions.prefix(6).last?.id {
                    Divider()
                }
            }
        }
        .frame(width: 300)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary, lineWidth: 1))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
    }

    private func scheduleSearch(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Direkte Keys/Links brauchen keine Vorschläge.
        guard trimmed.count >= 2, JiraKeyParser.directKey(from: trimmed) == nil else {
            suggestions = []
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled,
                  let client = IssueWindowManager.shared.appState.currentClient() else { return }
            var found = (try? await client.issuePicker(query: trimmed)) ?? []
            // Picker leer → JQL-Volltextsuche (Summary/Beschreibung/Kommentare).
            if found.isEmpty, !Task.isCancelled {
                found = (try? await client.searchIssuesByText(trimmed)) ?? []
            }
            if !Task.isCancelled {
                suggestions = found
            }
        }
    }

    private func openBest() {
        if let key = JiraKeyParser.directKey(from: query) ?? JiraKeyParser.key(from: query) {
            open(key: key)
        } else if let first = suggestions.first {
            open(key: first.key)
        }
    }

    private func open(key: String) {
        query = ""
        suggestions = []
        focused = false
        IssueWindowManager.shared.open(issueKey: key)
    }
}

// MARK: - Fehler-Toast

struct ErrorToast: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message).font(.callout).lineLimit(2)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(.quaternary, lineWidth: 1))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
        .padding(.bottom, 14)
    }
}

// MARK: - Design-Helfer

extension View {
    /// Liquid-Glass-Kapsel auf macOS 26+, Material-Fallback davor.
    @ViewBuilder
    func glassChip() -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: .capsule)
        } else {
            self.background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(.quaternary, lineWidth: 1))
        }
    }
}

/// Abgesetzte Inhalts-Karte mit Sektionstitel.
struct SectionCard<Content: View>: View {
    let title: String
    var systemImage: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .kerning(0.4)
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelFill(.background, base: 0.3, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.quaternary.opacity(0.5), lineWidth: 1))
    }
}
