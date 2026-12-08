import Foundation

/// Vipps-oppgjøret for én banklinje (Tor 7.12.2026): hvilke arrangementer utbetalingen gjelder, med beløpene fra
/// Vipps sin oppgjørsrapport (public.regnskap_vipps_del). Ett bilag per arrangement – edge `regnskap/omfor` lager
/// bilaget og legger det ved den interne posteringen, så Tor slipper å skrive arrangementet selv.
struct VippsOppgjor: Decodable {
    let utbetalingsnr: Int
    let vippsnr: Int
    let deler: [Del]
    /// Når salget skjedde, fra Vipps-rapporten (Tor 8.12.2026: «innbetalingen kom 7. april, men det var for noe i mars?»)
    let salgsdager: [Salgsdag]?

    struct Salgsdag: Decodable, Identifiable {
        let dato: String
        let belop: Double
        let antall: Int
        var id: String { dato }
        /// «9.3.» fra «2026-03-09»
        var kort: String {
            let d = dato.split(separator: "-")
            guard d.count == 3, let m = Int(d[1]), let dag = Int(d[2]) else { return dato }
            return "\(dag).\(m)."
        }
    }

    struct Del: Decodable, Identifiable {
        let arrangement: String
        let brutto: Double
        let gebyr: Double
        let netto: Double
        /// Nettbutikken (1114150): brutto til Arrangementer og gebyret på 7770 (Tor 7.12.2026). Vippsnummeret: netto.
        let bruttoForing: Bool
        var id: String { arrangement }
        enum CodingKeys: String, CodingKey { case arrangement, brutto, gebyr, netto, bruttoForing = "brutto_foring" }
        /// Beløpet som overføres fra Vipps-salg til Arrangementer
        var overfort: Double { bruttoForing ? brutto : netto }
    }

    static let gebyrKonto = "7770"

    /// Finner utbetalingen ut fra «Utb. <nr>» i bankteksten, ellers beløp og dato
    static func hent(_ linje: Banklinje, belop: Double) async -> VippsOppgjor? {
        guard let data = try? await API.rpc("regnskap_vipps_for_linje",
                                            ["p_belop": belop, "p_dato": linje.dato, "p_tekst": "\(linje.tittel) \(linje.tekst)"]),
              let o = try? JSONDecoder().decode(VippsOppgjor.self, from: data), !o.deler.isEmpty else { return nil }
        return o
    }

    var arrangementer: String {
        let a = deler.map(\.arrangement)
        return a.count <= 1 ? (a.first ?? "") : a.dropLast().joined(separator: ", ") + " og " + a.last!
    }

    /// Linjene i det interne bilaget: overføring til Arrangementer per arrangement, og gebyret på 7770 for nettbutikken
    func linjer(fra: String, til: String) -> [[String: Any]] {
        deler.flatMap { d -> [[String: Any]] in
            var l: [[String: Any]] = []
            if d.overfort > 0 {
                l.append(["debet": fra, "kredit": til, "belop": d.overfort, "tekst": "Vipps \(d.arrangement) – overført fra Vipps-salg"])
            }
            if d.bruttoForing, d.gebyr > 0 {
                l.append(["debet": Self.gebyrKonto, "kredit": fra, "belop": d.gebyr, "tekst": "Vipps-gebyr \(d.arrangement)"])
            }
            return l
        }
    }

    var sumOverfort: Double { deler.reduce(0) { $0 + $1.overfort } }
    var sumGebyr7770: Double { deler.filter(\.bruttoForing).reduce(0) { $0 + $1.gebyr } }
}
