import Foundation

/// Rader som slettes sammen (flere valgt i Hjem på Mac) og hentes tilbake med ett trykk på Angre, der de sto
/// (kontroll 26.12.2026, slett3-2). Ren logikk uten skjerm og nett, prøvd i tester/Tester/Hjem.
enum Angrebunke {
    /// En slettet rad og plassen den sto på i lista.
    struct Slettet<Rad: Identifiable & Equatable>: Equatable {
        var plass: Int
        var rad: Rad
    }

    /// Tar radene ut av lista og husker hvor hver av dem sto. Rader som ikke finnes, hoppes over.
    static func taUt<Rad: Identifiable & Equatable>(_ ider: [Rad.ID], fra liste: [Rad]) -> (igjen: [Rad], slettet: [Slettet<Rad>]) {
        let skal = Set(ider)
        var igjen: [Rad] = [], slettet: [Slettet<Rad>] = []
        for (plass, rad) in liste.enumerated() {
            if skal.contains(rad.id) { slettet.append(Slettet(plass: plass, rad: rad)) } else { igjen.append(rad) }
        }
        return (igjen, slettet)
    }

    /// Angre: alle radene tilbake der de sto. En rad som alt står i lista, legges ikke inn to ganger.
    static func settTilbake<Rad: Identifiable & Equatable>(_ slettet: [Slettet<Rad>], i liste: [Rad]) -> [Rad] {
        var ut = liste
        for s in slettet.sorted(by: { $0.plass < $1.plass }) where !ut.contains(where: { $0.id == s.rad.id }) {
            ut.insert(s.rad, at: min(s.plass, ut.count))
        }
        return ut
    }

    /// Teksten i angre-boblen: én rad som før, flere med antallet.
    static func tekst(antall: Int, siste: String) -> String {
        antall > 1 ? "\(antall) slettet" : "«\(siste)» er slettet"
    }
}

/// Det som kan angres en stund, hver for seg. Samme id kan stå flere ganger (tre trykk på samme steg), og hvert punkt har sin
/// egen frist: fjernet, angret og fjernet igjen gir full ny tid. Brukes også av gjørelista i Hjemme.
struct Angrefrister<Verdi> {
    private var punkter: [(id: String, nr: UUID, verdi: Verdi)] = []

    mutating func legg(_ id: String, _ v: Verdi) -> UUID {
        let nr = UUID()
        punkter.append((id, nr, v))
        return nr
    }
    /// Tiden er ute for akkurat dette punktet. nil: det er angret eller tømt.
    mutating func utløp(_ nr: UUID) -> Verdi? { punkter.firstIndex { $0.nr == nr }.map { punkter.remove(at: $0).verdi } }
    /// Angrer det siste med denne id-en. nil: for sent.
    mutating func angre(_ id: String) -> Verdi? { punkter.lastIndex { $0.id == id }.map { punkter.remove(at: $0).verdi } }
    mutating func tøm() -> [Verdi] { defer { punkter = [] }; return punkter.map(\.verdi) }
    func finnes(_ id: String) -> Bool { punkter.contains { $0.id == id } }
    var alle: [Verdi] { punkter.map(\.verdi) }
}
