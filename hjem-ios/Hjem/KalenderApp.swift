@_exported import Felles
import Foundation
import Security

/// Hjems kroker for den felles kalenderen i felles/Kalender (Tor 27.12.2026: veggen skal vise kalenderne som Almanakk).
@MainActor
enum KalenderApp {
    static let hurtigknapper = false
    static let navn = "Hjem"
    static func startMaaneder() -> [Date] { [Date()] }
    static func beskriv(_ error: Error) -> String { ErrorText.describe(error) }
    static func koble(_ store: CalendarStore) {}
    static func oppdatert() {}
    static func supabaseTilgang() async -> String? { try? await API.shared.token() }
}

/// Google-nøklene til kalenderen lagres i nøkkelringen, atskilt fra Hjems egen innlogging (samme navn som Almanakk bruker)
extension Keychain {
    private static func google(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.hjem.google",
         kSecAttrAccount as String: id.uuidString]
    }
    @discardableResult
    static func setPassword(_ password: String, for id: UUID) -> Bool {
        SecItemDelete(google(id) as CFDictionary)
        var q = google(id)
        q[kSecValueData as String] = Data(password.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    static func password(for id: UUID) -> String? {
        var q = google(id)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func deletePassword(for id: UUID) { SecItemDelete(google(id) as CFDictionary) }
}

/// Veggen gir ingen kalendervarsler (Almanakk på telefonen gjør det). Den felles kalenderen spør likevel etter denne.
@MainActor
final class NotificationManager {
    static let shared = NotificationManager()
    let authorized = false
    func scheduleEventAlerts(_ events: [CalEvent], minutesBefore: Int, enabled: Bool) async {}
}
