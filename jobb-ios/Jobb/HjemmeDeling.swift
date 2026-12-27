import Foundation
import Felles

/// Det Hjemme på iPaden får: de neste vaktene fra TPO-kopien og Dagsverk-skjermen, gjennom Tors
/// egen iCloud-nøkkelring (Tor 27.12.2026). Se `felles/Sources/Felles/JobbDeling.swift`.
@MainActor
enum HjemmeDeling {
    static func vakter(_ tpo: TPOSnapshot) {
        var d = JobbDeling.les() ?? JobbDeling()
        let idag = TPOFormat.today()
        d.vakter = Array(tpo.mine.filter { $0.dato >= idag }.sorted { $0.dato < $1.dato }.flatMap { dag in
            dag.dagsverk.compactMap { v -> JobbDeling.Vakt? in
                guard let start = TPOTime.date(v.start), let slutt = TPOTime.date(v.slutt) else { return nil }
                return JobbDeling.Vakt(dato: dag.dato, nummer: v.id, start: start, slutt: slutt, fra: v.fra, til: v.til,
                                       oppgaver: TPODagDetalj.rader(v).map { .init(tid: $0.tid, strekning: $0.strekning, tekst: $0.tekst) })
            }
        }.prefix(10))
        d.hentet = tpo.hentetDato
        lagre(d)
    }

    static func skjerm(_ html: String, dato: String) {
        var d = JobbDeling.les() ?? JobbDeling()
        d.skjermer[dato] = html
        lagre(d)
    }

    private static func lagre(_ ny: JobbDeling) {
        var d = ny
        // Bare i dag og framover, og høyst to skjermer – nøkkelringen er for små ting
        let idag = TPOFormat.today()
        let beholdes = d.skjermer.keys.filter { $0 >= idag }.sorted().prefix(2)
        d.skjermer = d.skjermer.filter { beholdes.contains($0.key) }
        if d != JobbDeling.les() { d.lagre() }
    }
}
