import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

/// Zustand + Operationen eines Issue-Detail-Fensters: Laden, Feld-Edits,
/// Kommentare, Attachments (inkl. Thumbnail-Cache und Uploads).
@MainActor
@Observable
final class IssueDetailModel {
    let issueKey: String
    private let appState: AppState
    let directory: UserDirectory

    private(set) var detail: IssueDetailDTO?
    private(set) var comments: [CommentDTO] = []
    /// Untergeordnete Vorgänge (Epic-Kinder bzw. Sub-Tasks) — leer, wenn keine.
    private(set) var children: [BoardIssueDTO] = []
    private(set) var isLoading = false
    private(set) var loadError: String?

    /// Für ein Issue zuweisbare Personen (vorab geladen fürs Dropdown).
    private(set) var assignableUsers: [UserDTO] = []

    /// Verfügbare Link-Typen (lazy beim ersten „Verknüpfung hinzufügen").
    private(set) var linkTypes: [IssueLinkTypeDTO] = []

    /// Archiv-Status (nil = unbekannt, z. B. Gateway nicht erreichbar).
    /// Archivierte Issues sind in Jira schreibgeschützt.
    private(set) var archiveStatus: IssueArchiveStatus?
    private(set) var isRestoring = false

    /// Testplan-/Testanweisungs-Feld der Site (nil = gibt es nicht). Titel
    /// der Karte ist der Jira-Feldname.
    private(set) var testPlanField: FieldDTO?

    /// Mögliche Workflow-Übergänge — fürs Status-Dropdown im Header.
    private(set) var availableTransitions: [TransitionDTO] = []

    /// Team des Issues (Atlassian-Team-Custom-Field, via Raw-Fetch).
    private(set) var teamId: String?
    private(set) var teamName: String?

    /// Aktueller Sprint des Issues (greenhopper-Custom-Field, via Raw-Fetch).
    private(set) var sprintId: Int?
    private(set) var sprintName: String?

    /// Projekt-Versionen (Fix-Version-Dropdown) — lazy, gecacht.
    private(set) var projectVersions: [VersionDTO] = []
    /// Alle Labels der Site (Vorschläge im Labels-Editor) — lazy, gecacht.
    private(set) var allLabels: [String] = []
    /// Editier-Kataloge des Projekts — lazy geladen (loadEditCatalogs).
    private(set) var issueTypeOptions: [CreateMetaIssueType] = []
    private(set) var componentOptions: [ProjectComponentDTO] = []
    private(set) var availableSprints: [SprintDTO] = []

    /// Team-Optionen + Feld-ID kommen aus dem zentral vorgeladenen Katalog.
    var teamOptions: [CreateIssueService.TeamOption] { CreateIssueService.shared.teams }

    /// Thumbnail-Cache: Attachment-ID → Bild. Einträge entstehen lazy über
    /// `thumbnail(for:)`.
    private(set) var thumbnails: [String: NSImage] = [:]
    private var thumbnailLoadsInFlight: Set<String> = []

    /// Media-UUID → Attachment-ID. Jira-Web legt Dateien (PDF, ZIP, …) gern
    /// ohne alt-Text in Kommentare; dann geht die Zuordnung nur über die UUID,
    /// die der Content-Endpoint beim Redirect verrät (`JiraClient.mediaUUID`).
    private(set) var mediaAttachmentIds: [String: String] = [:]
    /// Bereits angefragte Attachment-IDs (laufend oder erledigt) — nur
    /// Buchhaltung, wird aus dem View-Body heraus geschrieben.
    @ObservationIgnored private var mediaLookupsRequested: Set<String> = []

    /// IDs von Attachments, die gerade heruntergeladen/geöffnet werden.
    private(set) var openingAttachments: Set<String> = []
    private(set) var isUploading = false

    /// Fehlermeldung der letzten Aktion (Edit/Upload/Kommentar) — für die UI.
    var actionError: String?

