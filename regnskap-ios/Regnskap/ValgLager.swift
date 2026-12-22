import Foundation

/// Tors valg som før bare lå på enheten (feiljakt 2026-12-22-ko-regnskap-56): kjøp han har knyttet til et kurs, linjer som venter til
/// neste faktura, banklinjer som ikke er kontingent, og kjøp som er flyttet til en annen konto. De ligger nå i databasen
/// (regnskap_valg og regnskap_konto_flyttet), så iPhone og Mac ser det samme.
///
/// Enheten har fortsatt sin egen kopi (UserDefaults, som før), så skjermen viser valget med en gang og virker uten nett.
/// Endringer legges i en kø på enheten og sendes; en endring tas ut av køen først når databasen har den.
@MainActor
final class ValgLager {
    static let delt = ValgLager()

    enum Slag: String, CaseIterable {
        case knyttet, vfVenter = "vfventer", ikkeKontingent = "ikkekontingent"
        /// Kopien på enheten – de samme nøklene som før flyttingen
        var lokalNokkel: String {
            switch self {
            case .knyttet: "kursKnyttet-v1"
            case .vfVenter: "vfVenter-v1"
            case .ikkeKontingent: "ikkeKontingent"
            }
        }
    }

    private struct Endring: Codable { let slag: String; let nokkel: String; let verdi: String? }
    private struct Svar: Decodable {
        let valg: [String: [String: String]]
        let flyttet: [String: KontoFlytting.Flytt]
    }

    private static let koNokkel = "regnskapValgKo-v1"
    private static let flyttetOppNokkel = "regnskapValgFlyttetOpp-v1"
    /// Øker ved hver endring på enheten, så et svar som ble hentet før endringen ikke skriver over den
    private var runde = 0
    private var sender: Task<Void, Never>?
    private var hentet: Date?
    private var svar: [Slag: [String: String]] = [:]

    private var ko: [Endring] {
        get { UserDefaults.standard.data(forKey: Self.koNokkel).flatMap { try? JSONDecoder().decode([Endring].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.koNokkel) }
    }

    /// Det som er endret fra `gammel` til `ny`, legges i køen og sendes. Kopien på enheten skriver den som eier valget, som før.
    func endret(_ slag: Slag, fra gammel: [String: String], til ny: [String: String]) {
        let nokler = Set(gammel.keys).union(ny.keys).filter { gammel[$0] != ny[$0] }
        guard !nokler.isEmpty else { return }
        nyttFraEnheten()
        ko = ko.filter { !($0.slag == slag.rawValue && nokler.contains($0.nokkel)) }
            + nokler.sorted().map { Endring(slag: slag.rawValue, nokkel: $0, verdi: ny[$0]) }
        Task { await send() }
    }

    /// Noe er endret på enheten (også en kontoflytting serveren nettopp førte): et eldre svar fra databasen skal ikke brukes
    func nyttFraEnheten() { runde += 1; hentet = nil }

    /// Sender køen. Uten nett blir den liggende til neste gang.
    private func send() async {
        if let s = sender { await s.value }
        let t = Task { @MainActor in
            for slag in Slag.allCases {
                let mine = self.ko.filter { $0.slag == slag.rawValue }
                guard !mine.isEmpty else { continue }
                var rader: [String: Any] = [:]
                for e in mine { rader[e.nokkel] = e.verdi.map { $0 as Any } ?? NSNull() }
                guard (try? await API.rpc("regnskap_valg_lagre", ["p_slag": slag.rawValue, "p_rader": rader])) != nil else { continue }
                // Endret Tor det samme en gang til mens kallet gikk, blir den nye endringen stående
                self.ko = self.ko.filter { e in !mine.contains { $0.slag == e.slag && $0.nokkel == e.nokkel && $0.verdi == e.verdi } }
            }
        }
        sender = t
        await t.value
        if sender == t { sender = nil }
    }

    /// Første gang: det som alt lå på denne enheten, legges i databasen. Finnes valget der fra før, vinner databasen.
    private func flyttOpp() async -> Bool {
        guard !UserDefaults.standard.bool(forKey: Self.flyttetOppNokkel) else { return true }
        for slag in Slag.allCases {
            let lokale = Self.lokale(slag)
            guard !lokale.isEmpty else { continue }
            guard (try? await API.rpc("regnskap_valg_lagre", ["p_slag": slag.rawValue, "p_rader": lokale, "p_bare_nye": true])) != nil else { return false }
        }
        let flyttet = KontoFlytting.forFlyttingOpp
        if !flyttet.isEmpty {
            guard (try? await API.rpc("regnskap_konto_flyttet_opp", ["p_rader": flyttet])) != nil else { return false }
        }
        UserDefaults.standard.set(true, forKey: Self.flyttetOppNokkel)
        return true
    }

    /// Valgene fra databasen med det som ennå ikke er sendt lagt oppå. nil når databasen ikke svarte – da gjelder kopien på enheten.
    /// `maksAlder`: så gammelt svar er godt nok (kurssiden og Superføring spør ofte etter hverandre).
    func hent(maksAlder: TimeInterval = 0) async -> [Slag: [String: String]]? {
        if let h = hentet, Date().timeIntervalSince(h) < maksAlder, ko.isEmpty { return svar }
        guard await flyttOpp() else { return nil }
        for _ in 0..<3 {
            if !ko.isEmpty { await send() }
            let min = runde
            guard let d = try? await API.rpc("regnskap_valg_hent"), let s = try? JSONDecoder().decode(Svar.self, from: d) else { return nil }
            guard min == runde else { continue }   // endret mens svaret var underveis
            var ut: [Slag: [String: String]] = [:]
            for slag in Slag.allCases { ut[slag] = s.valg[slag.rawValue] ?? [:] }
            for e in ko { if let slag = Slag(rawValue: e.slag) { ut[slag, default: [:]][e.nokkel] = e.verdi } }
            KontoFlytting.fraDatabasen(s.flyttet)
            svar = ut
            hentet = Date()
            return ut
        }
        return nil
    }

    /// Kopien på enheten, slik den ble lagret før flyttingen (tre ulike formater)
    private static func lokale(_ slag: Slag) -> [String: String] {
        let u = UserDefaults.standard
        switch slag {
        case .knyttet: return u.dictionary(forKey: slag.lokalNokkel) as? [String: String] ?? [:]
        case .vfVenter: return ider((u.string(forKey: slag.lokalNokkel) ?? "").split(separator: ",").compactMap { Int($0) })
        case .ikkeKontingent: return ider(u.array(forKey: slag.lokalNokkel) as? [Int] ?? [])
        }
    }

    /// Valg som bare er ja/nei per id
    static func ider(_ i: some Sequence<Int>) -> [String: String] { Dictionary(i.map { (String($0), "1") }, uniquingKeysWith: { a, _ in a }) }
}
