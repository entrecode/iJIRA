import SwiftUI

/// Auswahl unter dem Kommentarfeld in Jira-Service-Management-Projekten:
/// interne Notiz (Standard) oder Antwort an den Kunden. Jira selbst macht
/// per API gesendete Kommentare öffentlich — deshalb ist „intern" hier der
/// sichere Standard, und eine Antwort an Kunden muss man bewusst wählen.
struct CommentAudiencePicker: View {
    @Binding var internalNote: Bool

    var body: some View {
        Picker("Sichtbarkeit", selection: $internalNote) {
            Text("Intern").tag(true)
            Text("An Kunden").tag(false)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .fixedSize()
        .help(internalNote
              ? String(localized: "Interne Notiz: Nur dein Team sieht diesen Kommentar.")
              : String(localized: "Antwort an Kunden: Der Kunde sieht diesen Kommentar im Portal und bekommt ihn per E-Mail."))
    }
}

/// Kennzeichnung eingeschränkt sichtbarer Kommentare: interne Notizen in
/// Service-Management-Projekten und auf eine Rolle oder Gruppe beschränkte
/// Kommentare.
struct CommentVisibilityBadge: View {
    let comment: CommentDTO

    var body: some View {
        if let text {
            Label(text, systemImage: "lock.fill")
                .labelStyle(.titleAndIcon)
                .font(.caption2)
                .foregroundStyle(.orange)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.orange.opacity(0.12), in: Capsule())
                .help(help)
        }
    }

    private var text: String? {
        if let restricted = comment.visibility?.value, !restricted.isEmpty { return restricted }
        if comment.jsdPublic == false { return String(localized: "Intern") }
        return nil
    }

    private var help: String {
        if comment.visibility?.value != nil {
            return String(localized: "Nur für diese Rolle oder Gruppe sichtbar.")
        }
        return String(localized: "Interne Notiz: für Kunden nicht sichtbar.")
    }
}
