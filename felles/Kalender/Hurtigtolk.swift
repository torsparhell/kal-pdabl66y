import Foundation

/// Tolker en hendelse skrevet på norsk, som i Fantastical (Tor 2.12.2026):
/// «Styremøte fredag kl 18–20 på Folkets hus /jobb», «Lunsj med Per i morgen 12:30 i 1 time»,
/// «Tannlege 14. jan kl 9», «Ferie 3.7–17.7», «Kino i kveld».
/// Det som ikke er dato, tid, varighet, sted eller kalender, blir tittelen.
enum Hurtigtolk {
    struct Resultat: Equatable {
        var title: String
        var start: Date
        var end: Date
        var allDay: Bool
        var location: String
        /// Teksten etter «/», til å finne kalenderen (f.eks. «jobb»)
        var calendarHint: String?
        /// Om noe dato/tid faktisk ble funnet (for forhåndsvisningen)
        var fantTid: Bool
    }

    private static let måneder: [(String, Int)] = [
        ("januar", 1), ("februar", 2), ("mars", 3), ("april", 4), ("mai", 5), ("juni", 6), ("juli", 7),
        ("august", 8), ("september", 9), ("oktober", 10), ("november", 11), ("desember", 12),
        ("jan", 1), ("feb", 2), ("mar", 3), ("apr", 4), ("jun", 6), ("jul", 7), ("aug", 8),
        ("sep", 9), ("sept", 9), ("okt", 10), ("nov", 11), ("des", 12)
    ]
    /// Ukedag → Calendar.weekday (søndag = 1)
    private static let ukedager: [(String, Int)] = [
        ("mandag", 2), ("tirsdag", 3), ("onsdag", 4), ("torsdag", 5), ("fredag", 6), ("lørdag", 7), ("søndag", 1),
        ("man", 2), ("tir", 3), ("ons", 4), ("tor", 5), ("fre", 6), ("lør", 7), ("søn", 1)
    ]

    /// `standardDag`: dagen som er markert i kalenderen. Står det ingen dag i teksten, legges hendelsen der
    /// i stedet for i dag (Tor 17.12.2026: + med en dag markert foreslo dagens dato).
    static func tolk(_ tekst: String, nå: Date = Date(), standardDag: Date? = nil) -> Resultat {
        let cal = CalendarMath.cal
        var rest = " " + tekst.replacingOccurrences(of: "–", with: "-") + " "
        let idag = cal.startOfDay(for: nå)

        var dag: Date?
        var sluttDag: Date?
        var startTid: (Int, Int)?
        var sluttTid: (Int, Int)?
        var varighet: TimeInterval?
        var sted = ""
        var kalender: String?

        /// Finner første treff, fjerner det fra teksten og gir gruppene tilbake
        func ta(_ mønster: String) -> [String?]? {
            guard let re = Mønsterlager.hent(mønster) else { return nil }
            let ns = rest as NSString
            guard let m = re.firstMatch(in: rest, range: NSRange(location: 0, length: ns.length)) else { return nil }
            var grupper: [String?] = []
            for i in 0..<m.numberOfRanges {
                let r = m.range(at: i)
                grupper.append(r.location == NSNotFound ? nil : ns.substring(with: r))
            }
            rest = ns.replacingCharacters(in: m.range, with: " ")
            return grupper
        }
        func tall(_ s: String?) -> Int? { s.flatMap { Int($0) } }
        func månedNr(_ s: String?) -> Int? {
            guard let s = s?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) else { return nil }
            return måneder.first { $0.0 == s }?.1
        }
        func lagDato(_ d: Int, _ m: Int, _ år: Int?) -> Date? {
            var c = cal.dateComponents([.year], from: nå)
            if let år { c.year = år < 100 ? 2000 + år : år }
            c.month = m; c.day = d
            guard var dato = cal.date(from: c), cal.component(.day, from: dato) == d else { return nil }
            // Uten årstall og allerede passert: neste år
            if år == nil, dato < idag { dato = CalendarMath.add(.year, 1, to: dato) }
            return dato
        }
        func ukedag(_ navn: String, neste: Bool) -> Date? {
            guard let wd = ukedager.first(where: { $0.0 == navn.lowercased() })?.1 else { return nil }
            let nåWd = cal.component(.weekday, from: idag)
            var diff = (wd - nåWd + 7) % 7
            if neste && diff == 0 { diff = 7 }
            return CalendarMath.add(.day, diff, to: idag)
        }

