import Foundation
import Security
#if os(iOS)
import ActivityKit
import AppIntents
#endif

// Det appen, widgetene og «Send til Lokal KI» deler. Ingen app-gruppe: appen signeres i skyen ved opplasting, og det tåler ikke
// app-grupper. Som i Brev går alt gjennom en delt nøkkelring på denne enheten.

enum DeltRing {
    static let gruppe = "58JTXHRBED.no.sparhell.ny1.widget"
    private static func sok(_ tjeneste: String, _ konto: String) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.ny1." + tjeneste, kSecAttrAccount as String: konto]
        #if os(iOS)
        q[kSecAttrAccessGroup as String] = gruppe
        #else
        q[kSecUseDataProtectionKeychain as String] = true
        #endif
        return q
    }
    static func les(_ tjeneste: String, _ konto: String) -> Data? {
        var q = sok(tjeneste, konto)
        q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }
    @discardableResult
    static func skriv(_ d: Data, _ tjeneste: String, _ konto: String) -> Bool {
        let s = SecItemUpdate(sok(tjeneste, konto) as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        guard s == errSecItemNotFound else { return s == errSecSuccess }
        var q = sok(tjeneste, konto)
        q[kSecValueData as String] = d; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    static func slett(_ tjeneste: String, _ konto: String) { SecItemDelete(sok(tjeneste, konto) as CFDictionary) }
}

/// Det widgeten viser: skjermkortet slik appen sist så det. Programmene er bare «Andre programmer», aldri navn.
struct Widgetdata: Codable, Equatable, Sendable {
    struct Del: Codable, Equatable, Sendable { var navn: String; var gb: Double; var modell: Bool }
    var totalt = 0.0
    var ledig = 0.0
    var deler: [Del] = []
    var linje = "Åpne Lokal KI"
    var tid = Date.distantPast
    static func les() -> Widgetdata { DeltRing.les("widget", "data").flatMap { try? JSONDecoder().decode(Widgetdata.self, from: $0) } ?? Widgetdata() }
    func skriv() { if let d = try? JSONEncoder().encode(self) { DeltRing.skriv(d, "widget", "data") } }
}

/// Det som deles fra en annen app. Legges i biter, for nøkkelringen er laget for små verdier. Innholdsfortegnelsen skrives sist.
struct DelPakke: Equatable, Sendable {
    struct Fil: Equatable, Sendable { var navn: String; var type: String; var data: Data }
    var tekst = ""
    var instruks = ""
    var filer: [Fil] = []

    private struct Innhold: Codable { struct Fil: Codable { var navn: String; var type: String; var biter: Int }; var tekst: String; var instruks: String; var filer: [Fil] }
    private static let bit = 512 * 1024

    func lagre() -> Bool {
        Self.slett()
        var filer: [Innhold.Fil] = []
        for (n, f) in self.filer.enumerated() {
            var fra = 0, nr = 0
            while fra < f.data.count {
                let til = min(fra + Self.bit, f.data.count)
                guard DeltRing.skriv(f.data.subdata(in: fra..<til), "del", "\(n)/\(nr)") else { Self.slett(); return false }
                fra = til; nr += 1
            }
            filer.append(.init(navn: f.navn, type: f.type, biter: nr))
        }
        guard let d = try? JSONEncoder().encode(Innhold(tekst: tekst, instruks: instruks, filer: filer)) else { return false }
        return DeltRing.skriv(d, "del", "innhold")
    }
    /// Henter og sletter
    static func hent() -> DelPakke? {
        guard let i = innhold() else { return nil }
        defer { slett() }
        var p = DelPakke(tekst: i.tekst, instruks: i.instruks)
        for (n, f) in i.filer.enumerated() {
            var d = Data()
            for nr in 0..<f.biter { guard let b = DeltRing.les("del", "\(n)/\(nr)") else { return p }; d.append(b) }
            p.filer.append(Fil(navn: f.navn, type: f.type, data: d))
        }
        return p
    }
    private static func innhold() -> Innhold? { DeltRing.les("del", "innhold").flatMap { try? JSONDecoder().decode(Innhold.self, from: $0) } }
    private static func slett() {
        guard let i = innhold() else { return }
        DeltRing.slett("del", "innhold")
        for (n, f) in i.filer.enumerated() { for nr in 0..<f.biter { DeltRing.slett("del", "\(n)/\(nr)") } }
    }
}

/// Hvor appen skal åpne: fra widgeten, Kontrollsenter, Siri og deling
enum Inngang: String, Sendable { case skriv, snakk, del, modeller
    static let ny = Notification.Name("no.sparhell.ny1.inngang")
    @MainActor static var venter: Inngang?
    @MainActor static func gaa(_ i: Inngang) { venter = i; NotificationCenter.default.post(name: ny, object: nil) }
    /// lokalki://snakk. Bare disse fire ordene; en lenke kan aldri sette adressen eller sende noe.
    static func fra(_ u: URL) -> Inngang? { u.scheme == "lokalki" ? u.host().flatMap(Inngang.init) : nil }
    var url: URL { URL(string: "lokalki://" + rawValue)! }
}

#if os(iOS)
/// Låst skjerm og Dynamic Island mens en modell lastes inn
struct LasteAktivitet: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var framdrift: Double?
        var startet: Date
        /// Når den etter forrige lastetid bør være klar. iOS teller ned selv, også når appen er lagt bort.
        var klar: Date?
        var spmVenter: Bool
        var ferdig: Bool
    }
    var navn: String
}

/// Kontrollsenter: åpner rett i «Snakk sammen»
struct SnakkIntent: AppIntent {
    static let title: LocalizedStringResource = "Snakk med Lokal KI"
    static let description = IntentDescription("Åpner Lokal KI, klar til å høre.")
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Inngang.gaa(.snakk); return .result() }
}
#endif
