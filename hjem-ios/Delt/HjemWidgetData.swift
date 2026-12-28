import Foundation
import Security

// Det widgeten viser: handlelista, «husk i dag» og siste beskjed. Én definisjon for appen (Hjem) og widgeten
// (HjemWidgets) – mappa Delt er med i begge målene (21.12.2026, gk-hjem-27; før to kopier som måtte holdes like).

struct HjemWidgetData: Codable, Equatable {
    var handle: [String] = []
    var huske: [String] = []
    /// Alt på huskelista som har frist, så widgeten selv vet hva som gjelder når dagen skifter (kontroll 22.12.2026).
    /// Valgfri: data lagret av en eldre versjon har den ikke.
    var huskeFrist: [Husk]?
    struct Husk: Codable, Equatable { var tekst: String; var frist: String }
    func husk(_ dag: String) -> [String] { huskeFrist?.filter { $0.frist <= dag }.map(\.tekst) ?? huske }
    var beskjed: String?
    var beskjedFra: String?
    /// Lagres i en egen delt nøkkelring-gruppe (bare denne enheten), ikke i en app-gruppe:
    /// appen signeres i skyen ved opplasting, og det tåler ikke app-grupper (1.12.2026).
    static let gruppe = "58JTXHRBED.no.sparhell.hjem.widget"
    private static func sok(_ konto: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.hjem.widget",
         kSecAttrAccount as String: konto, kSecAttrAccessGroup as String: gruppe]
    }
    static func lesData(_ konto: String = "widget") -> Data? {
        var q = sok(konto); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }
    static func skriv(_ d: Data, _ konto: String = "widget") {
        let sok = sok(konto)
        let st = SecItemUpdate(sok as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        if st == errSecItemNotFound {
            var q = sok; q[kSecValueData as String] = d; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }
    static func les() -> HjemWidgetData {
        guard let d = lesData(),
              let v = try? JSONDecoder().decode(HjemWidgetData.self, from: d) else { return HjemWidgetData() }
        return v
    }
}

/// Flisene han har laget selv, til widgeten. Samme lager som over, i en egen oppføring.
enum EgneFliser {
    static func les() -> [EgenFlisData] { HjemWidgetData.lesData("egne").flatMap { try? JSONDecoder().decode([EgenFlisData].self, from: $0) } ?? [] }
    static func skriv(_ f: [EgenFlisData]) { if let d = try? JSONEncoder().encode(f) { HjemWidgetData.skriv(d, "egne") } }
    /// Et trykk i widgeten, til appen sender det
    static func trykk(_ id: String, _ t: EgenFlisData.Trykk) {
        var alle = les()
        guard let i = alle.firstIndex(where: { $0.id == id }) else { return }
        alle[i].trykk.append(t)
        skriv(alle)
    }
}
