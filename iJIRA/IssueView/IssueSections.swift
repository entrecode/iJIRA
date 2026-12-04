import AppKit
import SwiftUI

// MARK: - Titel (klick-editierbar)

struct IssueTitleSection: View {
    @Bindable var model: IssueDetailModel
    let detail: IssueDetailDTO

    @State private var isEditing = false
    @State private var draft = ""
    @State private var isSaving = false
    @State private var hovering = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if isEditing {
                TextField("Titel", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.title2.weight(.semibold))
                    .focused($focused)
                    .onSubmit { Task { await save() } }
                    .onExitCommand { isEditing = false }
                if isSaving {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Sichern") { Task { await save() } }
                        .controlSize(.small)
                }
            } else {
                Text(detail.fields.summary)
                    .font(.title2.weight(.semibold))
                    .textSelection(.enabled)
                Button {
                    draft = detail.fields.summary
                    isEditing = true
                    focused = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .opacity(hovering && !model.isArchived ? 1 : 0)
                .disabled(model.isArchived)
                .help("Titel bearbeiten")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onHover { hovering = $0 }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        if await model.saveSummary(draft) {
            isEditing = false
        }
    }
}

// MARK: - Meta (Assignee, Parent, Reporter)

struct IssueMetaSection: View {
    @Bindable var model: IssueDetailModel
    let detail: IssueDetailDTO

    @State private var showAssigneePicker = false
    @State private var showParentPicker = false
    @State private var showLabelsEditor = false
    @State private var showFixVersionsEditor = false
    @State private var showIssueTypePicker = false
    @State private var showComponentsPicker = false
    @State private var showTeamPicker = false
    @State private var showSprintPicker = false

    var body: some View {
        SectionCard(title: String(localized: "Details", comment: "Kartentitel in der Issue-Ansicht"),
                    systemImage: "list.bullet.rectangle") {
            // Zwei Spalten: links Personen/Hierarchie, rechts Klassifizierung.
            Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 10) {
                GridRow {
                    metaLabel("Assignee")
                    assigneeChip
                    metaLabel("Issue-Type")
                    issueTypeChip
                }
                GridRow {
                    metaLabel("Reporter")
                    reporterValue
                    metaLabel("Components")
                    componentsChip
                }
                GridRow {
                    metaLabel("Parent")
                    parentChip
                    metaLabel("Labels")
                    labelsChip
                }
                GridRow {
                    metaLabel("Team")
                    teamChip
                    metaLabel("Fix Version")
                    fixVersionsChip
                }
                GridRow {
                    metaLabel("Sprint")
                    sprintChip
                }
            }
        }
        .task(id: detail.key) { await model.loadEditCatalogs() }
    }

    /// Dezenter Auf-/Ab-Pfeil, der ein Feld als editierbar kennzeichnet —
    /// bei archivierten Issues ausgeblendet (nichts editierbar).
    private var editChevron: some View {
        Image(systemName: "chevron.up.chevron.down")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .opacity(model.isArchived ? 0 : 1)
    }

    // MARK: Issue-Type (editierbar)

