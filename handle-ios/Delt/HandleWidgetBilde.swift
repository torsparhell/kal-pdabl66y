import Foundation
import Security

/// Det widgeten viser: appen skriver, widgeten leser. Ligger i en delt nøkkelringgruppe, ikke i en app-gruppe, fordi arkivet
/// signeres i skyen (design/IOS-DESIGNREGLER.md, «Widgetdata»). Bare på denne enheten, og lesbar mens telefonen er låst.
struct HandleWidgetBilde: Codable, Sendable {
    var varer: [String]
    /// Lenker i lista: adressen slik den står i databasen → det korte navnet appen viser
    var lenker: [String: String]
    /// Når lista sist ble hentet, og når bildet ble skrevet
    var hentet: Date?
    var skrevet: Date
    /// Appen har endringer som ikke er sendt: da er serveren eldre enn bildet
    var venter: Bool
    var innlogget: Bool
    /// Til widgetens egen lesing mellom gangene appen er åpen. Bare tilgangsnøkkelen, som går ut av seg selv etter rundt en
    /// time – aldri nøkkelen som fornyer innloggingen (den byttes ved bruk, og to lesere kunne logget ham ut).
    var adresse: URL?
    var apinokkel: String?
    var tilgang: String?

    private static var oppforing: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "no.sparhell.handle",
         kSecAttrAccount as String: "widget",
         kSecAttrAccessGroup as String: "58JTXHRBED.no.sparhell.handle.widget"]
    }

    static func les() -> HandleWidgetBilde? {
        var q = oppforing
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var svar: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &svar) == errSecSuccess, let d = svar as? Data else { return nil }
        return try? JSONDecoder().decode(HandleWidgetBilde.self, from: d)
    }

    func lagre() {
        guard let d = try? JSONEncoder().encode(self) else { return }
        let ny: [String: Any] = [kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(Self.oppforing as CFDictionary, ny as CFDictionary) == errSecItemNotFound {
            SecItemAdd(Self.oppforing.merging(ny) { _, n in n } as CFDictionary, nil)
        }
    }
}
