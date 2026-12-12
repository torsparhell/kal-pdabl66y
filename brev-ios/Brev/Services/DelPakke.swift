import Foundation
import Security

/// Det som deles til Brev fra andre apper (Tor 2.12.2026). Delingsutvidelsen lagrer pakken i den delte
/// nøkkelringen (gruppen widgeten bruker), og Brev henter den når «brev://del?id=…» åpnes, og sletter den.
struct DelPakke: Codable {
    struct Fil: Codable { var navn: String; var mime: String; var data: Data }
    var tekst: [String] = []
    var lenker: [String] = []
    var filer: [Fil] = []

    static let gruppe = "58JTXHRBED.no.sparhell.brev.widget"
    private static let tjeneste = "no.sparhell.brev.del"

    private static func query(_ id: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: tjeneste,
         kSecAttrAccount as String: id, kSecAttrAccessGroup as String: gruppe]
    }

    static func lagre(_ p: DelPakke, id: String) -> Bool {
        guard let data = try? JSONEncoder().encode(p) else { return false }
        var q = query(id)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly   // ikke i sikkerhetskopi (feiljakt b12-11)
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    /// Henter pakken og sletter den fra nøkkelringen
    static func hent(_ id: String) -> DelPakke? {
        var q = query(id)
        q[kSecReturnData as String] = true
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let data = ut as? Data else { return nil }
        SecItemDelete(query(id) as CFDictionary)
        return try? JSONDecoder().decode(DelPakke.self, from: data)
    }

    /// Pakker som ble delt, men der Brev ikke ble åpnet automatisk (Tor 8.12.2026). Henter den nyeste
    /// (delt siste 15 minutter) og sletter alle, så gamle delinger ikke dukker opp senere.
    static func hentVentende() -> DelPakke? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: tjeneste,
                                kSecAttrAccessGroup as String: gruppe, kSecMatchLimit as String: kSecMatchLimitAll,
                                kSecReturnAttributes as String: true]
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let liste = ut as? [[String: Any]] else { return nil }
        let poster = liste.compactMap { a -> (id: String, dato: Date)? in
            guard let id = a[kSecAttrAccount as String] as? String else { return nil }
            return (id, a[kSecAttrCreationDate as String] as? Date ?? .distantPast)
        }.sorted { $0.dato > $1.dato }
        guard let nyeste = poster.first else { return nil }
        for p in poster.dropFirst() { SecItemDelete(query(p.id) as CFDictionary) }
        let pakke = hent(nyeste.id)
        return nyeste.dato > Date().addingTimeInterval(-15 * 60) ? pakke : nil
    }
}
