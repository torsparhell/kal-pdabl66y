import Foundation
import Security

// Fila ligger i BrevDelt og er med i både appen og widgeten (gk-brev-4-26) – før var den kopiert til begge.

/// Den delte nøkkelringen for appen, widgeten og «Del til Brev» (bare denne enheten). Ikke en app-gruppe:
/// appen signeres i skyen ved opplasting, og det tåler ikke app-grupper (1.12.2026).
enum DeltNokkelring {
    static let gruppe = "58JTXHRBED.no.sparhell.brev.widget"
}

struct BrevWidgetPost: Codable, Equatable {
    var fra: String
    var emne: String
    var dato: Date
}

struct BrevWidgetData: Codable, Equatable {
    var uleste: Int = 0
    var fraPersoner: [BrevWidgetPost] = []
    private static var sok: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.brev.widget",
         kSecAttrAccount as String: "widget", kSecAttrAccessGroup as String: DeltNokkelring.gruppe]
    }
    static func lesData() -> Data? {
        var q = sok; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }
    static func skriv(_ d: Data) {
        let st = SecItemUpdate(sok as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        if st == errSecItemNotFound {
            var q = sok; q[kSecValueData as String] = d; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }
    static func les() -> BrevWidgetData {
        guard let d = lesData(),
              let v = try? JSONDecoder().decode(BrevWidgetData.self, from: d) else { return BrevWidgetData() }
        return v
    }
}