    /// Harvest: bislang von mir auf dieses Issue geloggte Stunden
    /// (nil = unbekannt/lädt noch).
    private(set) var loggedHours: Double?
    private var loggedTimeFetchedAt: Date?
    private(set) var isLoggingTime = false

    init(issueKey: String, appState: AppState, directory: UserDirectory) {
        self.issueKey = issueKey
        self.appState = appState
        self.directory = directory
    }

    var client: JiraClient? { appState.currentClient() }
    var myAccountId: String? { appState.accountId }
    var siteBaseURL: URL? { appState.siteBaseURL }
    var attachments: [AttachmentDTO] { detail?.fields.attachment ?? [] }
    var webURL: URL? { URL(string: appState.issueWebURL(issueKey)) }
    var isArchived: Bool { archiveStatus?.isArchived == true }

    /// Inhalt des Testplan-Felds — nil, wenn leer oder auf der Site nicht vorhanden.
    var testPlan: ADFNode? {
        guard let id = testPlanField?.id else { return nil }
        return detail?.richTextFields[id]
    }

    private static let archivedMessage = String(localized: "Das Issue ist archiviert – erst aus dem Archiv holen.")

    /// Deeplink auf genau diesen Kommentar — Jira springt beim Öffnen dorthin
    /// (`…/browse/KEY?focusedCommentId=…`).
    func commentWebURL(_ comment: CommentDTO) -> String {
        appState.issueWebURL(issueKey, commentId: comment.id)
    }

    // MARK: - Laden

    func load() async {
        guard let client else {
            loadError = String(localized: "Nicht mit Jira verbunden.")
            return
        }
        isLoading = true
        defer { isLoading = false }
        // Feld-ID ist site-spezifisch; der Katalog ist nach dem Connect
        // meist schon geladen (sonst einmalig ein Request).
        testPlanField = await JiraFieldCatalog.shared.testPlanField(client: client)
        do {
            async let detailTask = fetchDetail(client)
            async let commentsTask = client.allComments(issueKey: issueKey)
            // Kinder sind ein Nice-to-have: ein Fehler hier darf das Issue
            // nicht am Laden hindern.
            async let childrenTask = client.childIssues(parentKey: issueKey)
            // Archiv-Status ebenso: ohne ihn bleibt die Ansicht editierbar.
            async let archiveTask = client.archiveStatus(issueKey: issueKey)
            detail = try await detailTask
            comments = try await commentsTask
            children = (try? await childrenTask) ?? []
            archiveStatus = try? await archiveTask
            loadError = nil
            Log.app.info("Issue \(self.issueKey, privacy: .public) geladen: \(self.comments.count) Kommentare, \(self.attachments.count) Anhänge, \(self.detail?.fields.issuelinks?.count ?? 0) Links, \(self.children.count) untergeordnet\(self.isArchived ? ", archiviert" : "")")
            // Harvest-Summe parallel nachziehen (non-blocking, Nice-to-have).
            Task { await self.refreshLoggedTime() }
            // Team + Sprint (dynamische Custom Fields) via Raw-Fetch nachziehen;
            // setzt nebenbei die Vorbelegung für den Neues-Issue-Dialog.
            Task {
                if let viewed = await CreateIssueService.shared.captureViewedIssue(key: self.issueKey) {
                    self.teamId = viewed.teamId
                    self.teamName = viewed.teamName
                    self.sprintId = viewed.sprintId
                    self.sprintName = viewed.sprintName
                }
            }
            // Zuweisbare Personen im Hintergrund vorladen (fürs Dropdown).
            if assignableUsers.isEmpty {
                assignableUsers = (try? await client.assignableUsers(issueKey: issueKey)) ?? []
            }
            availableTransitions = await loadTransitions(client) ?? []
        } catch {
            loadError = (error as? JiraError)?.userMessage ?? error.localizedDescription
        }
    }

