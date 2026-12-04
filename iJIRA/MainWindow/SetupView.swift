import AppKit
import SwiftUI

/// Einrichtung im Hauptfenster: beim ersten Start, nach „Trennen" und wenn
/// Jira die gespeicherten Zugangsdaten ablehnt (siehe `AppState.needsSetup`).
/// Das Formular ist dasselbe wie in den Einstellungen.
struct SetupView: View {
    @Bindable var appState: AppState

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)

                VStack(spacing: 8) {
                    Text(appState.hasSavedAccount ? String(localized: "Jira-Anmeldung erneuern")
                                                  : String(localized: "Willkommen bei iJIRA"))
                        .font(.largeTitle.weight(.semibold))
                    Text("iJIRA bringt deine Jira-Cloud-Notifications, Boards und Issues als native App auf den Mac. Zum Verbinden brauchst du die Adresse deiner Jira-Site, die E-Mail deines Atlassian-Kontos und ein API-Token.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 460)

                ConnectionSettingsView(appState: appState)
                    .frame(width: 440)
                    .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.separator))

                VStack(alignment: .leading, spacing: 6) {
                    hint("key.fill", "Das API-Token ersetzt hier dein Passwort. Du erstellst es in deinem Atlassian-Konto über den Link „API-Token erstellen …“ und kannst es dort jederzeit widerrufen.")
                    hint("cloud", "Unterstützt wird Jira Cloud (…atlassian.net). Jira Server und Data Center gehen nicht.")
                    hint("lock", "Das Token liegt im Schlüsselbund dieses Macs. iJIRA spricht direkt mit deiner Jira-Site, ohne eigenen Server dazwischen.")
                }
                .frame(width: 440, alignment: .leading)
            }
            .padding(.vertical, 48)
            .frame(maxWidth: .infinity)
        }
    }

    private func hint(_ systemImage: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(.secondary)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}
