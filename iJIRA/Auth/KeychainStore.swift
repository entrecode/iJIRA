import Foundation
import Security

/// Schmaler Keychain-Wrapper für Generic-Passwords. Tokens werden hier
/// abgelegt — nie in UserDefaults oder Logs.
struct KeychainStore {
    let service: String

    /// Demo-Modus: Werte nur im Speicher — der echte Schlüsselbund (Jira- und
    /// Harvest-Token) bleibt unberührt.
    nonisolated(unsafe) static var demoValues: [String: String] = [:]
    static func demoKey(service: String, account: String) -> String { service + "|" + account }

    func set(_ value: String, account: String) throws {
        if DemoMode.isActive {
            Self.demoValues[Self.demoKey(service: service, account: account)] = value
            return
        }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        // Idempotent: vorhandenen Eintrag entfernen, dann neu schreiben.
        SecItemDelete(base as CFDictionary)

        var attributes = base
        attributes[kSecValueData as String] = Data(value.utf8)
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unhandled(status) }
    }

    func get(account: String) -> String? {
        if DemoMode.isActive { return Self.demoValues[Self.demoKey(service: service, account: account)] }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            if status != errSecItemNotFound {
                Log.app.error("Keychain-Read fehlgeschlagen: OSStatus \(status)")
            }
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func delete(account: String) throws {
        if DemoMode.isActive {
            Self.demoValues[Self.demoKey(service: service, account: account)] = nil
            return
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unhandled(status)
        }
    }
}

enum KeychainError: Error {
    case unhandled(OSStatus)
}
