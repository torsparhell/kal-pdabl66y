import Foundation
import Security

// Delt mellom appen (iPhone og Mac) og widgeten – ÉN definisjon (gk-mote-1-20/2-16: før lå den i både
// Mote/Snarveier.swift og MoteWidgets/MoteWidgets.swift med «hold dem like»). Mappa MoteDelt er med i alle tre målene.
// Appen skriver lista (Snarveier.swift, NesteMoter.skriv), widgeten bare leser.

/// De neste møtene i en liten liste som widgeten leser. Ligger i en delt nøkkelring-gruppe (bare denne enheten),
/// ikke i en app-gruppe: appen signeres i skyen ved opplasting, og det tåler ikke app-grupper (som Hjem, 1.12.2026).
struct NesteMoter: Codable, Equatable {
    struct Rad: Codable, Equatable, Identifiable {
        var id: String
        var tittel: String
        var organ: String
        var start: Date
        var sted: String?
        var heldag: Bool
    }
    var moter: [Rad] = []

    static let gruppe = "58JTXHRBED.no.sparhell.mote.widget"
    static var sok: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.mote.widget",
         kSecAttrAccount as String: "neste", kSecAttrAccessGroup as String: gruppe]
    }

    static func lesData() -> Data? {
        var q = sok; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }

    /// Lista slik den ligger i den delte nøkkelringen (widgeten)
    static func les() -> NesteMoter {
        guard let d = lesData(), let v = try? JSONDecoder().decode(NesteMoter.self, from: d) else { return NesteMoter() }
        return v
    }
}