    private var issueTypeChip: some View {
        Button {
            showIssueTypePicker = true
        } label: {
            HStack(spacing: 5) {
                IssueTypeIcon(type: detail.fields.issuetype)
                Text(detail.fields.issuetype?.name ?? "—").font(.callout)
                Spacer(minLength: 4)
                editChevron
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isArchived)
        .help("Issue-Type ändern")
        .popover(isPresented: $showIssueTypePicker, arrowEdge: .bottom) {
            OptionsPopover(
                items: model.issueTypeOptions.map { .init(id: $0.id, label: $0.name) },
                selectedIds: detail.fields.issuetype?.id.map { [$0] } ?? [],
                emptyLabel: "Lädt …"
            ) { id in
                if let id { Task { _ = await model.setIssueType(id: id) } }
            }
        }
    }

    // MARK: Components (editierbar, Mehrfachauswahl)

    private var componentsChip: some View {
        Button {
            showComponentsPicker = true
        } label: {
            HStack(spacing: 6) {
                valueLabel(detail.fields.components?.map(\.name).joined(separator: ", "))
                Spacer(minLength: 4)
                editChevron
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isArchived)
        .help("Components ändern")
        .popover(isPresented: $showComponentsPicker, arrowEdge: .bottom) {
            OptionsPopover(
                items: model.componentOptions.map { .init(id: $0.id, label: $0.name) },
                selectedIds: currentComponentIds,
                multiSelect: true,
                emptyLabel: "Keine Komponenten im Projekt"
            ) { id in
                guard let id,
                      let component = model.componentOptions.first(where: { $0.id == id })
                else { return }
                Task { await toggleComponent(component) }
            }
        }
    }

    private var currentComponentIds: Set<String> {
        Set((detail.fields.components ?? []).map(\.id))
    }

    private func toggleComponent(_ component: ProjectComponentDTO) async {
        var ids = currentComponentIds
        if ids.contains(component.id) {
            ids.remove(component.id)
        } else {
            ids.insert(component.id)
        }
        _ = await model.setComponents(ids: Array(ids))
    }

    // MARK: Team (editierbar)

    private var teamChip: some View {
        Button {
            showTeamPicker = true
        } label: {
            HStack(spacing: 6) {
                valueLabel(model.teamName)
                Spacer(minLength: 4)
                editChevron
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isArchived)
        .help("Team ändern")
        .popover(isPresented: $showTeamPicker, arrowEdge: .bottom) {
            OptionsPopover(
                items: model.teamOptions.map { .init(id: $0.id, label: $0.name) },
                selectedIds: model.teamId.map { [$0] } ?? [],
                clearLabel: String(localized: "Kein Team"),
                emptyLabel: "Keine Teams verfügbar"
            ) { id in
                let team = model.teamOptions.first { $0.id == id }
                Task { _ = await model.setTeam(team) }
            }
        }
    }

    // MARK: Sprint (editierbar)

    private var sprintChip: some View {
        Button {
            showSprintPicker = true
        } label: {
            HStack(spacing: 6) {
                valueLabel(model.sprintName)
                Spacer(minLength: 4)
                editChevron
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isArchived)
        .help("Sprint ändern")
        .popover(isPresented: $showSprintPicker, arrowEdge: .bottom) {
            OptionsPopover(
                items: model.availableSprints.map { .init(id: String($0.id), label: sprintLabel($0)) },
                selectedIds: model.sprintId.map { [String($0)] } ?? [],
                clearLabel: String(localized: "Kein Sprint (Backlog)"),
                emptyLabel: "Keine Sprints verfügbar"
            ) { idString in
                let sprint = idString.flatMap { id in
                    model.availableSprints.first { String($0.id) == id }
                }
                Task { _ = await model.setSprint(sprint) }
            }
        }
    }

    private func sprintLabel(_ sprint: SprintDTO) -> String {
        sprint.state == "future" ? String(localized: "\(sprint.name) (geplant)") : sprint.name
    }

    // MARK: Labels (editierbar)

    private var labelsChip: some View {
        Button {
            showLabelsEditor = true
        } label: {
            HStack(spacing: 6) {
                valueLabel(detail.fields.labels?.joined(separator: ", "))
                Spacer(minLength: 4)
                editChevron
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isArchived)
        .help("Labels bearbeiten")
        .popover(isPresented: $showLabelsEditor, arrowEdge: .bottom) {
            LabelsEditorView(model: model)
        }
    }

    // MARK: Fix Version (editierbar, Tippsuche wie Labels)

    private var fixVersionsChip: some View {
        Button {
            showFixVersionsEditor = true
        } label: {
            HStack(spacing: 6) {
                valueLabel(detail.fields.fixVersions?.compactMap(\.name).joined(separator: ", "))
                Spacer(minLength: 4)
                editChevron
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isArchived)
        .help("Fix Version bearbeiten")
        .popover(isPresented: $showFixVersionsEditor, arrowEdge: .bottom) {
            FixVersionsEditorView(model: model)
        }
    }

    private func metaLabel(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.leading)
            .frame(minWidth: 70, alignment: .leading)
    }

    /// Reiner Wert-Text mit „—"-Platzhalter (ohne Breiten-Frame — der Chip
    /// setzt Layout/Spacer selbst, damit der Pfeil einheitlich rechts sitzt).
    @ViewBuilder
    private func valueLabel(_ text: String?) -> some View {
        if let text, !text.isEmpty {
            Text(text)
                .font(.callout)
                .lineLimit(2)
        } else {
            Text(verbatim: "—")
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
    }

    @ViewBuilder
    private var reporterValue: some View {
        if let reporter = detail.fields.reporter {
            UserLabel(user: reporter)
        } else {
            Text(verbatim: "—").font(.callout).foregroundStyle(.tertiary)
        }
    }

    private var assigneeChip: some View {
        Button {
            showAssigneePicker = true
        } label: {
            HStack(spacing: 6) {
                if let assignee = detail.fields.assignee {
                    UserLabel(user: assignee)
                } else {
                    Text("Nicht zugewiesen").font(.callout).foregroundStyle(.tertiary)
                }
                Spacer(minLength: 4)
                editChevron
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isArchived)
        .popover(isPresented: $showAssigneePicker, arrowEdge: .bottom) {
            PersonPickerView(
                users: model.assignableUsers.isEmpty ? model.directory.users : model.assignableUsers,
                allowUnassign: true,
                currentAccountId: detail.fields.assignee?.accountId,
                myAccountId: model.myAccountId,
                search: { await model.searchAssignableUsers($0) }
            ) { user in
                showAssigneePicker = false
                Task { await model.setAssignee(user) }
            }
        }
    }

    @ViewBuilder
    private var parentChip: some View {
        HStack(spacing: 6) {
            if let parent = detail.fields.parent {
                Button {
                    IssueWindowManager.shared.open(issueKey: parent.key)
                } label: {
                    HStack(spacing: 6) {
                        Text(parent.key)
                            .font(.system(.callout, design: .monospaced).weight(.medium))
                            .foregroundStyle(.tint)
                        if let summary = parent.fields?.summary {
                            Text(summary).font(.callout).lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Parent öffnen")
            } else {
                Text("Kein Parent").font(.callout).foregroundStyle(.tertiary)
            }
            Spacer(minLength: 4)
            Button {
                showParentPicker = true
            } label: {
                editChevron
            }
            .buttonStyle(.plain)
            .disabled(model.isArchived)
            .help("Parent ändern")
            .popover(isPresented: $showParentPicker, arrowEdge: .bottom) {
                IssueSuggestionPicker(
                    prompt: "Epic/Parent suchen …",
                    removeLabel: detail.fields.parent != nil ? String(localized: "Parent entfernen") : nil
                ) { key in
                    showParentPicker = false
                    Task { await model.setParent(key: key) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct UserLabel: View {
    let user: UserDTO

    var body: some View {
        HStack(spacing: 6) {
            AvatarView(url: user.avatar48.flatMap { URL(string: $0) }, kind: .comment, size: 20)
            Text(user.displayName ?? "?").font(.callout)
        }
    }
}

// MARK: - Fokus nach Popover-Präsentation

extension View {
    /// Fokussiert das Feld erst, wenn die Popover-Präsentation abgeschlossen
    /// ist (`NSPopover.didShowNotification`) — nicht per `onAppear` +
    /// `DispatchQueue.main.async`: Das ist ein Race. Läuft der Fokus-Block
    /// zwischen Content-Aufbau und `showRelativeToRect`, hängt das Textsystem
    /// seine out-of-process gehostete Kandidatenlisten-View (NSRemoteView) ins
    /// noch unsichtbare Fenster, und deren Exception beim Window-Ordering macht
    /// AppKit fatal (+[NSApplication _crashOnException:], Crash vom 05.08.2026).
    /// Das Notification-Objekt wird bewusst nicht gefiltert: Der Empfänger lebt
    /// nur, solange der Popover-Content existiert, und pro Interaktion ist nur
    /// ein Popover offen.
    func focusOnPopoverDidShow(_ focused: FocusState<Bool>.Binding) -> some View {
        onReceive(NotificationCenter.default.publisher(for: NSPopover.didShowNotification)) { _ in
            // Nicht synchron setzen: ohne Einblend-Animation trifft die
            // Notification noch im Präsentations-Pass ein.
            DispatchQueue.main.async { focused.wrappedValue = true }
        }
    }
}

// MARK: - Auswahl-Popover (wiederverwendbar)

/// Einfach-/Mehrfachauswahl im Popover — dieselbe Optik für alle Detail-
/// Dropdowns (bewusst statt `Menu`, dessen borderlessButton-Stil einen
/// eigenen Indikator vor dem Label rendert).
struct OptionsPopover: View {
    struct Item: Identifiable {
        let id: String
        let label: String
        var icon: String? = nil
    }

    let items: [Item]
    let selectedIds: Set<String>
    var multiSelect: Bool = false
    /// „Nichts/entfernen"-Eintrag ganz oben (löst onChoose(nil) aus).
    var clearLabel: String? = nil
    var emptyLabel: LocalizedStringKey = "Keine Optionen"
    /// id der Auswahl bzw. nil für den Clear-Eintrag. Bei Mehrfachauswahl
    /// bleibt das Popover offen.
    let onChoose: (String?) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let clearLabel {
                    row(label: clearLabel, icon: "xmark", selected: false) {
                        onChoose(nil)
                        if !multiSelect { dismiss() }
                    }
                    Divider()
                }
                if items.isEmpty {
                    Text(emptyLabel)
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                ForEach(items) { item in
                    row(label: item.label, icon: item.icon,
                        selected: selectedIds.contains(item.id)) {
                        onChoose(item.id)
                        if !multiSelect { dismiss() }
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .frame(width: 260)
        .frame(maxHeight: 320)
    }

    private func row(label: String, icon: String?, selected: Bool,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: selected ? "checkmark" : (icon ?? "circle"))
                    .font(.caption)
                    .frame(width: 16)
                    .opacity(selected ? 1 : (icon != nil ? 0.7 : 0))
                Text(label).font(.callout)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Labels-Editor (Popover)

/// Labels bearbeiten: aktuelle als entfernbare Chips, neue per Textfeld
/// (mit Vorschlägen aus allen Site-Labels). Änderungen werden sofort gespeichert.
struct LabelsEditorView: View {
    @Bindable var model: IssueDetailModel

    @State private var input = ""
    @FocusState private var focused: Bool

    private var current: [String] { model.detail?.fields.labels ?? [] }

    private var suggestions: [String] {
        let query = input.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return [] }
        return model.allLabels
            .filter { $0.lowercased().contains(query) && !current.contains($0) }
            .prefix(6)
            .map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if current.isEmpty {
                Text("Keine Labels")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                FlowLayoutLite(spacing: 6) {
                    ForEach(current, id: \.self) { label in
                        HStack(spacing: 4) {
                            Text(label).font(.callout)
                            Button {
                                Task { _ = await model.setLabels(current.filter { $0 != label }) }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.quaternary.opacity(0.4), in: Capsule())
                    }
                }
            }

            TextField("Label hinzufügen … (⏎)", text: $input)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { add(input) }

            if !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button {
                            add(suggestion)
                        } label: {
                            Text(suggestion)
                                .font(.callout)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(.quaternary.opacity(0.2), in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(12)
        .frame(width: 300)
        .focusOnPopoverDidShow($focused)
        .task { await model.loadAllLabels() }
    }

    private func add(_ raw: String) {
        // Jira-Labels dürfen keine Leerzeichen enthalten.
        let label = raw.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "-")
        guard !label.isEmpty, !current.contains(label) else { return }
        input = ""
        Task { _ = await model.setLabels(current + [label]) }
    }
}

// MARK: - Fix-Version-Editor (Popover)

/// Fix Versions bearbeiten: gesetzte als entfernbare Chips, Hinzufügen per
/// Tippsuche über die Projekt-Versionen — Vorschläge absteigend sortiert
/// (höchste Version zuerst). Änderungen speichern sofort.
struct FixVersionsEditorView: View {
    @Bindable var model: IssueDetailModel

    @State private var input = ""
    @FocusState private var focused: Bool

    private var current: [FixVersionDTO] { model.detail?.fields.fixVersions ?? [] }
    private var currentIds: Set<String> { Set(current.compactMap(\.id)) }

    /// Projekt-Versionen sind im Model bereits absteigend sortiert.
    private var suggestions: [VersionDTO] {
        let query = input.trimmingCharacters(in: .whitespaces).lowercased()
        return model.projectVersions
            .filter { !currentIds.contains($0.id) }
            .filter { query.isEmpty || $0.name.lowercased().contains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if current.isEmpty {
                Text("Keine Fix Version")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                FlowLayoutLite(spacing: 6) {
                    ForEach(current.compactMap(\.id), id: \.self) { id in
                        HStack(spacing: 4) {
                            Text(current.first { $0.id == id }?.name ?? id)
                                .font(.callout)
                            Button {
                                Task {
                                    _ = await model.setFixVersions(
                                        ids: Array(currentIds.subtracting([id])))
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.quaternary.opacity(0.4), in: Capsule())
                    }
                }
            }

            TextField("Version suchen … (⏎ = erste)", text: $input)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit {
                    if let first = suggestions.first { add(first) }
                }

            if suggestions.isEmpty {
                Text(model.projectVersions.isEmpty
                     ? String(localized: "Keine Versionen im Projekt")
                     : String(localized: "Keine Treffer"))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions.prefix(30)) { version in
                            Button {
                                add(version)
                            } label: {
                                HStack(spacing: 6) {
                                    Text(version.name).font(.callout)
                                    if version.released == true {
                                        Text("released")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 220)
                .background(.quaternary.opacity(0.2), in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(12)
        .frame(width: 300)
        .focusOnPopoverDidShow($focused)
        .task { await model.loadProjectVersions() }
    }

    private func add(_ version: VersionDTO) {
        input = ""
        Task {
            _ = await model.setFixVersions(ids: Array(currentIds.union([version.id])))
        }
    }
}

// MARK: - Personen-Auswahl (Popover)

/// Mac-typische Personenauswahl: Suchfeld oben, gefilterte Liste, Klick wählt.
struct PersonPickerView: View {
    let users: [UserDTO]
    let allowUnassign: Bool
    var currentAccountId: String?
    var myAccountId: String?
    /// Server-Suche, wenn die mitgegebene Liste kaum Treffer hat (große
    /// Firmen: Jira liefert nicht alle zuweisbaren Personen auf einmal).
    var search: ((String) async -> [UserDTO])? = nil
    let onSelect: (UserDTO?) -> Void

    @State private var query = ""
    @State private var found: [UserDTO] = []
    @FocusState private var focused: Bool

    private var filtered: [UserDTO] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return users }
        let local = users.filter { ($0.displayName ?? "").lowercased().contains(q) }
        let localIds = Set(local.map(\.accountId))
        let remote = found.filter {
            !localIds.contains($0.accountId) && ($0.displayName ?? "").lowercased().contains(q)
        }
        return local + remote
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Person suchen …", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .padding(8)
                .onSubmit {
                    if let first = filtered.first { onSelect(first) }
                }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if allowUnassign, query.isEmpty {
                        row(icon: "person.slash", text: "Nicht zugewiesen") { onSelect(nil) }
                        if let mine = users.first(where: { $0.accountId == myAccountId }) {
                            row(icon: "person.crop.circle.badge.checkmark", text: "Mir zuweisen") {
                                onSelect(mine)
                            }
                        }
                        Divider()
                    }
                    ForEach(filtered) { user in
                        Button {
                            onSelect(user)
                        } label: {
                            HStack(spacing: 8) {
                                AvatarView(url: user.avatar48.flatMap { URL(string: $0) },
                                           kind: .comment, size: 22)
                                Text(user.displayName ?? "?").font(.callout)
                                Spacer()
                                if user.accountId == currentAccountId {
                                    Image(systemName: "checkmark").font(.caption)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(width: 260, height: 320)
        .focusOnPopoverDidShow($focused)
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespaces)
            guard let search, q.count >= 2, filtered.count < 5 else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let results = await search(q)
            let known = Set(found.map(\.accountId))
            found += results.filter { !known.contains($0.accountId) }
        }
    }

    private func row(icon: String, text: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).frame(width: 22)
                Text(text).font(.callout)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Issue-Auswahl (Popover mit Picker-Vorschlägen)

struct IssueSuggestionPicker: View {
    let prompt: LocalizedStringKey
    var removeLabel: String? = nil
    /// Aufruf mit Key — oder nil für „entfernen".
    let onSelect: (String?) -> Void

    @State private var query = ""
    @State private var suggestions: [IssuePickerResponse.Suggestion] = []
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            TextField(prompt, text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .padding(8)
                .onSubmit {
                    if let key = JiraKeyParser.directKey(from: query) {
                        onSelect(key)
                    } else if let first = suggestions.first {
                        onSelect(first.key)
                    }
                }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let removeLabel, query.isEmpty {
                        Button {
                            onSelect(nil)
                        } label: {
                            Label(removeLabel, systemImage: "xmark.circle")
                                .font(.callout)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                    ForEach(suggestions) { suggestion in
                        Button {
                            onSelect(suggestion.key)
                        } label: {
                            HStack(spacing: 6) {
                                Text(suggestion.key)
                                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(.tint)
                                Text(suggestion.summaryText ?? "")
                                    .font(.callout)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(width: 320, height: 300)
        .focusOnPopoverDidShow($focused)
        .onChange(of: query) { _, newValue in
            searchTask?.cancel()
            let trimmed = newValue.trimmingCharacters(in: .whitespaces)
            guard trimmed.count >= 2 else {
                suggestions = []
                return
            }
            searchTask = Task {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled,
                      let client = IssueWindowManager.shared.appState.currentClient() else { return }
                let found = (try? await client.issuePicker(query: trimmed)) ?? []
                if !Task.isCancelled { suggestions = found }
            }
        }
    }
}

// MARK: - Beschreibung & Testplan (editierbar)

/// Beschreibung — mit „+ Testplan" daneben, solange das Testplan-Feld leer ist.
struct IssueDescriptionSection: View {
    @Bindable var model: IssueDetailModel
    let detail: IssueDetailDTO
    /// „+ Testplan" gedrückt: Testplan-Karte direkt im Editor öffnen.
    var onAddTestPlan: (() -> Void)? = nil

    var body: some View {
        IssueRichTextSection(
            model: model,
            title: String(localized: "Beschreibung"),
            systemImage: "text.alignleft",
            document: detail.fields.description,
            emptyText: "Keine Beschreibung",
            save: { markdown, kept in
                await model.saveDescription(markdown: markdown, kept: kept)
            }
        ) {
            if let onAddTestPlan, let field = model.testPlanField {
                Button(action: onAddTestPlan) {
                    Label(field.name ?? String(localized: "Testplan"), systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(model.isArchived)
                .help("\(field.name ?? String(localized: "Testplan")) hinzufügen")
            }
        }
    }
}

/// Testplan-/Testanweisungs-Feld als eigene Karte; Titel = Jira-Feldname.
struct IssueTestPlanSection: View {
    @Bindable var model: IssueDetailModel
    /// Über „+ Testplan" geöffnet → gleich im Editor starten.
    var startsEditing = false
    var onEditingEnded: (() -> Void)? = nil

    var body: some View {
        IssueRichTextSection(
            model: model,
            title: model.testPlanField?.name ?? String(localized: "Testplan"),
            systemImage: "checklist",
            document: model.testPlan,
            emptyText: "Kein Testplan",
            startsEditing: startsEditing,
            onEditingEnded: onEditingEnded,
            save: { markdown, kept in
                await model.saveTestPlan(markdown: markdown, kept: kept)
            }
        ) {
            EmptyView()
        }
    }
}

/// Karte für ein Rich-Text-Feld (ADF): Anzeige mit Bildern/Anhängen, Bearbeiten
/// als Markdown mit Mentions. Was Markdown nicht abbilden kann, steht als
/// graue Pille im Text und bleibt beim Speichern unverändert an seiner Stelle.
struct IssueRichTextSection<Accessory: View>: View {
    @Bindable var model: IssueDetailModel
    let title: String
    let systemImage: String
    let document: ADFNode?
    let emptyText: LocalizedStringKey
    var startsEditing = false
    var onEditingEnded: (() -> Void)? = nil
    let save: (String, KeptADF) async -> Bool
    /// Zusätzliche Knöpfe neben „Bearbeiten".
    @ViewBuilder var accessory: Accessory

    @State private var isEditing = false
    @State private var draft = ""
    @State private var kept = KeptADF()
    @State private var isSaving = false
    @State private var mentionQuery: String?
    @State private var editorController = MarkdownEditorController()

    var body: some View {
        SectionCard(title: title, systemImage: systemImage) {
            if isEditing {
                editor
            } else {
                display
            }
        }
        .onAppear {
            if startsEditing, !isEditing { startEditing() }
        }
    }

    @ViewBuilder
    private var display: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let document {
                ADFContentView(
                    document: document,
                    resolveAttachment: { model.attachment(forMedia: $0) },
                    thumbnail: { model.thumbnail(for: $0) },
                    onOpenAttachment: { model.openAttachment($0) },
                    onSaveAttachment: { model.saveAttachment($0) })
            } else {
                Text(emptyText)
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            }
            HStack(spacing: 12) {
                Button {
                    startEditing()
                } label: {
                    Label("Bearbeiten", systemImage: "pencil")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(model.isArchived)
                accessory
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 6) {
            GrowingMarkdownEditor(text: $draft,
                                  controller: editorController,
                                  onMentionQuery: { mentionQuery = $0 },
                                  minHeight: 140,
                                  maxHeight: 600)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.5),
                            in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary, lineWidth: 1))
            MentionSuggestionsRow(directory: model.directory,
                                  query: mentionQuery,
                                  controller: editorController)
            if !kept.nodes.isEmpty {
                Label("Graue Elemente bleiben unverändert erhalten. Verschieben und Löschen geht hier, ändern nur in Jira.",
                      systemImage: "puzzlepiece")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("Formatierung: **fett** *kursiv* `code` ``` # Liste - @Name KEY-123")
                    .font(.caption2)
                    .foregroundStyle(.quaternary)
                    .lineLimit(1)
                Spacer()
                Button("Abbrechen") { endEditing() }
                    .controlSize(.small)
                if isSaving {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Sichern") { Task { await commit() } }
                        .controlSize(.small)
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
        }
    }

    private func startEditing() {
        let conversion = model.markdownConversion(of: document)
        draft = conversion.markdown
        kept = conversion.kept
        isEditing = true
    }

    private func endEditing() {
        isEditing = false
        onEditingEnded?()
    }

    private func commit() async {
        isSaving = true
        defer { isSaving = false }
        if await save(draft, kept) {
            endEditing()
        }
    }
}

// MARK: - Mention-Vorschläge

/// Vorschlagszeile unter einem Editor, sobald hinter „@" getippt wird.
/// Klick fügt das Mention-Token an der Cursor-Position ein.
struct MentionSuggestionsRow: View {
    let directory: UserDirectory
    let query: String?
    let controller: MarkdownEditorController

    var body: some View {
        suggestions
            .task(id: query) {
                guard let query, !query.isEmpty else { return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                await directory.lookUp(query)
            }
    }

    @ViewBuilder
    private var suggestions: some View {
        if let query {
            let matches = directory.matching(query).prefix(5)
            if !matches.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(matches)) { user in
                        Button {
                            controller.insertMention(user)
                        } label: {
                            HStack(spacing: 5) {
                                AvatarView(url: user.avatar48.flatMap { URL(string: $0) },
                                           kind: .comment, size: 18)
                                Text(user.displayName ?? "?")
                                    .font(.caption)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.quaternary.opacity(0.4), in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Anhänge

struct IssueAttachmentsSection: View {
    @Bindable var model: IssueDetailModel

    var body: some View {
        SectionCard(title: String(localized: "Anhänge (\(model.attachments.count))"), systemImage: "paperclip") {
            FlowLayoutLite(spacing: 8) {
                ForEach(model.attachments) { attachment in
                    AttachmentTile(attachment: attachment,
                                   image: model.thumbnail(for: attachment),
                                   onOpen: { model.openAttachment(attachment) },
                                   onSave: { model.saveAttachment(attachment) })
                        .overlay(alignment: .topTrailing) {
                            if model.openingAttachments.contains(attachment.id) {
                                ProgressView().controlSize(.small).padding(4)
                            }
                        }
                }
            }
        }
    }
}

// MARK: - Untergeordnete Vorgänge (Epic-Kinder, Sub-Tasks)

/// Was unter diesem Issue hängt: bei einem Epic die enthaltenen Vorgänge, bei
/// einer Story die Sub-Tasks. Beides kommt aus derselben Abfrage
/// (`JiraClient.childIssues`). Die Sektion erscheint nur, wenn es Kinder gibt.
struct IssueChildrenSection: View {
    @Bindable var model: IssueDetailModel

    var body: some View {
        SectionCard(title: String(localized: "Untergeordnete Vorgänge (\(model.children.count))"),
                    systemImage: "list.bullet.indent") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(model.children) { child in
                    ChildRow(issue: child)
                }
            }
        }
    }
}

private struct ChildRow: View {
    let issue: BoardIssueDTO

    @State private var hovering = false

    var body: some View {
        Button {
            IssueWindowManager.shared.open(issueKey: issue.key)
        } label: {
            HStack(spacing: 8) {
                IssueTypeIcon(type: issue.fields.issuetype)
                Text(issue.key)
                    .font(.system(.callout, design: .monospaced).weight(.medium))
                    .foregroundStyle(.tint)
                Text(issue.fields.summary)
                    .font(.callout)
                    .lineLimit(1)
                Spacer(minLength: 0)
                // Der Board-DTO trägt den Status mit optionalem Namen; das
                // Badge will einen sicheren — deshalb hier umgesetzt.
                if let status = issue.fields.status, let name = status.name {
                    StatusBadge(status: StatusDTO(name: name,
                                                  statusCategory: status.statusCategory))
                }
            }
            .contentShape(Rectangle())
            .background(hovering ? Color.primary.opacity(0.04) : .clear)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .linkCursor()
        .help("\(issue.key) öffnen")
    }
}

// MARK: - Verlinkte Vorgänge (editierbar)

struct IssueLinksSection: View {
    @Bindable var model: IssueDetailModel
    let detail: IssueDetailDTO

    var body: some View {
        SectionCard(title: String(localized: "Verlinkte Vorgänge"), systemImage: "link") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(detail.fields.issuelinks ?? []) { link in
                    if let other = link.other {
                        LinkRow(model: model, link: link, other: other)
                    }
                }
                AddLinkButton(model: model)
            }
        }
    }
}

private struct LinkRow: View {
    @Bindable var model: IssueDetailModel
    let link: IssueLinkDTO
    let other: (issue: LinkedIssueDTO, label: String)

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Text(other.label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(minWidth: 90, alignment: .leading)
            Button {
                IssueWindowManager.shared.open(issueKey: other.issue.key)
            } label: {
                HStack(spacing: 6) {
                    Text(other.issue.key)
                        .font(.system(.callout, design: .monospaced).weight(.medium))
                        .foregroundStyle(.tint)
                    Text(other.issue.fields?.summary ?? "")
                        .font(.callout)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .linkCursor()
            Spacer(minLength: 0)
            if let status = other.issue.fields?.status {
                StatusBadge(status: status)
            }
            Button {
                Task { await model.removeLink(id: link.id) }
            } label: {
                Image(systemName: "minus.circle")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .opacity(hovering && !model.isArchived ? 1 : 0)
            .disabled(model.isArchived)
            .help("Verknüpfung entfernen")
        }
        .onHover { hovering = $0 }
    }
}

/// „Verknüpfung hinzufügen": Link-Typ (mit Richtung) wählen + Issue suchen.
private struct AddLinkButton: View {
    @Bindable var model: IssueDetailModel

    @State private var showPopover = false
    @State private var selectedOption: LinkOption?

    struct LinkOption: Identifiable, Hashable {
        let typeName: String
        let label: String
        let direction: IssueDetailModel.LinkDirection
        var id: String { typeName + label }
        static func == (lhs: LinkOption, rhs: LinkOption) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    private var options: [LinkOption] {
        model.linkTypes.flatMap { type -> [LinkOption] in
            guard let name = type.name else { return [] }
            var result: [LinkOption] = []
            // Label „blocks" ⇒ dieses Issue blockt das andere. Auf welche Seite
            // des Link-Objekts das führt, klärt `IssueDetailModel.addLink`.
            if let outward = type.outward {
                result.append(LinkOption(typeName: name, label: outward, direction: .outward))
            }
            if let inward = type.inward, inward != type.outward {
                result.append(LinkOption(typeName: name, label: inward, direction: .inward))
            }
            return result
        }
    }

    var body: some View {
        Button {
            showPopover = true
            Task { await model.loadLinkTypes() }
        } label: {
            Label("Verknüpfung hinzufügen", systemImage: "plus")
                .font(.caption)
        }
        .buttonStyle(.borderless)
        .disabled(model.isArchived)
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            VStack(spacing: 8) {
                Picker("Beziehung", selection: $selectedOption) {
                    Text("Beziehung wählen …").tag(LinkOption?.none)
                    ForEach(options) { option in
                        Text("\(model.issueKey) \(option.label) …").tag(Optional(option))
                    }
                }
                .labelsHidden()
                .padding(.horizontal, 8)
                .padding(.top, 8)

                IssueSuggestionPicker(prompt: "Issue suchen …") { key in
                    guard let key, let option = selectedOption else { return }
                    showPopover = false
                    Task {
                        await model.addLink(typeName: option.typeName,
                                            direction: option.direction,
                                            otherKey: key)
                    }
                }
                .disabled(selectedOption == nil)
                .opacity(selectedOption == nil ? 0.5 : 1)
            }
            .frame(width: 336)
            .padding(.bottom, 4)
        }
    }
}

// MARK: - Kommentare

struct IssueCommentsSection: View {
    @Bindable var model: IssueDetailModel

    /// Entwurf liegt session-weit pro Issue (überlebt das Verlassen des Issues).
    private var draft: String {
        get { CommentDrafts.shared[model.issueKey] }
        nonmutating set { CommentDrafts.shared[model.issueKey] = newValue }
    }
    private var draftBinding: Binding<String> {
        let key = model.issueKey
        return Binding(get: { CommentDrafts.shared[key] },
                       set: { CommentDrafts.shared[key] = $0 })
    }

    @State private var isSending = false
    @State private var mentionQuery: String?
    @State private var editorController = MarkdownEditorController()
    @State private var isServiceDesk = false
    @State private var internalNote = true

    var body: some View {
        SectionCard(title: String(localized: "Kommentare (\(model.comments.count))"), systemImage: "text.bubble") {
            VStack(alignment: .leading, spacing: 14) {
                if model.comments.isEmpty {
                    Text("Noch keine Kommentare")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                }
                ForEach(model.comments, id: \.id) { comment in
                    CommentRow(model: model, comment: comment)
                }
                composer
                    .disabled(model.isArchived)
                    .opacity(model.isArchived ? 0.5 : 1)
            }
        }
        .task(id: model.issueKey) {
            internalNote = true
            isServiceDesk = await model.isServiceDesk()
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            ZStack(alignment: .topLeading) {
                GrowingMarkdownEditor(text: draftBinding,
                                      controller: editorController,
                                      onMentionQuery: { mentionQuery = $0 },
                                      onFileDrop: { urls in Task { await uploadDrop(urls) } },
                                      minHeight: 76,
                                      maxHeight: 420)
                if model.isArchived {
                    Text("Archivierte Issues können nicht kommentiert werden.")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                } else if draft.isEmpty {
                    Text("Kommentieren… (`code`, **fett**, *kursiv*, @Name, ABC-123, Bild/Datei hierher ziehen)")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }
            }
            MentionSuggestionsRow(directory: model.directory,
                                  query: mentionQuery,
                                  controller: editorController)
            HStack {
                if isServiceDesk {
                    CommentAudiencePicker(internalNote: $internalNote)
                }
                Spacer()
                if model.isUploading {
                    ProgressView().controlSize(.small)
                    Text("Lädt hoch…").font(.caption).foregroundStyle(.secondary)
                }
                if isSending { ProgressView().controlSize(.small) }
                Button("Senden") {
                    Task { await send() }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || isSending || model.isUploading)
            }
        }
    }

    private func uploadDrop(_ urls: [URL]) async {
        let tokens = await model.uploadFilesForComment(urls)
        guard !tokens.isEmpty else { return }
        draft = CommentMediaUpload.appending(tokens, to: draft)
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isSending = true
        defer { isSending = false }
        if await model.addComment(markdown: text, internalNote: isServiceDesk && internalNote) {
            draft = ""
        }
    }
}

private struct CommentRow: View {
    @Bindable var model: IssueDetailModel
    let comment: CommentDTO

    @State private var hovering = false
    @State private var copiedLink = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            AvatarView(url: comment.author?.avatar48.flatMap { URL(string: $0) },
                       kind: .comment, size: 24)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(comment.author?.displayName ?? String(localized: "jemand", comment: "Fallback, wenn der Kommentar-Autor fehlt"))
                        .font(.caption.weight(.semibold))
                    if let created = JiraDate.parse(comment.created) {
                        RelativeTimeText(date: created)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    CommentVisibilityBadge(comment: comment)
                    // Erscheint beim Überfahren der Zeile. Nur ausgeblendet
                    // statt entfernt, damit die Kopfzeile nicht springt —
                    // klickbar ist er ohnehin nur, wenn die Maus hier ist.
                    Button {
                        copyWithFeedback(model.commentWebURL(comment), into: $copiedLink)
                    } label: {
                        Image(systemName: copiedLink ? "checkmark" : "link")
                            .font(.caption2)
                            .foregroundStyle(copiedLink ? .green : .secondary)
                    }
                    .buttonStyle(.plain)
                    .opacity(hovering || copiedLink ? 1 : 0)
                    .help("Link zum Kommentar kopieren")
                }
                if let body = comment.body {
                    ADFContentView(
                        document: body,
                        resolveAttachment: { model.attachment(forMedia: $0) },
                        thumbnail: { model.thumbnail(for: $0) },
                        onOpenAttachment: { model.openAttachment($0) },
                        onSaveAttachment: { model.saveAttachment($0) })
                }
            }
        }
        .onHover { hovering = $0 }
    }
}
