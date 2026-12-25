import Foundation

/// Regnereglene for listevisningen (alle dagene nedover). Delt av iPhone (`ListeVisning`) og Mac (`MacListeVisning`),
/// så dagene, rekkefølgen og hvor langt lista går, er like (Tor 22.12.2026).
enum Listelogikk {
    /// Dagene i lista: et år bakover og to år fram. `med`: en dag utenfor (fra søk eller minikalenderen) strekker lista
    /// dit, med to måneder i tillegg.
    static func dager(idag: Date = Date(), med: Date? = nil) -> [Date] {
        let cal = CalendarMath.cal
        let start = cal.startOfDay(for: idag)
        var fra = -365, til = 730
        if let med, let n = cal.dateComponents([.day], from: start, to: cal.startOfDay(for: med)).day {
            if n < fra { fra = n - 60 }
            if n > til { til = n + 60 }
        }
        return (fra...til).map { CalendarMath.add(.day, $0, to: start) }
    }

    /// Én dag i lista på Mac. `tomMaaned`: hele måneden er tom, og dagen står der for måneden.
    struct Rad: Identifiable, Equatable {
        let dag: Date
        var tomMaaned = false
        var id: Date { dag }
    }

    /// Mac: bare dagene med hendelser, pluss dagene i `alltid` (i dag, valgt dag og den øverst på skjermen).
    /// En måned helt uten hendelser får én rad, så rullingen alltid kommer videre til – og henter – måneden etter.
    static func rader(_ dager: [Date], alltid: Set<Date>, har: (Date) -> Bool) -> [Rad] {
        var ut: [Rad] = []
        var maaned = -1, forste: Date?, fant = false
        func avslutt() { if let forste, !fant { ut.append(Rad(dag: forste, tomMaaned: true)) } }
        for dag in dager {
            let m = CalendarMath.cal.component(.month, from: dag)
            if m != maaned { avslutt(); maaned = m; forste = dag; fant = false }
            if alltid.contains(dag) || har(dag) { ut.append(Rad(dag: dag)); fant = true }
        }
        avslutt()
        return ut
    }

    /// Forslaget fra Gjøreliste tas bort når han har rullet mer enn en uke unna
    static func forbiForslaget(_ forslag: Date, topp: Date) -> Bool {
        abs(CalendarMath.cal.dateComponents([.day], from: forslag, to: topp).day ?? 0) > 7
    }

    /// Hvor kalenderen sto da lista ble forlatt: valgt dag, og hvor mange ganger han har bedt om å gå til en dag
    struct Sted: Equatable { var dato: Date; var hopp: Int }

    /// Dagen lista åpner på: der han var sist – med mindre han har gått til en annen dag i mellomtiden.
    static func startdag(lagret: Date?, forlot: Sted?, naa: Sted, idag: Date) -> Date {
        let uroert = forlot.map { $0 == naa } ?? (naa.hopp == 0 && CalendarMath.cal.isDate(naa.dato, inSameDayAs: idag))
        return CalendarMath.cal.startOfDay(for: uroert ? (lagret ?? naa.dato) : naa.dato)
    }

    /// Timen tidslinjen åpner på en annen dag enn i dag: første hendelse, høyst kl. 7. Det som begynte dagen før,
    /// teller ikke – ellers åpnet den på kl. 00 etter en nattevakt (25.12.2026).
    static func tidslinjeStart(_ hendelser: [CalEvent], dagStart: Date) -> Int {
        let timer = hendelser.filter { $0.start >= dagStart }.map { CalendarMath.cal.component(.hour, from: $0.start) }
        return max(0, min(7, timer.min() ?? 7))
    }

    /// Klokkeslettet på raden, slik det gjelder for denne dagen: «16:00–00:30» på dagen vakta starter, «til 00:30» dagen etter
    static func tid(_ e: CalEvent, paa dag: Date) -> String {
        let start = CalendarMath.cal.startOfDay(for: dag), slutt = CalendarMath.add(.day, 1, to: start)
        let f = KalFmt.nb("HH:mm")
        let begynner = e.start >= start, ferdig = e.end <= slutt
        if e.allDay || (!begynner && !ferdig) { return "hele dagen" }
        if !begynner { return "til " + f.string(from: e.end) }
        if ferdig || e.end.timeIntervalSince(e.start) < 86400 { return f.string(from: e.start) + "–" + f.string(from: e.end) }
        return "fra " + f.string(from: e.start)
    }
}
