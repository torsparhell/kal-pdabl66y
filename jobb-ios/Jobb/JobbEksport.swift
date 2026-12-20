import Foundation
import Security

/// Gir Almanakk detaljene om vaktene (Tor 7.12.2026). Jobb legger dagsverkene fra TPO og endringene som
/// ikke er merket «Sett» i den delte nøkkelringen på telefonen. Almanakk viser dem på vaktene i
/// jobbkalenderen (også på klokka) og lagrer dem i hendelsen i Tors egen Google-kalender.
/// Ingen server: dataene forlater bare telefonen via Almanakk. Slettes med «Slett alt».
/// Samme format som almanakk-ios/Shared/JobbDetaljer.swift – endres de, endre begge.
enum JobbEksport {
    private struct Detaljer: Encodable {
        struct Vakt: Encodable {
            var dato: String
            var id: String
            var start: Date
            var slutt: Date
            var fra: String
            var til: String
            var varighet: String
            var oppgaver: [String]
            var oppgaveTider: [Oppgave]
        }
        /// Én oppgave i dagsverket med klokkeslett (7.12.2026)
        struct Oppgave: Encodable {
            var start: Date?
            var tekst: String
            var til: String
            var type: String
            /// true = Tor kjører toget, false = pass (fra TOPAS). nil = ukjent (TOPAS har ikke dagen).
            var kjorer: Bool?
        }
        struct Avvik: Encodable {
            var dato: String
            var tekst: String
            /// Fast nøkkel (TPOAvvik.nokkel) – Almanakk sender den tilbake ved Godta/Avvis (18.12.2026)
            var nokkel: String?
            /// Vakta i kalenderen avviket gjelder, og det Godta gjør med den
            var kalStart: Date?
            var kalSlutt: Date?
            var nyStart: Date?
            var nySlutt: Date?
            var navn: String?
            var slett: Bool?
            /// Det nye dagsverket: strekning og tog, som Almanakk viser under «Nå» (Tor 20.12.2026)
            var innhold: [String]?
        }
        var oppdatert: Date
        var vakter: [Vakt]
        var avvik: [Avvik]
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "no.sparhell.almanakk",
         kSecAttrAccount as String: "jobb-detaljer",
         kSecAttrAccessGroup as String: "58JTXHRBED.no.sparhell.almanakk.shared"]
    }

    static func skriv(_ snap: TPOSnapshot?) {
        guard let snap else { return }
        let kjoreTog = DagsverkCache.kjoreTog
        let vakter = snap.mine.flatMap { d in
            d.dagsverk.compactMap { v -> Detaljer.Vakt? in
                guard let s = TPOTime.date(v.start), let e = TPOTime.date(v.slutt) else { return nil }
                return .init(dato: d.dato, id: v.id, start: s, slutt: e, fra: v.fra, til: v.til,
                             varighet: v.varighet.isEmpty ? "" : TPODagDetalj.varighet(v.varighet),
                             oppgaver: v.oppgaver,
                             oppgaveTider: (v.oppgaveTider ?? []).map {
                                 Detaljer.Oppgave(start: TPOTime.date(String($0.start.replacingOccurrences(of: " ", with: "T").prefix(19))), tekst: $0.tekst, til: $0.til, type: $0.type,
                                                  kjorer: kjorer($0.tekst, kjoreTog[d.dato]))
                             })
            }
        }
        let privat = PrivateCalendar.load()
        let forslag = TPOAvvik.forslag(snap, privat)
        let avvik = TPOAvvik.finnMedNokkel(snap, privat).map { a -> Detaljer.Avvik in
            let f = forslag[a.tekst]
            return Detaljer.Avvik(dato: a.dato, tekst: a.tekst, nokkel: a.nokkel, kalStart: f?.kalStart, kalSlutt: f?.kalSlutt,
                                  nyStart: f?.nyStart, nySlutt: f?.nySlutt, navn: f?.navn, slett: f?.slett,
                                  innhold: f.map { $0.innhold.isEmpty ? nil : $0.innhold } ?? nil)
        }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        guard let data = try? enc.encode(Detaljer(oppdatert: Date(), vakter: vakter, avvik: avvik)) else { return }
        let update: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = query
            add.merge(update) { $1 }
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    /// Kjører Tor dette toget? TPO skiller ikke kjøring og pass, så svaret kommer fra TOPAS.
    /// nil når oppgaven ikke er et tog eller TOPAS ikke har dagen.
    private static func kjorer(_ tekst: String, _ tog: [String]?) -> Bool? {
        guard let tog, let r = tekst.range(of: "\\b\\d{2,5}\\b", options: .regularExpression) else { return nil }
        return tog.contains(String(tekst[r]))
    }

    static func slett() { SecItemDelete(query as CFDictionary) }
}


/// Svar fra Almanakk på endringene i TPO (Tor 18.12.2026): «Godta» eller «Avvis» på vakta i kalenderen.
/// Almanakk legger dem i den delte nøkkelringen; Jobb regner dem som «Sett», og de avviste samles
/// i en liste Tor kan kopiere inn i e-posten til planavdelingen.
enum JobbKvittering {
    struct Svar: Codable, Hashable {
        var nokkel: String
        var handling: String   // "avvist" eller "godtatt"
        var tid: Date
    }

    static func load() -> [Svar] {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "no.sparhell.almanakk",
                                kSecAttrAccount as String: "jobb-kvittering",
                                kSecAttrAccessGroup as String: "58JTXHRBED.no.sparhell.almanakk.shared",
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return [] }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return (try? d.decode([Svar].self, from: data)) ?? []
    }

    /// Avviste endringer siden lista sist ble tømt, eldste først
    static var tomtKey: String { "tpo.avvist.tomt" }
    static func avvist() -> [Svar] {
        let tomt = UserDefaults.standard.double(forKey: tomtKey)
        return load().filter { $0.handling == "avvist" && $0.tid.timeIntervalSince1970 > tomt }.sorted { $0.tid < $1.tid }
    }

    /// «Fre. 8. jan.: dagsverk 1153 er 11:10–18:17 i TPO, kalenderen har Kveld (fuel) 16:08–01:44»
    static func tekst(_ s: Svar) -> String {
        let deler = s.nokkel.split(separator: "|", maxSplits: 1).map(String.init)
        guard deler.count == 2 else { return s.nokkel }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "Europe/Oslo")
        guard let d = f.date(from: deler[0]) else { return s.nokkel }
        let o = DateFormatter(); o.locale = Locale(identifier: "nb_NO"); o.dateFormat = "EEE d. MMM"; o.timeZone = f.timeZone
        return o.string(from: d).capitalized + ": " + deler[1]
    }
}
