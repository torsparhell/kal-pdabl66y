import Foundation

#if os(iOS)
// Bare iPhone: Jobb-appen finnes bare der. Mac-appen ser detaljene i notatene til hendelsen.

/// Lagrer detaljene om vaktene fra Jobb-appen i selve hendelsen i jobbkalenderen (Tor 7.12.2026).
/// Detaljene står i notatfeltet mellom to merkelinjer, under det som ellers står der. Bare den delen
/// endres, så egne notater blir stående. Er vakta endret i TPO og ikke merket «Sett» i Jobb, står det
/// øverst i den delen. Da ser du det også på Mac, i Brev og i Google Kalender.
/// Gratis og uten server: Jobb → delt nøkkelring på telefonen → Almanakk → din egen Google-kalender.
@MainActor
final class JobbSynk {
    static let shared = JobbSynk()

    static let startMerke = "––– Fra Jobb –––"
    static let sluttMerke = "––– slutt Jobb –––"

    /// Jobbkalenderen er kalenderen med «jobb» i navnet (samme regel som «Se i Jobb»)
    static func erJobb(_ navn: String) -> Bool { navn.range(of: "jobb", options: .caseInsensitive) != nil }

    /// Det som er skrevet (eller prøvd) i denne økta, så samme tekst ikke sendes om og om igjen
    private var sendt: [String: String] = [:]
    private var kjører = false

    func kjør(_ store: CalendarStore) {
        guard !kjører, let jobb = JobbDetaljer.load() else { return }
        let jobbKal = store.calendars.filter { Self.erJobb($0.name) && $0.writable }
        guard !jobbKal.isEmpty else { return }
        let keys = Set(jobbKal.map(\.id))

        let idag = CalendarMath.cal.startOfDay(for: Date())
        let fra = CalendarMath.add(.day, -1, to: idag)
        let til = CalendarMath.add(.day, 62, to: idag)
        var sett = Set<String>()
        var jobber: [(CalEvent, GCalendar, String)] = []
        // Dagene Jobb har vakter for: bare der vet vi at en vakt er borte fra TPO
        let dekket = jobb.vakter.map(\.start).min().flatMap { a in
            jobb.vakter.map(\.slutt).max().map { b in CalendarMath.cal.startOfDay(for: a)..<CalendarMath.add(.day, 1, to: CalendarMath.cal.startOfDay(for: b)) }
        }
        for (dag, liste) in store.byDay where dag >= fra && dag < til {
            for e in liste where keys.contains(e.calendarKey) && !e.allDay && sett.insert(e.id).inserted {
                guard let kal = store.calendar(e.calendarKey) else { continue }
                let ny: String
                if let t = jobb.treff(start: e.start, end: e.end) {
                    ny = Self.flett(e.notes, blokk: Self.blokk(t.linjer, t.avvik))
                } else if let dekket, dekket.contains(e.start), (e.notes ?? "").contains(Self.startMerke) {
                    // Vakta er borte fra TPO: ta bort «Fra Jobb»-delen, egne notater blir stående (gjennomgang 12.12.2026)
                    ny = Self.utenBlokk(e.notes)
                } else {
                    continue
                }
                guard ny != (e.notes ?? ""), sendt[e.id] != ny else { continue }
                jobber.append((e, kal, ny))
            }
        }
        guard !jobber.isEmpty else { return }
        kjører = true
        Task {
            // Noen få om gangen, med pause mellom, så Google ikke stopper oss («Quota exceeded», Tor 7.12.2026).
            // Resten tas neste gang kalenderen oppdateres.
            for (e, kal, ny) in jobber.prefix(8) {
                do {
                    _ = try await GoogleCalendarAPI.patch(e.eventID, in: kal, fields: ["description": ny], send: false)
                    sendt[e.id] = ny
                } catch {
                    // Google ber oss vente, eller ingen nett: prøv igjen neste gang, ikke nå
                    if CalendarStore.erTravel(error) || error is URLError { break }
                    sendt[e.id] = ny   // annen feil: ikke prøv samme tekst om igjen i denne økta
                }
                try? await Task.sleep(for: .seconds(1.5))
            }
            kjører = false
        }
    }

    static func blokk(_ linjer: [String], _ avvik: [String]) -> String {
        var ut = [startMerke]
        if !avvik.isEmpty {
            ut.append("⚠️ ENDRET I TPO – ikke kvittert i Jobb")
            ut.append(contentsOf: avvik)
            ut.append("")
        }
        ut.append(contentsOf: linjer)
        ut.append(sluttMerke)
        return ut.joined(separator: "\n")
    }

    /// Bytter ut Jobb-delen i notatene (eller legger den til nederst). Resten av notatene røres ikke.
    static func flett(_ notater: String?, blokk: String) -> String {
        let egne = utenBlokk(notater)
        return egne.isEmpty ? blokk : egne + "\n\n" + blokk
    }

    /// Notatene uten Jobb-delen
    static func utenBlokk(_ notater: String?) -> String {
        var egne = notater ?? ""
        if let s = egne.range(of: startMerke) {
            let slutt = egne.range(of: sluttMerke, range: s.upperBound..<egne.endIndex)?.upperBound ?? egne.endIndex
            egne.removeSubrange(s.lowerBound..<slutt)
        }
        return egne.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
#endif
