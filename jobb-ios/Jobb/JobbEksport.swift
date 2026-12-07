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
        let avvik = TPOAvvik.finnMedDato(snap, PrivateCalendar.load()).map { Detaljer.Avvik(dato: $0.dato, tekst: $0.tekst) }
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
