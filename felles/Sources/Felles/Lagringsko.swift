import Foundation

// MARK: - Endringer som venter på nett (felles fra 21.12.2026)
//
// Typen kom fra Gjøreliste (30.11.2026) og var kopiert til Hjem som `VentendeEndring`. Hver app lagrer fortsatt
// køen i sin egen fil og har sin egen sendeløkke (egne feilbannere og unntak); her ligger bare det som er likt.
//
// VIKTIG: feltnavnene og verdiene i `Art` er formatet på fila som ligger på Tors enheter. Endre dem ikke, og legg
// bare til nye felt som valgfrie – ellers leses ikke køen etter en oppdatering, og endringene som ventet er tapt.

/// En endring som ikke har nådd databasen ennå: sett inn, oppdater eller slett én rad i en tabell.
public struct VentendeOp: Codable, Identifiable {
    public enum Art: String, Codable { case settInn, oppdater, slett }
    public var id = UUID()
    public var art: Art
    public var tabell: String
    public var radId: String
    /// JSON-felter (for settInn og oppdater)
    public var felter: Data?
    /// Gjøreliste: om raden skal få nytt tidsstempel ved oppdatering
    public var stempel: Bool?
    /// Sendt minst én gang. Kom svaret aldri tilbake, kan raden likevel finnes i databasen (feiljakt 2026-12-12-gk-gjore-12).
    public var forsokt: Bool?

    public init(art: Art, tabell: String, radId: String, felter: Data? = nil, stempel: Bool? = nil) {
        self.art = art; self.tabell = tabell; self.radId = radId; self.felter = felter; self.stempel = stempel
    }

    public static func settInn(_ tabell: String, _ id: String, _ f: [String: Any]) -> VentendeOp {
        VentendeOp(art: .settInn, tabell: tabell, radId: id, felter: try? JSONSerialization.data(withJSONObject: f))
    }
    public static func oppdater(_ tabell: String, _ id: String, _ f: [String: Any], stempel: Bool = true) -> VentendeOp {
        VentendeOp(art: .oppdater, tabell: tabell, radId: id, felter: try? JSONSerialization.data(withJSONObject: f), stempel: stempel)
    }
    public static func slett(_ tabell: String, _ id: String) -> VentendeOp {
        VentendeOp(art: .slett, tabell: tabell, radId: id)
    }

    public var dict: [String: Any] {
        felter.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }
}

public enum Lagringsko {
    /// Legger en endring i køen. `sender`: køen sendes akkurat nå, så den første oppføringen må ikke røres.
    /// - En oppdatering slås sammen med en ventende oppdatering av samme rad (bare siste verdi per felt sendes).
    ///   Ikke inn i en innsetting: har den alt nådd databasen (svaret ble borte), svelges neste forsøk som
    ///   «finnes allerede», og endringen ville aldri blitt sendt.
    /// - Laget og slettet uten nett: databasen trenger aldri vite om raden. Er innsettingen alt forsøkt sendt
    ///   (svaret kan ha blitt borte), sendes slettingen også – ellers ble raden liggende i databasen.
    public static func leggTil(_ op: VentendeOp, i ko: inout [VentendeOp], sender: Bool) {
        if op.art == .oppdater,
           let i = ko.lastIndex(where: { $0.art != .slett && $0.tabell == op.tabell && $0.radId == op.radId }),
           ko[i].art == .oppdater,
           !(i == 0 && sender) {
            var samlet = ko[i].dict
            op.dict.forEach { samlet[$0.key] = $0.value }
            ko[i].felter = try? JSONSerialization.data(withJSONObject: samlet)
        } else if op.art == .slett, ko.contains(where: { $0.art == .settInn && $0.tabell == op.tabell && $0.radId == op.radId && $0.forsokt != true }),
                  !(sender && ko.first?.tabell == op.tabell && ko.first?.radId == op.radId) {
            ko.removeAll { $0.tabell == op.tabell && $0.radId == op.radId }
        } else {
            ko.append(op)
        }
    }

    /// Redder køen ut av en hurtigbuffer-fil som ellers ikke lar seg lese (kodekontroll 22.12.2026, ff-felles-1).
    /// Appene lagrer køen inne i hurtigbufferen sin (Gjøreliste «ko», Hjem «ventende», Handle «ko»). Klarer en
    /// oppdatert app ikke å lese ett felt i resten av fila, ble hele fila forkastet – og køen med den, stille.
    /// Her leses bare køen, én endring om gangen, så verken resten av fila eller én skadet endring tar med seg
    /// det Tor har gjort uten nett. Svarer nil når fila ikke er JSON eller ikke har nøkkelen.
    /// Kall denne bare når vanlig lesing av fila feilet, og før noe skrives til fila igjen.
    public static func reddKo(fra data: Data, nokkel: String, app: String) -> [VentendeOp]? {
        guard let rot = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            Feillogg.logg("\(app): hurtigbufferen", "Fila på enheten kunne ikke leses. Køen for endringer uten nett kunne ikke reddes.",
                          detaljer: ["bytes": String(data.count)])
            return nil
        }
        let liste = rot[nokkel] as? [Any] ?? []
        let reddet = liste.compactMap { e -> VentendeOp? in
            guard JSONSerialization.isValidJSONObject(e), let d = try? JSONSerialization.data(withJSONObject: e) else { return nil }
            return try? JSONDecoder().decode(VentendeOp.self, from: d)
        }
        Feillogg.logg("\(app): hurtigbufferen", "Fila på enheten kunne ikke leses helt. Køen for endringer uten nett er reddet.",
                      detaljer: ["i_koen": String(liste.count), "reddet": String(reddet.count), "bytes": String(data.count)])
        return rot[nokkel] == nil ? nil : reddet
    }

    /// Serveren er nede eller opptatt et øyeblikk (408, 429, 5xx): behold endringen og prøv igjen senere
    /// (gjennomgangen 7.12.2026). Andre koder betyr at serveren har avvist selve endringen.
    public static func midlertidig(httpKode: Int) -> Bool {
        httpKode == 408 || httpKode == 429 || httpKode >= 500
    }
}