    /// Detail neu laden, ohne die UI zurückzusetzen (nach Edits).
    func refresh() async {
        guard let client else { return }
        do {
            detail = try await fetchDetail(client)
            comments = (try? await client.allComments(issueKey: issueKey)) ?? comments
            children = (try? await client.childIssues(parentKey: issueKey)) ?? children
            archiveStatus = (try? await client.archiveStatus(issueKey: issueKey)) ?? archiveStatus
            availableTransitions = await loadTransitions(client) ?? availableTransitions
        } catch {
            actionError = (error as? JiraError)?.userMessage ?? error.localizedDescription
        }
    }

    /// Mögliche Statuswechsel; `nil` bei Fehler (geloggt, damit ein leeres
    /// Status-Menü nachvollziehbar ist).
    private func loadTransitions(_ client: JiraClient) async -> [TransitionDTO]? {
        do {
            return try await client.transitions(issueKey: issueKey)
        } catch {
            Log.app.error("Transitions \(self.issueKey, privacy: .public): \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private func fetchDetail(_ client: JiraClient) async throws -> IssueDetailDTO {
        try await client.issueDetail(key: issueKey,
                                     richTextFieldIds: [testPlanField?.id].compactMap { $0 })
    }

    /// Statuswechsel direkt aus der Detailview (Dropdown am Status-Badge).
    func applyTransition(_ transition: TransitionDTO) async -> Bool {
        let success = await performEdit { client in
            try await client.applyTransition(issueKey: self.issueKey,
                                             transition: transition)
        }
        if success {
            Log.app.info("Transition \(self.issueKey, privacy: .public) → \(transition.to?.name ?? transition.name ?? "?", privacy: .public)")
            // Board-Snapshot zieht nach, damit die Karte gleich umzieht.
            MainWindowController.shared?.boardStore.kickRefresh()
        }
        return success
    }

    // MARK: - Archiv

    /// Issue aus dem Archiv zurückholen und danach alles neu laden — erst
    /// dann liefert Jira wieder Transitions und Edit-Rechte.
    func restoreFromArchive() async {
        guard let client, let status = archiveStatus, status.isArchived, !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }
        actionError = nil
        do {
            try await client.unarchiveIssue(key: issueKey, ari: status.ari)
            Log.app.info("Issue \(self.issueKey, privacy: .public) aus dem Archiv geholt")
            archiveStatus = IssueArchiveStatus(ari: status.ari, isArchived: false,
                                               archivedOn: nil, archivedBy: nil)
            await refresh()
            if assignableUsers.isEmpty {
                assignableUsers = (try? await client.assignableUsers(issueKey: issueKey)) ?? []
            }
            MainWindowController.shared?.boardStore.kickRefresh()
        } catch {
            actionError = (error as? JiraError)?.userMessage ?? error.localizedDescription
        }
    }

    // MARK: - Feld-Edits

    func saveSummary(_ summary: String) async -> Bool {
        let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return await performEdit { client in
            try await client.editIssue(key: self.issueKey, fields: ["summary": trimmed])
        }
    }

    /// Rich-Text (Beschreibung, Testplan) als editierbares Markdown. Was
    /// Markdown nicht abbilden kann, steht als Pille im Text und kommt beim
    /// Speichern unverändert an seiner Stelle zurück.
    func markdownConversion(of document: ADFNode?) -> ADFMarkdownConversion {
        guard let document else {
            return ADFMarkdownConversion(markdown: "", kept: KeptADF())
        }
        return adfToMarkdown(document, siteBase: siteBaseURL)
    }

    func saveDescription(markdown: String, kept: KeptADF) async -> Bool {
        let doc = markdownToADFDoc(markdown, siteBaseURL: siteBaseURL, kept: kept)
        return await performEdit { client in
            try await client.editIssue(key: self.issueKey, fields: ["description": doc])
        }
    }

    /// Testplan speichern; leer → Feld leeren (die Karte verschwindet dann).
    func saveTestPlan(markdown: String, kept: KeptADF) async -> Bool {
        guard let fieldId = testPlanField?.id else { return false }
        let isEmpty = markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let value: Any = isEmpty
            ? NSNull()
            : markdownToADFDoc(markdown, siteBaseURL: siteBaseURL, kept: kept)
        return await performEdit { client in
            try await client.editIssue(key: self.issueKey, fields: [fieldId: value])
        }
    }

    func loadLinkTypes() async {
        guard linkTypes.isEmpty, let client else { return }
        linkTypes = (try? await client.issueLinkTypes()) ?? []
    }

    func loadProjectVersions() async {
        guard projectVersions.isEmpty, let client,
              let projectKey = detail?.fields.project?.key else { return }
        let loaded = ((try? await client.projectVersions(projectKey: projectKey)) ?? [])
            .filter { $0.archived != true }
        projectVersions = VersionDTO.sortedDescending(loaded)
    }

    /// Kataloge für die editierbaren Detail-Felder (Fix Version, Issue-Type,
    /// Components, Sprint) — einmalig pro Issue.
    func loadEditCatalogs() async {
        guard let projectKey = detail?.fields.project?.key else { return }
        await loadProjectVersions()
        if issueTypeOptions.isEmpty {
            issueTypeOptions = await CreateIssueService.shared.issueTypes(projectKey: projectKey)
        }
        if componentOptions.isEmpty {
            componentOptions = await CreateIssueService.shared.components(projectKey: projectKey)
        }
        await loadAvailableSprints(projectKey: projectKey)
    }

    /// Aktive + geplante Sprints der Boards des Projekts (Sprint-Auswahl).
    private func loadAvailableSprints(projectKey: String) async {
        guard availableSprints.isEmpty, let client else { return }
        var boards = MainWindowController.shared?.boardStore.boards
            .filter { $0.location?.projectKey == projectKey } ?? []
        if boards.isEmpty {
            boards = ((try? await client.allBoards()) ?? [])
                .filter { $0.location?.projectKey == projectKey }
        }
        var collected: [SprintDTO] = []
        var seen = Set<Int>()
        for board in boards.prefix(4) where board.type != "kanban" {
            let sprints = (try? await client.selectableSprints(boardId: board.id)) ?? []
            for sprint in sprints where seen.insert(sprint.id).inserted {
                collected.append(sprint)
            }
        }
        // Aktive vor geplanten, innerhalb gleicher Gruppe nach Name.
        availableSprints = collected.sorted { a, b in
            let ra = a.state == "active" ? 0 : 1
            let rb = b.state == "active" ? 0 : 1
            if ra != rb { return ra < rb }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    func loadAllLabels() async {
        guard allLabels.isEmpty, let client else { return }
        allLabels = ((try? await client.allLabels()) ?? []).sorted()
    }

    /// Labels komplett ersetzen (Add/Remove läuft über die volle Liste).
    func setLabels(_ labels: [String]) async -> Bool {
        await performEdit { client in
            try await client.editIssue(key: self.issueKey, fields: ["labels": labels])
        }
    }

    func setFixVersions(ids: [String]) async -> Bool {
        await performEdit { client in
            try await client.editIssue(key: self.issueKey,
                                       fields: ["fixVersions": ids.map { ["id": $0] }])
        }
    }

    func setAssignee(_ user: UserDTO?) async -> Bool {
        await performEdit { client in
            try await client.assignIssue(key: self.issueKey, accountId: user?.accountId)
        }
    }

    func setIssueType(id: String) async -> Bool {
        await performEdit { client in
            try await client.editIssue(key: self.issueKey, fields: ["issuetype": ["id": id]])
        }
    }

    func setComponents(ids: [String]) async -> Bool {
        await performEdit { client in
            try await client.editIssue(key: self.issueKey,
                                       fields: ["components": ids.map { ["id": $0] }])
        }
    }

    /// Team setzen/entfernen. Das Team-Feld ist ein Custom Field mit dynamischer
    /// ID; sein Wert ist die Team-ID (String). Detail-Refresh liest das Feld
    /// nicht mit, daher aktualisieren wir Name/ID hier direkt.
    func setTeam(_ team: CreateIssueService.TeamOption?) async -> Bool {
        guard let teamFieldId = CreateIssueService.shared.teamFieldId else {
            actionError = String(localized: "Team-Feld nicht gefunden.")
            return false
        }
        let ok = await performEdit { client in
            try await client.editIssue(key: self.issueKey,
                                       fields: [teamFieldId: team?.id ?? NSNull()])
        }
        if ok {
            teamId = team?.id
            teamName = team?.name
        }
        return ok
    }

    /// Sprint zuweisen (`nil` = Backlog). Läuft über die Agile-Endpoints statt
    /// editIssue — zuverlässiger fürs greenhopper-Feld.
    func setSprint(_ sprint: SprintDTO?) async -> Bool {
        guard let client else {
            actionError = String(localized: "Nicht mit Jira verbunden.")
            return false
        }
        guard !isArchived else {
            actionError = Self.archivedMessage
            return false
        }
        actionError = nil
        do {
            if let sprint {
                try await client.moveIssueToSprint(sprintId: sprint.id, issueKey: issueKey)
            } else {
                try await client.moveIssueToBacklog(issueKey: issueKey)
            }
            sprintId = sprint?.id
            sprintName = sprint?.name
            Log.app.info("Sprint \(self.issueKey, privacy: .public) → \(sprint?.name ?? "Backlog", privacy: .public)")
            MainWindowController.shared?.boardStore.kickRefresh()
            return true
        } catch {
            actionError = (error as? JiraError)?.userMessage ?? error.localizedDescription
            return false
        }
    }

    func setParent(key parentKey: String?) async -> Bool {
        await performEdit { client in
            let value: Any = parentKey.map { ["key": $0] as [String: Any] } ?? NSNull()
            try await client.editIssue(key: self.issueKey, fields: ["parent": value])
        }
    }

    /// `direction` bezieht sich auf die im Picker gewählte Beschriftung:
    /// `.outward` = die `outward`-Formulierung des Typs („blocks"), also
    /// „dieses Issue blockt das andere".
    ///
    /// Die Zuordnung auf Jiras `inwardIssue`/`outwardIssue` ist dabei
    /// kontraintuitiv — siehe `JiraClient.createIssueLink`: Die **inward**-Seite
    /// ist die aktive („A blocks B" ⇒ inward = A, outward = B).
    func addLink(typeName: String, direction: LinkDirection, otherKey: String) async -> Bool {
        await performEdit { client in
            switch direction {
            case .outward:
                try await client.createIssueLink(typeName: typeName,
                                                 inwardKey: self.issueKey, outwardKey: otherKey)
            case .inward:
                try await client.createIssueLink(typeName: typeName,
                                                 inwardKey: otherKey, outwardKey: self.issueKey)
            }
        }
    }

    func removeLink(id: String) async -> Bool {
        await performEdit { client in
            try await client.deleteIssueLink(id: id)
        }
    }

    enum LinkDirection { case inward, outward }

    /// Gemeinsames Muster aller Edits: ausführen, bei Erfolg still neu laden.
    private func performEdit(_ operation: (JiraClient) async throws -> Void) async -> Bool {
        guard let client else {
            actionError = String(localized: "Nicht mit Jira verbunden.")
            return false
        }
        guard !isArchived else {
            actionError = Self.archivedMessage
            return false
        }
        actionError = nil
        do {
            try await operation(client)
            await refresh()
            return true
        } catch {
            actionError = (error as? JiraError)?.userMessage ?? error.localizedDescription
            return false
        }
    }

    // MARK: - Kommentare

    /// Zuweisbare Personen per Server-Suche (für den Personen-Picker).
    func searchAssignableUsers(_ query: String) async -> [UserDTO] {
        guard let client else { return [] }
        return ((try? await client.assignableUsers(issueKey: issueKey, query: query, maxResults: 20)) ?? [])
            .filter { ($0.accountType ?? "atlassian") == "atlassian" && ($0.active ?? true) }
    }

    /// Service-Management-Projekt? Dann bietet das Kommentarfeld die Wahl
    /// zwischen interner Notiz und Antwort an Kunden.
    func isServiceDesk() async -> Bool {
        guard let client else { return false }
        return await KnownProjects.isServiceDesk(issueKey: issueKey, client: client)
    }

    func addComment(markdown: String, internalNote: Bool = false) async -> Bool {
        guard let client else {
            actionError = String(localized: "Nicht mit Jira verbunden.")
            return false
        }
        guard !isArchived else {
            actionError = Self.archivedMessage
            return false
        }
        actionError = nil
        do {
            let body = markdownToADFBody(markdown, siteBaseURL: siteBaseURL)
            let comment = try await client.addComment(issueKey: issueKey, adfBody: body,
                                                      internalNote: internalNote)
            comments.append(comment)
            return true
        } catch {
            actionError = (error as? JiraError)?.userMessage ?? error.localizedDescription
            return false
        }
    }

    // MARK: - Harvest-Zeiterfassung

    /// Summe meiner Harvest-Einträge zu diesem Issue. Zählt Einträge mit
    /// passender `external_reference` (von iJIRA/offiziellem Plugin) UND
    /// solche, deren Notes den Jira-Key enthalten — damit auch direkt in
    /// Harvest erfasste Zeit erscheint. 5-min-Cache (geteilt in HarvestState).
    func refreshLoggedTime(force: Bool = false) async {
        guard let harvest = HarvestState.shared, harvest.isConfigured,
              let issueId = detail?.id else { return }
        if !force, let fetchedAt = loggedTimeFetchedAt,
           Date().timeIntervalSince(fetchedAt) < 300 { return }
        guard let entries = await harvest.timeEntries(force: force) else { return }

        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: issueKey) + "\\b"
        let keyRegex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
        loggedHours = entries.filter { entry in
            if entry.externalReference?.id == issueId { return true }
            guard let notes = entry.notes, let keyRegex else { return false }
            let range = NSRange(notes.startIndex..., in: notes)
            return keyRegex.firstMatch(in: notes, range: range) != nil
        }.reduce(0) { $0 + ($1.hours ?? 0) }
        loggedTimeFetchedAt = Date()
        Log.app.info("Harvest: \(self.issueKey, privacy: .public) — \(self.loggedHours ?? 0, format: .fixed(precision: 2)) h geloggt")
    }

    /// Loggt `hours` auf das fest konfigurierte Harvest-Projekt/-Task.
    /// Notes = "KEY: Titel", verlinkt über external_reference.permalink.
    func logTime(hours: Double) async -> Bool {
        guard let harvest = HarvestState.shared, harvest.isConfigured,
              let harvestClient = harvest.client(),
              let projectId = harvest.projectId, let taskId = harvest.taskId,
              let detail else {
            actionError = String(localized: "Harvest ist nicht vollständig konfiguriert.")
            return false
        }
        isLoggingTime = true
        defer { isLoggingTime = false }
        actionError = nil

        let spentDate = AppTime.isoDay(Date())

        let projectKey = issueKey.components(separatedBy: "-").first ?? issueKey
        let notes = "\(issueKey): \(String(detail.fields.summary.prefix(200)))"
        var reference = ["id": detail.id, "group_id": projectKey]
        if let webURL { reference["permalink"] = webURL.absoluteString }

        do {
            let entry = try await harvestClient.createTimeEntry(
                projectId: projectId, taskId: taskId,
                spentDate: spentDate, hours: hours,
                notes: notes, externalReference: reference)
            harvest.noteLoggedEntry(entry)
            loggedHours = (loggedHours ?? 0) + hours
            Log.app.info("Harvest: \(hours, format: .fixed(precision: 2)) h auf \(self.issueKey, privacy: .public) geloggt")
            return true
        } catch {
            actionError = (error as? HarvestError)?.userMessage ?? error.localizedDescription
            return false
        }
    }

    // MARK: - Attachments

    /// Attachment zu einem ADF-Media-Knoten. Erst über den alt-Text
    /// (= Dateiname), sonst über die Media-UUID. Die UUID steht in keiner
    /// REST-Antwort und wird bei Bedarf einmalig je Anhang nachgeschlagen —
    /// bis dahin kommt nil, danach aktualisiert sich die View von selbst.
    func attachment(forMedia attrs: ADFAttrs?) -> AttachmentDTO? {
        if let alt = attrs?.alt, !alt.isEmpty,
           let match = attachments.first(where: { $0.filename == alt }) {
            return match
        }
        guard let mediaId = attrs?.id, !mediaId.isEmpty else { return nil }
        if let attachmentId = mediaAttachmentIds[mediaId] {
            return attachments.first { $0.id == attachmentId }
        }
        resolveMediaIds()
        return nil
    }

    /// Schlägt die Media-UUIDs aller noch nicht angefragten Anhänge nach
    /// (ein HEAD-Request je Anhang, parallel).
    private func resolveMediaIds() {
        let pending = attachments.filter { !mediaLookupsRequested.contains($0.id) }
        guard let client, !pending.isEmpty else { return }
        pending.forEach { mediaLookupsRequested.insert($0.id) }
        Task {
            await withTaskGroup(of: (String, String?).self) { group in
                for attachment in pending {
                    group.addTask {
                        (attachment.id, await client.mediaUUID(forAttachmentId: attachment.id))
                    }
                }
                for await (attachmentId, mediaId) in group {
                    if let mediaId {
                        mediaAttachmentIds[mediaId] = attachmentId
                    }
                }
            }
        }
    }

    /// Thumbnail liefern bzw. Laden anstoßen (Ergebnis landet observable in
    /// `thumbnails`, die View aktualisiert sich von selbst).
    func thumbnail(for attachment: AttachmentDTO) -> NSImage? {
        if let image = thumbnails[attachment.id] { return image }
        guard !thumbnailLoadsInFlight.contains(attachment.id),
              let client,
              let urlString = attachment.thumbnail ?? (attachment.isImage ? attachment.content : nil)
        else { return nil }
        thumbnailLoadsInFlight.insert(attachment.id)
        Task {
            if let data = try? await client.fetchData(from: urlString),
               let image = NSImage(data: data) {
                thumbnails[attachment.id] = image
            }
        }
        return nil
    }

    /// Lädt den Anhang in ein Temp-Verzeichnis und öffnet ihn mit der
    /// Standard-App (Vorschau, QuickTime, Numbers, …). Kennt macOS keine App
    /// für den Dateityp, zeigt der Finder die Datei.
    func openAttachment(_ attachment: AttachmentDTO) {
        withDownloadedAttachment(attachment) { file in
            if !NSWorkspace.shared.open(file) {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
        }
    }

    /// Lädt den Anhang in den Downloads-Ordner und zeigt ihn im Finder.
    /// Eine gleichnamige Datei wird nicht überschrieben („name 2.pdf").
    func saveAttachment(_ attachment: AttachmentDTO) {
        withDownloadedAttachment(attachment) { [weak self] file in
            let fm = FileManager.default
            guard let downloads = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return }
            let target = Self.uniqueURL(in: downloads, filename: Self.safeFilename(attachment.filename))
            do {
                try fm.copyItem(at: file, to: target)
                NSWorkspace.shared.activateFileViewerSelecting([target])
            } catch {
                self?.actionError = String(localized: "Anhang \(attachment.filename) konnte nicht gesichert werden.")
            }
        }
    }

    /// Gemeinsamer Download-Weg: einmal pro Anhang in den Temp-Cache, danach
    /// direkt aus dem Cache.
    private func withDownloadedAttachment(_ attachment: AttachmentDTO,
                                          then action: @escaping @MainActor (URL) -> Void) {
        guard let client, !openingAttachments.contains(attachment.id) else { return }
        openingAttachments.insert(attachment.id)
        Task {
            defer { openingAttachments.remove(attachment.id) }
            do {
                let dir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("iJIRA-Anhaenge", isDirectory: true)
                    .appendingPathComponent(attachment.id, isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                // Eigener Ordner je Anhang: Die Datei behält ihren echten
                // Namen (wichtig für „Sichern unter" in der Ziel-App).
                let file = dir.appendingPathComponent(Self.safeFilename(attachment.filename))
                if !FileManager.default.fileExists(atPath: file.path) {
                    let data = try await client.fetchData(from: attachment.content)
                    try data.write(to: file, options: .atomic)
                }
                action(file)
            } catch {
                Log.app.error("Anhang \(attachment.id, privacy: .public) nicht geladen: \(error, privacy: .public)")
                actionError = String(localized: "Anhang \(attachment.filename) konnte nicht geladen werden.")
            }
        }
    }

    /// Dateinamen aus Jira können „/" oder „:" enthalten — im Dateisystem
    /// wären das Pfadtrenner.
    private static func safeFilename(_ name: String) -> String {
        let cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Anhang" : cleaned
    }

    /// `name.pdf`, sonst `name 2.pdf`, `name 3.pdf`, … — wie der Finder.
    private static func uniqueURL(in directory: URL, filename: String) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(filename)
        let base = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        var counter = 2
        while fm.fileExists(atPath: candidate.path) {
            let name = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
            candidate = directory.appendingPathComponent(name)
            counter += 1
        }
        return candidate
    }

    /// Dateien (Drag & Drop) als Anhänge hochladen.
    func uploadFiles(_ urls: [URL]) async {
        guard let client, !urls.isEmpty else { return }
        guard !isArchived else {
            actionError = Self.archivedMessage
            return
        }
        isUploading = true
        defer { isUploading = false }
        actionError = nil

        let files = CommentMediaUpload.readFiles(urls)
        guard !files.isEmpty else {
            actionError = String(localized: "Keine lesbaren Dateien im Drop.")
            return
        }
        do {
            _ = try await client.uploadAttachments(issueKey: issueKey, files: files)
            await refresh()
        } catch {
            actionError = (error as? JiraError)?.userMessage ?? String(localized: "Upload fehlgeschlagen.")
        }
    }

    /// Drop in den Kommentar-Editor: als Anhänge hochladen und Tokens für
    /// den Entwurf liefern — beim Senden werden daraus eingebettete
    /// Media-Knoten (Bilder/Videos inline im Kommentar).
    func uploadFilesForComment(_ urls: [URL]) async -> [String] {
        guard let client, !urls.isEmpty else { return [] }
        guard !isArchived else {
            actionError = Self.archivedMessage
            return []
        }
        isUploading = true
        defer { isUploading = false }
        actionError = nil
        do {
            let tokens = try await CommentMediaUpload.uploadTokens(
                client: client, issueKey: issueKey, urls: urls)
            guard !tokens.isEmpty else {
                actionError = String(localized: "Keine lesbaren Dateien im Drop.")
                return []
            }
            // Anhang-Liste aktualisieren — darüber löst das eigene Rendering
            // die Media-Knoten (alt-Text → Anhang) auf.
            await refresh()
            return tokens
        } catch {
            actionError = (error as? JiraError)?.userMessage ?? String(localized: "Upload fehlgeschlagen.")
            return []
        }
    }
}
