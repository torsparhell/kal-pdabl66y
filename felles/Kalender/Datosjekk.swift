import Foundation

/// Finner ukedager som ikke stemmer med datoen ved siden av (Tor 7.12.2026):
/// «onsdag 9. desember 2027» (9.12.2027 er en torsdag) eller «tirsdag 3.6» (3.6 er en onsdag).
/// Gratis og på enheten – bare kalenderregning. Gjetter ikke hva som er riktig, men gir valgene:
/// riktig år, datoen slik den står, og nærmeste dag med ukedagen som står.
enum Datosjekk {
    struct Avvik: Codable, Hashable, Sendable {
        /// Slik det står i teksten, f.eks. «onsdag 9. desember 2027»
        var skrevet: String
        /// Ukedagen datoen faktisk har, f.eks. «torsdag»
        var faktiskUkedag: String
        /// Datoen slik den står (starten av dagen)
        var skrevetDato: Date
        /// Dager det kan være (starten av dagen), det mest sannsynlige først
        var forslag: [Date]
    }

    private static let ukedager: [String: Int] = [
        "søndag": 1, "mandag": 2, "tirsdag": 3, "onsdag": 4, "torsdag": 5, "fredag": 6, "lørdag": 7
    ]
    private static let måneder: [String: Int] = [
        "januar": 1, "februar": 2, "mars": 3, "april": 4, "mai": 5, "juni": 6, "juli": 7, "august": 8,
        "september": 9, "oktober": 10, "november": 11, "desember": 12,
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "sept": 9,
        "okt": 10, "nov": 11, "des": 12
    ]

    /// Bare hele ukedagsnavn – «tor» og «man» er for ofte navn og vanlige ord.
    /// Ukedag, ev. «den», dag med punktum, og måned som tall eller navn, ev. år.
    private static let mønster: NSRegularExpression? = {
        let dag = "(mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag)"
        let mnd = "(januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember|jan|feb|mar|apr|jun|jul|aug|sept|sep|okt|nov|des)"
        let p = "(?<![\\p{L}])" + dag + ",?\\s+(?:den\\s+)?(\\d{1,2})\\.\\s*(?:(\\d{1,2})(?:\\.(\\d{4}|\\d{2}))?(?![\\d])|" + mnd + "\\.?(?:\\s+(\\d{4}))?)"
        return try? NSRegularExpression(pattern: p, options: [.caseInsensitive])
    }()

