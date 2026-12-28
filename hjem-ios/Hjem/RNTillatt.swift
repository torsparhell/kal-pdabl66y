import Foundation

/// Det React Native får lov til utover det som ligger i appen, lest fra raden «hjem.tillatt» på serveren. Koden over nett kan
/// ikke skrive raden (den kan bare skrive «hjem.prove.rn.» og «hjem.rn.valg.»). Slik kan nye kilder og apper legges til uten
/// nytt bygg: {"v": {"kilder": {"moter": {"tabell": "…", "valg": {"select": "…"}, "hvert": 300, "kunTor": true}},
/// "tabeller": ["…"], "apper": ["…"]}}
@MainActor
final class RNTillatt {
    static let shared = RNTillatt()
    static let rad = "hjem.tillatt"
    struct Telefonside: Codable, Equatable { var side: String; var navn: String; var ikon: String }
    struct Kilde: Codable, Equatable { var tabell: String; var valg: [String: String]; var hvert: Double? = nil; var kunTor: Bool? = nil
        /// «post» eller «penger»: følger låsen på flisa som bruker den. «elisabeth»: hentes med hennes egen innlogging.
        var vern: String? = nil }
    private struct Innhold: Codable, Equatable { var kilder: [String: Kilde]?; var tabeller: [String]?; var apper: [String]?
        /// Tabeller en flis kan skrive i, databasefunksjoner og Edge-funksjoner den kan kalle, og flere av Elisabeths egne tabeller
        var skrivbare: [String]?; var rpc: [String]?; var funksjoner: [String]?; var elisabeth: [String]?
        /// En React Native-side som vanlig side på telefonen, med navnet i menyen: {"side": "fliser", "navn": "Fliser", "ikon": "square.grid.2x2"}
        var telefon: Telefonside?
        /// Målinger fra Apple Helse: {"sovnpoeng": {"hk": "HKQuantityTypeIdentifier…", "slag": "snitt", "enhet": "count", "dager": 120}}
        var helse: [String: RNHelse.Maaling]?
        /// Låsen på «iphone» og «ipad», og tallene i HjemRegel og HjemValg (standardverdiene)
        var laas: [String: LåsRegel.Rad]?; var regler: [String: Double]?
        /// Flere React Native-sider på telefonen, og siden som tegner hele den ytre skjermen. Uten `rot`: som før.
        var sider: [Telefonside]?; var rot: String? }
    private struct Rad: Decodable { var v: Innhold }
    private var innhold = UserDefaults.standard.data(forKey: "hjem.rn.tillatt").flatMap { try? JSONDecoder().decode(Innhold.self, from: $0) } ?? Innhold()

    /// Aldri, uansett hva raden sier: Elisabeths data, innlogginger, nøkler og innholdet i e-post
    private static func aldri(_ t: String) -> Bool {
        ["vaner", "elisabeth", "config", "ctx", "brev_", "konto", "token", "nokkel", "hjem_innstillinger", "symptom", "hard75"].contains { t.lowercased().contains($0) }
    }
    /// Navnene på Elisabeths egne kilder betyr alltid det samme, uansett hva raden sier
    var kilder: [String: Kilde] {
        fraRaden.reduce(into: [:]) { ut, x in
            var k = x.value
            if let f = RNRest.fast(x.key) { k.tabell = f.tabell; k.valg = f.valg; k.vern = f.vern }
            ut[x.key] = k
        }
    }
    private var fraRaden: [String: Kilde] { (innhold.kilder ?? [:]).filter { ($0.value.vern == "elisabeth" ? $0.key.hasPrefix("elisabeth.") && (RNRest.hennes.contains($0.value.tabell) || hennesTabeller.contains($0.value.tabell)) : !Self.aldri($0.value.tabell) && !$0.key.hasPrefix("elisabeth.")) && $0.value.tabell.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "/") } } }
    var tabeller: Set<String> { Set((innhold.tabeller ?? []).filter { !Self.aldri($0) }) }
    var skrivbare: Set<String> { Set((innhold.skrivbare ?? []).filter { !Self.aldri($0) }) }
    var rpc: Set<String> { Set((innhold.rpc ?? []).filter { !Self.aldri($0) }) }
    /// Også understiene («hjem/ha-tjeneste») er sperret: de ville gått utenom reglene for huset
    var funksjoner: Set<String> { Set((innhold.funksjoner ?? []).filter { !Self.aldri($0) && !["hjem", "budsjett", "nettkall"].contains($0.lowercased().split(separator: "/").first.map(String.init) ?? "") && !$0.contains("..") && !$0.contains("%") && !$0.hasPrefix("/") }).union(["hjem-flis"]) }
    var helse: [String: RNHelse.Maaling] { innhold.helse ?? [:] }
    var hennesTabeller: Set<String> { Set(innhold.elisabeth ?? []) }
    var telefon: Telefonside? { innhold.telefon.flatMap { $0.side.count < 40 && !$0.navn.isEmpty ? $0 : nil } }
    var apper: Set<String> { Set(innhold.apper ?? []) }
    var lås: LåsRegel { LåsRegel.les(innhold.laas?[Naerhet.erTelefon ? "iphone" : "ipad"], telefon: Naerhet.erTelefon) }
    /// Alle sidene på telefonen, den gamle først
    var sider: [Telefonside] { ([telefon].compactMap { $0 } + (innhold.sider ?? []).filter { $0.side.count < 40 && !$0.navn.isEmpty }).reduce(into: []) { ut, s in if !ut.contains(where: { $0.side == s.side }) { ut.append(s) } } }
    var rot: String? { innhold.rot.flatMap { !$0.isEmpty && $0.count < 40 ? $0 : nil } }

    func ta(_ raw: Data) {
        guard let ny = try? JSONDecoder().decode(Rad.self, from: raw).v, ny != innhold else { return }
        innhold = ny
        UserDefaults.standard.set(try? JSONEncoder().encode(ny), forKey: "hjem.rn.tillatt")
        UserDefaults.standard.set(ny.regler ?? [:], forKey: HjemRegel.nøkkel)
        Naerhet.shared.nyRegel()
        RNBro.shared.si(["type": "tillatt", "kilder": Array(kilder.keys).sorted()])
    }

    /// Adressen til en av Tors apper, med mål når appen har det. Swift bygger den, så koden aldri kan åpne noe annet.
    static func adresse(_ app: String, _ maal: [String: Any]) -> URL? {
        var c = URLComponents()
        c.scheme = app
        c.host = ""
        if let sted = maal["sted"] as? String, sted.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) { c.host = sted }
        let felt = (maal["felt"] as? [String: String] ?? [:]).filter { $0.value.count < 500 }
        if !felt.isEmpty { c.queryItems = felt.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        return c.url ?? URL(string: app + "://")
    }
}