        // Kalender: «/jobb»
        if let g = ta(#"\s/(\S+)"#) { kalender = g[1] }

        // Varighet: «i 2 timer», «i 30 min», «i en time», «i en halvtime»
        if let g = ta(#"\si\s+(\d+(?:[.,]\d+)?)\s*(timer|time|t|minutter|min|m)\b"#) {
            let n = Double((g[1] ?? "").replacingOccurrences(of: ",", with: ".")) ?? 1
            varighet = (g[2] ?? "").lowercased().hasPrefix("t") ? n * 3600 : n * 60
        } else if ta(#"\si\s+en\s+halvtime\b"#) != nil {
            varighet = 1800
        } else if ta(#"\si\s+en\s+time\b"#) != nil {
            varighet = 3600
        }

        // Datoområde: «3.7-17.7», «3. juli - 17. juli»
        let ord = #"(januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember|jan|feb|mar|apr|jun|jul|aug|sept|sep|okt|nov|des)\.?"#
        if let g = ta(#"\s(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?\s*-\s*(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?=\s)"#),
           let a = tall(g[1]), let b = tall(g[2]), let c = tall(g[4]), let e = tall(g[5]), b <= 12, e <= 12 {
            dag = lagDato(a, b, tall(g[3])); sluttDag = lagDato(c, e, tall(g[6]) ?? tall(g[3]))
        } else if let g = ta(#"\s(\d{1,2})\.?\s*"# + ord + #"(?:\s+(\d{4}))?\s*-\s*(\d{1,2})\.?\s*"# + ord + #"(?:\s+(\d{4}))?(?=\s)"#),
                  let a = tall(g[1]), let m1 = månedNr(g[2]), let c = tall(g[4]), let m2 = månedNr(g[5]) {
            dag = lagDato(a, m1, tall(g[3])); sluttDag = lagDato(c, m2, tall(g[6]) ?? tall(g[3]))
        }

        // «28.12.2026–3.1» går over nyttår: uten årstall på slutten ble bare første dag med (kontroll 22.12.2026)
        if let a = dag, let b = sluttDag, b < a, let nesteAar = cal.date(byAdding: .year, value: 1, to: b), nesteAar >= a {
            sluttDag = nesteAar
        }

        // Ukedag med klokkeslett rett etter: «fre 19», «fredag kl 18-20», «tor 9:30» (Tor 7.12.2026).
        // Korte ukedager («tor», «man») teller bare med et klokkeslett etter, så navnet Tor og «man» ikke blir datoer.
        if dag == nil, startTid == nil,
           let g = ta(#"\s(?:(neste)\s+|på\s+)?(mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag|man|tir|ons|tor|fre|lør|søn)\.?\s+(?:kl\.?\s*)?(\d{1,2})(?!\.?\s*(?:jan|feb|mar|apr|mai|jun|jul|aug|sep|okt|nov|des))(?:[:.](\d{2}))?(?:\s*(?:-|til)\s*(?:kl\.?\s*)?(\d{1,2})(?:[:.](\d{2}))?)?(?=\s)"#),
           let h = tall(g[3]), h < 24 {
            dag = ukedag(g[2] ?? "", neste: g[1] != nil)
            startTid = (h, tall(g[4]) ?? 0)
            if let h2 = tall(g[5]), h2 <= 24 { sluttTid = (h2 % 24, tall(g[6]) ?? 0) }
        }

        // Tidsrom: «kl 18-20», «18:00-20:30», «fra 13 til 15»
        if startTid == nil, let g = ta(#"\s(?:fra\s+)?(?:kl\.?\s*)?(\d{1,2})(?:[:.](\d{2}))?\s*(?:-|til)\s*(?:kl\.?\s*)?(\d{1,2})(?:[:.](\d{2}))?(?=\s)"#),
           let h1 = tall(g[1]), let h2 = tall(g[3]), h1 < 24, h2 <= 24 {
            startTid = (h1, tall(g[2]) ?? 0); sluttTid = (h2 % 24, tall(g[4]) ?? 0)
        } else if startTid == nil, let g = ta(#"\skl\.?\s*(\d{1,2})(?:[:.](\d{2}))?(?=\s)"#), let h = tall(g[1]), h < 24 {
            startTid = (h, tall(g[2]) ?? 0)
        } else if startTid == nil, let g = ta(#"\s(\d{1,2}):(\d{2})(?=\s)"#), let h = tall(g[1]), h < 24 {
            startTid = (h, tall(g[2]) ?? 0)
        }

        // Enkeltdato
        if dag == nil {
            if ta(#"\si\s+overmorgen\b"#) != nil { dag = CalendarMath.add(.day, 2, to: idag) }
            else if ta(#"\si\s+morgen\b"#) != nil { dag = CalendarMath.add(.day, 1, to: idag) }
            else if ta(#"\si\s+dag\b"#) != nil { dag = idag }
            else if ta(#"\si\s+kveld\b"#) != nil { dag = idag; if startTid == nil { startTid = (19, 0) } }
            else if let g = ta(#"\som\s+(\d+)\s+(dager|dag|uker|uke)\b"#), let n = tall(g[1]) {
                dag = CalendarMath.add(.day, (g[2] ?? "").lowercased().hasPrefix("u") ? n * 7 : n, to: idag)
            } else if let g = ta(#"\s(\d{1,2})\.?\s*"# + ord + #"(?:\s+(\d{4}))?(?=\s)"#), let a = tall(g[1]), let m = månedNr(g[2]) {
                dag = lagDato(a, m, tall(g[3]))
            } else if let g = ta(#"\s(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?=\s)"#), let a = tall(g[1]), let m = tall(g[2]), m <= 12 {
                dag = lagDato(a, m, tall(g[3]))
            } else if let g = ta(#"\s(?:(neste)\s+|på\s+)?(mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag)\b"#) {
                dag = ukedag(g[2] ?? "", neste: g[1] != nil)
            }
        }

        // Sted: «på Folkets hus», «hos Per», «@ Kafé» (stor forbokstav etter på/hos, så «på mandag» ikke blir et sted)
        if let g = ta(#"\s@\s*([^/]+?)\s*$"#) {
            sted = (g[1] ?? "").trimmingCharacters(in: .whitespaces)
        } else if let re = try? NSRegularExpression(pattern: #"\s(?:på|hos)\s+(\p{Lu}[^/]*?)\s*$"#),
                  let m = re.firstMatch(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) {
            let ns = rest as NSString
            sted = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            rest = ns.replacingCharacters(in: m.range, with: " ")
        }

        // Tittel: det som er igjen
        var tittel = rest.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for hale in [" kl", " kl.", " fra", " på", " i", " den", ",", " -"] where tittel.lowercased().hasSuffix(hale) {
            tittel = String(tittel.dropLast(hale.count))
        }
        tittel = tittel.trimmingCharacters(in: CharacterSet(charactersIn: " ,-"))

        let fantTid = dag != nil || startTid != nil
        if dag == nil, let d = standardDag, !cal.isDate(d, inSameDayAs: idag) { dag = cal.startOfDay(for: d) }
        // Bygg tidene
        if case let (h, m)? = startTid {
            var startDag = dag ?? idag
            var start = cal.date(bySettingHour: h, minute: m, second: 0, of: startDag) ?? startDag
            // Bare klokkeslett, og det har vært i dag: i morgen
            if dag == nil && start < nå {
                startDag = CalendarMath.add(.day, 1, to: startDag)
                start = cal.date(bySettingHour: h, minute: m, second: 0, of: startDag) ?? start
            }
            var end: Date
            if case let (h2, m2)? = sluttTid {
                end = cal.date(bySettingHour: h2, minute: m2, second: 0, of: sluttDag ?? startDag) ?? start
                if end <= start { end = CalendarMath.add(.day, 1, to: end) }   // over midnatt (nattevakt)
            } else {
                end = start.addingTimeInterval(varighet ?? 3600)
            }
            return Resultat(title: tittel, start: start, end: end, allDay: false, location: sted,
                            calendarHint: kalender, fantTid: fantTid)
        }
        let første = dag ?? idag
        let siste = max(sluttDag ?? første, første)
        return Resultat(title: tittel, start: første, end: siste, allDay: true, location: sted,
                        calendarHint: kalender, fantTid: fantTid)
    }

    /// Kalenderen som passer best til «/jobb» (navnet starter med eller inneholder teksten)
    static func kalender(for hint: String?, blant kalendere: [GCalendar]) -> GCalendar? {
        guard let h = hint?.lowercased(), !h.isEmpty else { return nil }
        return kalendere.first { $0.name.lowercased().hasPrefix(h) }
            ?? kalendere.first { $0.name.lowercased().contains(h) }
    }
}

extension Hurtigtolk.Resultat {
    /// Som utkast til skjemaet (heldags: slutt = siste dag, som skjemaet viser det)
    var draft: EventDraft {
        EventDraft(title: title, start: start, end: end, allDay: allDay, location: location)
    }
}

/// Tolker tittelen mens du skriver i skjemaet for ny hendelse (Tor 7.12.2026, skisse A1):
/// «Middag med Christian fre 19 på Lorry /jobb» fyller ut tid, sted og kalender med en gang.
/// Det du har endret for hånd, overskrives ikke før tolkningen faktisk endrer seg.
struct TittelTolkning {
    private(set) var sist: Hurtigtolk.Resultat?
    private let start: Date, slutt: Date, heldag: Bool

    init(_ draft: EventDraft) {
        start = draft.start; slutt = draft.end; heldag = draft.allDay
    }

    mutating func oppdater(_ draft: inout EventDraft, kalenderKey: inout String, kalendere: [GCalendar], nå: Date = Date()) {
        let r = Hurtigtolk.tolk(draft.title, nå: nå)
        let forrige = sist
        if r.fantTid {
            if forrige?.fantTid != true || forrige?.start != r.start || forrige?.end != r.end || forrige?.allDay != r.allDay {
                if r.allDay && r.start == r.end && !heldag {
                    // Bare en dag («i morgen», «fredag»): behold klokkeslettet, flytt dagen
                    let cal = CalendarMath.cal
                    let t = cal.dateComponents([.hour, .minute], from: start)
                    let ny = cal.date(bySettingHour: t.hour ?? 9, minute: t.minute ?? 0, second: 0, of: r.start) ?? r.start
                    draft.allDay = false
                    draft.start = ny
                    draft.end = ny.addingTimeInterval(slutt.timeIntervalSince(start))
                } else {
                    draft.allDay = r.allDay
                    draft.start = r.start
                    draft.end = r.end
                }
            }
        } else if forrige?.fantTid == true {
            draft.allDay = heldag
            draft.start = start
            draft.end = slutt
        }
        let forrigeSted = forrige?.location ?? ""
        if r.location != forrigeSted, draft.location.isEmpty || draft.location == forrigeSted {
            draft.location = r.location
        }
        if r.calendarHint != forrige?.calendarHint,
           let c = Hurtigtolk.kalender(for: r.calendarHint, blant: kalendere) {
            kalenderKey = c.id
        }
        sist = r
    }

    /// Ordene som ble til tid, sted og kalender tas ut av tittelen når hendelsen lagres
    func ferdigTittel(_ tittel: String) -> String {
        guard let r = sist, r.fantTid || !r.location.isEmpty || r.calendarHint != nil,
              !r.title.isEmpty else { return tittel }
        return r.title
    }
}

/// Ferdig bygde mønstre (ytelse 22.12.2026): tolkningen kjøres for hvert tegn i tittelfeltet, og før ble 15–20
/// mønstre bygget på nytt hver gang.
enum Mønsterlager {
    private static let lås = NSLock()
    nonisolated(unsafe) private static var ferdige: [String: NSRegularExpression] = [:]

    static func hent(_ mønster: String) -> NSRegularExpression? {
        lås.lock(); defer { lås.unlock() }
        if let re = ferdige[mønster] { return re }
        guard let re = try? NSRegularExpression(pattern: mønster, options: [.caseInsensitive]) else { return nil }
        ferdige[mønster] = re
        return re
    }
}
