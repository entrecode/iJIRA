import AppKit
import Foundation

/// Demo-Modus für Screenshots: Die App läuft gegen eine erfundene Jira-Site
/// (`DemoURLProtocol` beantwortet jede Anfrage aus `DemoWorld`), ohne Netz,
/// ohne Schlüsselbund und mit eigenem Datenordner.
///
/// Aktiv nur in Debug-Builds mit der Bundle-ID `de.entrecode.iJIRA.demo`, die
/// `scripts/screenshots.sh` beim Bauen setzt. Eine eigene Bundle-ID heißt auch
/// eigene UserDefaults — die normale Debug-App teilt ihre mit der installierten
/// App. Im Release-Build ist der Modus nicht enthalten.
enum DemoMode {
    static var isActive: Bool {
        #if DEBUG
        Bundle.main.bundleIdentifier?.hasSuffix(".demo") == true
        #else
        false
        #endif
    }

    static let siteHost = "nova-demo.atlassian.net"
    static let email = "sam.rivera@example.com"
    /// Die Harvest-API beantwortet die Demo ebenfalls (Sam bucht Zeit in
    /// Harvest).
    static let harvestHost = "api.harvestapp.com"

    /// Vor allem anderen in `AppDelegate.main()` aufrufen: Jeder Start beginnt
    /// mit demselben frischen Stand.
    @MainActor
    static func prepare() {
        #if DEBUG
        guard isActive else { return }
        if let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        try? FileManager.default.removeItem(at: AppPaths.supportDirectory)

        let defaults = UserDefaults.standard
        defaults.set("https://\(siteHost)", forKey: AppState.siteKey)
        defaults.set(email, forKey: AppState.emailKey)
        // Ohne Baseline läse der erste Sync alles still als gelesen ein —
        // die Demo soll aber ungelesene Einträge und ein Badge zeigen.
        defaults.set(true, forKey: SyncEngine.baselineKey)
        KeychainStore.demoValues[KeychainStore.demoKey(service: AppState.keychainService, account: email)] = "demo"
        defaults.set("demo", forKey: HarvestState.accountKey)
        defaults.set(DemoWorld.harvestUserId, forKey: HarvestState.userIdKey)
        defaults.set("Sam Rivera", forKey: HarvestState.userNameKey)
        defaults.set(DemoWorld.harvestProjectId, forKey: HarvestState.projectKey)
        defaults.set(DemoWorld.harvestTaskId, forKey: HarvestState.taskKey)
        KeychainStore.demoValues[KeychainStore.demoKey(service: HarvestState.keychainService,
                                                       account: HarvestState.tokenAccount)] = "demo"

        // Auch URLSession.shared (AsyncImage für Avatare) bedient die Demo.
        URLProtocol.registerClass(DemoURLProtocol.self)
        Log.app.info("Demo-Modus aktiv: \(siteHost, privacy: .public)")
        #endif
    }

    /// Hängt das Demo-Protokoll in eine Session-Konfiguration ein.
    static func configure(_ configuration: URLSessionConfiguration) {
        #if DEBUG
        guard isActive else { return }
        configuration.protocolClasses = [DemoURLProtocol.self] + (configuration.protocolClasses ?? [])
        #endif
    }

    /// Erscheinungsbild für Screenshots: `-DemoAppearance dark|light`.
    @MainActor
    static func applyAppearance() {
        guard isActive, let style = UserDefaults.standard.string(forKey: "DemoAppearance") else { return }
        NSApp.appearance = NSAppearance(named: style == "dark" ? .darkAqua : .aqua)
    }
}
