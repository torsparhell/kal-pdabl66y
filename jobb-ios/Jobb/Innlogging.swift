import Foundation
import Security

/// Innlogginger appen husker, per nettsted (vertsnavn). Bare i nøkkelringen på telefonen.
enum Innlogginger {
    private static let service = "no.sparhell.jobb.login"
    /// `avvist`: siden avviste det lagrede passordet da appen logget inn selv (f.eks. etter passordbytte).
    /// Da prøver appen det ikke mer før du har logget inn selv med et passord som virker (feiljakt 2026-12-12-gk-jobb-13).
    struct Kred: Codable { var user: String; var pass: String?; var avvist: Bool? = nil }

    static func hent(_ host: String) -> Kred? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: host, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return try? JSONDecoder().decode(Kred.self, from: d)
    }

    static func lagre(_ host: String, user: String, pass: String?) {
        var k = hent(host) ?? Kred(user: user, pass: nil)
        if !user.isEmpty { k.user = user }
        if let pass, !pass.isEmpty { k.pass = pass; k.avvist = nil }   // nytt passord som virket
        skriv(host, k)
    }

    /// Det lagrede passordet ble avvist: slutt å logge inn automatisk med det
    static func avvis(_ host: String) {
        guard var k = hent(host), k.avvist != true else { return }
        k.avvist = true
        skriv(host, k)
    }

    private static func skriv(_ host: String, _ k: Kred) {
        guard let d = try? JSONEncoder().encode(k) else { return }
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: host]
        let attrs: [String: Any] = [kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(base as CFDictionary, attrs as CFDictionary) == errSecItemNotFound {
            SecItemAdd(base.merging(attrs) { $1 } as CFDictionary, nil)
        }
    }

    /// Angre etter «Glem»: legg innloggingen tilbake slik den var
    static func gjenopprett(_ host: String, _ k: Kred) { skriv(host, k) }

    static func slett(_ host: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: host]
        SecItemDelete(q as CFDictionary)
    }

    static func alle() -> [String] {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecReturnAttributes as String: true, kSecMatchLimit as String: kSecMatchLimitAll]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let list = out as? [[String: Any]] else { return [] }
        return list.compactMap { $0[kSecAttrAccount as String] as? String }.sorted()
    }

    static var automatisk: Bool {
        get { UserDefaults.standard.object(forKey: "innlogging.auto") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "innlogging.auto") }
    }
}