    /// Alle avvik i teksten. `sendt` brukes til å finne året når det ikke står.
    static func finn(i tekst: String, sendt: Date) -> [Avvik] {
        guard let re = mønster else { return [] }
        let cal = CalendarMath.cal
        let ns = tekst as NSString
        let idag = cal.startOfDay(for: Date())
        let sendtDag = cal.startOfDay(for: sendt)
        var ut: [Avvik] = []
        for m in re.matches(in: tekst, range: NSRange(location: 0, length: ns.length)) {
            func g(_ i: Int) -> String? {
                let r = m.range(at: i)
                return r.location == NSNotFound ? nil : ns.substring(with: r)
            }
            guard let ukedagNavn = g(1)?.lowercased(), let ukedag = ukedager[ukedagNavn],
                  let dagNr = g(2).flatMap({ Int($0) }), (1...31).contains(dagNr) else { continue }
            let månedNr: Int? = g(3).flatMap { Int($0) } ?? g(5).flatMap { måneder[$0.lowercased()] }
            guard let måned = månedNr, (1...12).contains(måned) else { continue }
            var år: Int? = (g(4) ?? g(6)).flatMap { Int($0) }
            if let a = år, a < 100 { år = 2000 + a }
            let skrevetÅr = år != nil

            // Uten år: neste gang datoen kommer etter sendedatoen (litt slakk for «forrige tirsdag»)
            let året: Int = år ?? {
                let a = cal.component(.year, from: sendt)
                if let d = cal.date(from: DateComponents(year: a, month: måned, day: dagNr)),
                   d < cal.date(byAdding: .day, value: -30, to: sendtDag)! { return a + 1 }
                return a
            }()
            guard let dato = cal.date(from: DateComponents(year: året, month: måned, day: dagNr)),
                  cal.component(.day, from: dato) == dagNr else { continue }   // f.eks. 31.6 finnes ikke
            let faktisk = cal.component(.weekday, from: dato)
            guard faktisk != ukedag else { continue }
            // «onsdag 30. desember» i en e-post fra 4. januar er forrige uke, ikke neste desember (kontroll 22.12.2026)
            if !skrevetÅr, let iFjor = cal.date(from: DateComponents(year: året - 1, month: måned, day: dagNr)),
               cal.component(.day, from: iFjor) == dagNr, cal.component(.weekday, from: iFjor) == ukedag,
               iFjor <= sendtDag, iFjor >= cal.date(byAdding: .day, value: -60, to: sendtDag)! { continue }

            var forslag: [Date] = []
            // 1) Feil år: samme dato et år før eller etter, med riktig ukedag, ikke langt fra sendedatoen
            if skrevetÅr {
                for delta in [-1, 1] {
                    if let d = cal.date(from: DateComponents(year: året + delta, month: måned, day: dagNr)),
                       cal.component(.weekday, from: d) == ukedag,
                       d >= cal.date(byAdding: .day, value: -30, to: sendtDag)!,
                       d <= cal.date(byAdding: .day, value: 400, to: sendtDag)! {
                        forslag.append(d)
                    }
                }
            }
            // 2) Datoen er riktig, ukedagen feil
            forslag.append(dato)
            // 3) Ukedagen er riktig, datoen feil: nærmeste dag med den ukedagen (høyst 3 dager unna)
            let diff = ((ukedag - faktisk) + 7) % 7          // 1…6 dager fram
            let flytt = diff <= 3 ? diff : diff - 7          // −3…3
            if let d = cal.date(byAdding: .day, value: flytt, to: dato) { forslag.append(d) }

            forslag = forslag.reduce(into: [Date]()) { if !$0.contains($1) && $1 >= idag { $0.append($1) } }
            guard !forslag.isEmpty else { continue }
            ut.append(Avvik(skrevet: ns.substring(with: m.range).trimmingCharacters(in: .whitespaces),
                            faktiskUkedag: KalFmt.nb("EEEE").string(from: dato),
                            skrevetDato: dato, forslag: forslag))
        }
        return ut
    }

    /// Avviket som gjelder akkurat denne dagen (forslaget som ble funnet i e-posten), om det finnes
    static func avvik(for dag: Date, i tekst: String, sendt: Date) -> Avvik? {
        let cal = CalendarMath.cal
        let start = cal.startOfDay(for: dag)
        let alle = finn(i: tekst, sendt: sendt)
        return alle.first { $0.skrevetDato == start || $0.forslag.contains(start) }
    }

    /// Kort tekst til knappene, f.eks. «Ons 9. des 2026»
    static func knapp(_ d: Date) -> String {
        let dott = CharacterSet(charactersIn: ".")
        let ukedag = KalFmt.nb("EEE").string(from: d).trimmingCharacters(in: dott)
        let måned = KalFmt.nb("MMM").string(from: d).trimmingCharacters(in: dott)
        let c = CalendarMath.cal.dateComponents([.day, .year], from: d)
        return ukedag.capitalizedFirstLetter + " \(c.day ?? 0). \(måned) \(c.year ?? 0)"
    }

    /// Hele forklaringen, f.eks. «Det står «onsdag 9. desember 2027», men den dagen er en torsdag.»
    static func forklaring(_ a: Avvik) -> String {
        "Det står «\(a.skrevet)», men den dagen er en \(a.faktiskUkedag). Hvilken dag er riktig?"
    }
}

private extension String {
    var capitalizedFirstLetter: String { prefix(1).uppercased() + dropFirst() }
}
