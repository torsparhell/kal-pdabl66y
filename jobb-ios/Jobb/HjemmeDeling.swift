import Foundation
import Security
import Felles

/// Det Hjemme på iPaden får: de neste vaktene fra TPO-kopien og Dagsverk-skjermen, gjennom Tors
/// egen iCloud-nøkkelring (Tor 27.12.2026). Se `felles/Sources/Felles/JobbDeling.swift`.
@MainActor
enum HjemmeDeling {
    /// Linja i Jobbs innstillinger: hva som ble delt sist, eller feilkoden. Ingen innhold.
    nonisolated static let statusNokkel = "hjemme.status"
    nonisolated static let skjermDatoNokkel = "hjemme.skjermDato"

    /// Hver gang appen blir aktiv: vaktene og det siste Dagsverk-bildet skrives om noe mangler eller er endret
    static func aktiv(_ tpo: TPOSnapshot?) {
        if let t = tpo ?? TPOStore.load() { vakter(t) }
        if let dato = UserDefaults.standard.string(forKey: skjermDatoNokkel), dato >= TPOFormat.today(),
           let bilde = DagsverkCache.load() {
            skjerm(bilde.html, dato: dato)
        }
    }

    static func vakter(_ tpo: TPOSnapshot) {
        var d = JobbDeling.les() ?? JobbDeling()
        let idag = TPOFormat.today(), igar = TPOFormat.today(-1), na = Date()
        d.vakter = Array(tpo.mine.filter { $0.dato >= igar }.sorted { $0.dato < $1.dato }.flatMap { dag in
            dag.dagsverk.compactMap { v -> JobbDeling.Vakt? in
                guard let start = TPOTime.date(v.start), let slutt = TPOTime.date(v.slutt) else { return nil }
                // Gårsdagens vakt er med så lenge den pågår over midnatt
                guard dag.dato >= idag || slutt > na else { return nil }
                return JobbDeling.Vakt(dato: dag.dato, nummer: v.id, start: start, slutt: slutt, fra: v.fra, til: v.til,
                                       oppgaver: TPODagDetalj.rader(v).map { .init(tid: $0.tid, strekning: $0.strekning, tekst: $0.tekst) })
            }
        }.prefix(10))
        d.hentet = tpo.hentetDato
        lagre(d)
    }

    static func skjerm(_ html: String, dato: String) {
        UserDefaults.standard.set(dato, forKey: skjermDatoNokkel)
        var d = JobbDeling.les() ?? JobbDeling()
        d.skjermer[dato] = html
        lagre(d)
    }

    private static func lagre(_ ny: JobbDeling) {
        var d = ny
        // Bare i dag og framover (og vakta som pågår), høyst to skjermer – nøkkelringen er for små ting
        let idag = TPOFormat.today()
        let pagaende = Set(d.vakter.filter { $0.slutt > Date() }.map(\.dato))
        let beholdes = d.skjermer.keys.filter { $0 >= idag || pagaende.contains($0) }.sorted().prefix(2)
        d.skjermer = d.skjermer.filter { beholdes.contains($0.key) }
        let status = d.lagre()
        let tid = Date().formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "nb_NO")))
        let linje = status == errSecSuccess
            ? "Delt \(tid): \(d.vakter.count) vakter og \(d.skjermer.count) dagsverkskjermer"
            : "Delingen feilet \(tid) (kode \(status))"
        UserDefaults.standard.set(linje, forKey: statusNokkel)
    }
}
