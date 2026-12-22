import SwiftUI

/// Et bilag i Fiken-innboksen eller kasserer-e-posten som trolig hører til et kurs (Tor 5.12.2026:
/// «ta en titt på alle vedleggene … og finn selv ut hva som trolig tilhørte kursene»).
/// Gjettes ut fra datoer i navn, filnavn og tekst (bildets dato, kvitteringsdato), kursord og leverandør.
struct KursBilag: Identifiable, Hashable {
    let id: String
    let kilde: Kilde
    let tittel: String
    let grunn: String
    let dato: String?
    let ikon: String
}

enum KursBilagFinner {
    private static let maaneder = ["jan", "feb", "mar", "apr", "mai", "jun", "jul", "aug", "sep", "okt", "nov", "des"]

    /// (år, måned, dag) funnet i teksten. År er nil når teksten bare har dag og måned («21 okt»).
    /// Svaret huskes per tekst (ytelse 2026-12-22-yt-regnskap-13, -19 og -21): den samme bilagsteksten ble lest med fem
    /// regex-søk på nytt for hvert kurs, i hver runde av «klare bilag» og ved hvert tastetrykk på banklinjesiden.
    static func datoer(i tekst: String) -> [(Int?, Int, Int)] {
        huskLas.lock()
        if let d = datoHusk[tekst] { huskLas.unlock(); return d }
        huskLas.unlock()
        let d = finnDatoer(i: tekst)
        huskLas.lock()
        if datoHusk.count > 800 { datoHusk.removeAll() }
        datoHusk[tekst] = d
        huskLas.unlock()
        return d
    }
    private static let huskLas = NSLock()
    nonisolated(unsafe) private static var datoHusk: [String: [(Int?, Int, Int)]] = [:]
    nonisolated(unsafe) private static var tekstHusk: [String: Forberedt] = [:]
    nonisolated(unsafe) private static var dagerHusk: [String: Set<DateComponents>] = [:]

    /// Det som er likt for alle kursene, regnet én gang per bilagstekst
    private struct Forberedt {
        let liten: String
        let kategori: Kurs.Kategori
    }
    private static func forbered(_ tekst: String) -> Forberedt {
        huskLas.lock()
        if let f = tekstHusk[tekst] { huskLas.unlock(); return f }
        huskLas.unlock()
        let f = Forberedt(liten: tekst.lowercased(), kategori: Kurs.kategori(tekst: tekst, leverandor: ""))
        huskLas.lock()
        if tekstHusk.count > 800 { tekstHusk.removeAll() }
        tekstHusk[tekst] = f
        huskLas.unlock()
        return f
    }

    private static func finnDatoer(i tekst: String) -> [(Int?, Int, Int)] {
        var ut: [(Int?, Int, Int)] = []
        func alle(_ moenster: String, _ h: ([String]) -> Void) {
            guard let re = regex(moenster) else { return }
            let ns = tekst as NSString
            for m in re.matches(in: tekst, range: NSRange(location: 0, length: ns.length)) {
                h((0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) })
            }
        }
        // 2026-10-15, 20261013_ (PXL-bilder)
        alle(#"(?<!\d)(20\d\d)-?(\d\d)-?(\d\d)(?!\d)"#) { g in
            if let y = Int(g[1]), let mo = Int(g[2]), let d = Int(g[3]), (1...12).contains(mo), (1...31).contains(d) { ut.append((y, mo, d)) }
        }
        // 15.10.2026, 15.10.26
        alle(#"(?<!\d)(\d{1,2})\.(\d{1,2})\.(20\d\d|\d\d)(?!\d)"#) { g in
            if let d = Int(g[1]), let mo = Int(g[2]), var y = Int(g[3]), (1...12).contains(mo), (1...31).contains(d) {
                if y < 100 { y += 2000 }
                ut.append((y, mo, d))
            }
        }
        // 07/10/2026 (dag/måned, som på norske og danske kvitteringer)
        alle(#"(?<!\d)(\d{1,2})/(\d{1,2})/(20\d\d)(?!\d)"#) { g in
            if let d = Int(g[1]), let mo = Int(g[2]), let y = Int(g[3]), (1...12).contains(mo), (1...31).contains(d) { ut.append((y, mo, d)) }
        }
        // 21 okt, 21. oktober, 5-6 mai, 14.–15. oktober
        alle(#"(?<![\d.])(\d{1,2})\.?(?:\s*[-–]\s*(\d{1,2})\.?)?\s*(jan|feb|mar|apr|mai|jun|jul|aug|sep|okt|nov|des)[a-zæøå]*"#) { g in
            guard let mo = maaneder.firstIndex(of: g[3].lowercased()).map({ $0 + 1 }) else { return }
            if let d = Int(g[1]), (1...31).contains(d) { ut.append((nil, mo, d)) }
            if let d2 = Int(g[2]), (1...31).contains(d2) { ut.append((nil, mo, d2)) }
        }
        // Engelske kvitteringer: «August 18, 2026», «Oct 9, 2026» (Joe & The Juice, Bánh Mì XO)
        alle(#"(?<![a-z])(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{1,2}),?\s+(20\d\d)(?!\d)"#) { g in
            guard let mo = engelske.firstIndex(of: g[1].lowercased()).map({ $0 + 1 }), let d = Int(g[2]), let y = Int(g[3]),
                  (1...31).contains(d) else { return }
            ut.append((y, mo, d))
        }
        return ut
    }
    /// Mønstrene kompileres én gang, ikke for hver tekst × kurs (feiljakt gj-b34-08: Kurs ble treg og brukte batteri)
    private static let regexLas = NSLock()
    nonisolated(unsafe) private static var regexer: [String: NSRegularExpression] = [:]
    private static func regex(_ moenster: String) -> NSRegularExpression? {
        regexLas.lock(); defer { regexLas.unlock() }
        if let re = regexer[moenster] { return re }
        guard let re = try? NSRegularExpression(pattern: moenster, options: [.caseInsensitive]) else { return nil }
        regexer[moenster] = re
        return re
    }
    private static let engelske = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    private static func dager(_ k: Kurs) -> Set<DateComponents> {
        let nokkel = "\(k.id)|\(k.start.timeIntervalSince1970)|\(k.slutt.timeIntervalSince1970)|\(k.dager)"
        huskLas.lock()
        if let s = dagerHusk[nokkel] { huskLas.unlock(); return s }
        huskLas.unlock()
        let s = regnDager(k)
        huskLas.lock()
        if dagerHusk.count > 800 { dagerHusk.removeAll() }
        dagerHusk[nokkel] = s
        huskLas.unlock()
        return s
    }

    private static func regnDager(_ k: Kurs) -> Set<DateComponents> {
        let kal = Calendar.current
        var s = Set<DateComponents>()
        var d = kal.startOfDay(for: k.start)
        let slutt = kal.startOfDay(for: max(k.slutt, kal.date(byAdding: .day, value: k.dager - 1, to: k.start) ?? k.slutt))
        while d <= slutt {
            s.insert(kal.dateComponents([.year, .month, .day], from: d))
            d = kal.date(byAdding: .day, value: 1, to: d) ?? slutt.addingTimeInterval(86_400)
        }
        return s
    }

    /// Poeng for at teksten hører til kurset, med en kort grunn
    private static func vurder(_ tekst: String, forberedt: Forberedt, datoerITekst: [(Int?, Int, Int)], mottatt: Date?, kurs k: Kurs, kursdager: Set<DateComponents>, fast: Date? = nil) -> (Int, String)? {
        let l = forberedt.liten
        if l.contains("kontingentutbetaling") { return nil }
        // Konferanser og andre arrangementer er ikke kurs (Tor 7.12.2026: innleder på Jernbanekonferansen havnet på pensjonskurset)
        if !l.contains(k.type) && ["konferanse", "årsmøte", "arsmote", "årsfest", "quiz", "curling"].contains(where: { l.contains($0) }) { return nil }
        let kal = Calendar.current
        // Mottatt lenge før eller etter kurset: hører ikke til (et bilag fra 2026 kan ikke høre til et kurs i 2025)
        if let mottatt {
            let tidligst = kal.date(byAdding: .day, value: -60, to: kal.startOfDay(for: k.start)) ?? k.start
            let senest = kal.date(byAdding: .month, value: 6, to: k.slutt) ?? k.slutt
            if mottatt < tidligst || mottatt > senest { return nil }
        }
        // Dato uten år («25. nov») tolkes ut fra når bilaget kom, ikke ut fra kursets år
        let aar = kal.component(.year, from: k.start)
        func aarFor(_ mo: Int) -> Int {
            guard let mottatt else { return aar }
            let my = kal.component(.year, from: mottatt), mm = kal.component(.month, from: mottatt)
            return KursAar.aar(maaned: mo, mottattAar: my, mottattMaaned: mm)
        }
        let dagFoer = Calendar.current.dateComponents([.year, .month, .day],
            from: Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: k.start)) ?? k.start)
        var datoTreff = false, dagenFoer = false
        // Serverens dato for bilaget (samme som bilagsraden, Tor kan rette den) brukes i stedet for å lese teksten (13.12.2026)
        let lest: [(Int?, Int, Int)] = fast.map { f in
            let c = kal.dateComponents([.year, .month, .day], from: f)
            return [(c.year, c.month ?? 0, c.day ?? 0)]
        } ?? datoerITekst
        for (y, mo, d) in lest {
            let c = DateComponents(year: y ?? aarFor(mo), month: mo, day: d)
            if kursdager.contains(c) { datoTreff = true }
            if c == dagFoer { dagenFoer = true }
        }
        // «kurs» alene sier ikke hvilket kurs – bare en bestemt kurstype (listekurs, lønnskurs …) teller
        let typeOrd = k.type != "kurs" && (l.contains(k.type) || l.contains(k.type.replacingOccurrences(of: "kurs", with: " kurs")))
        let kat = forberedt.kategori
        let matOgHotell = [Kurs.Kategori.hotell, .middag, .lunsj].contains(kat)
        var innenfor = false
        if let mottatt {
            let fra = Calendar.current.startOfDay(for: k.start)
            let til = Calendar.current.date(byAdding: .day, value: 30, to: k.slutt) ?? k.slutt
            innenfor = mottatt >= fra && mottatt <= til
        }

        // En dato alene sier lite når bilaget ikke er mat, hotell, snacks eller lokale: fotorammer kjøpt en kursdag
        // er ikke en kurskostnad (Tor 7.12.2026: «gjør logikken bra nok» – kvitteringene leses nå på telefonen,
        // så de fleste har en dato)
        let kursvare = matOgHotell || kat == .snacks || kat == .lokale
        var p = 0
        var grunn: [String] = []
        if datoTreff { p += kursvare ? 6 : 3; grunn.append("datert kursdagen") } else if dagenFoer { p += 3; grunn.append("datert dagen før") }
        if typeOrd { p += datoTreff ? 4 : (innenfor ? 6 : 2); grunn.append("nevner \(k.type)") }
        if matOgHotell && (datoTreff || innenfor) { p += 2; grunn.append(kat.rawValue.lowercased()) }
        if kat == .snacks && datoTreff { grunn.append("snacks") }
        if innenfor && !datoTreff && !typeOrd && matOgHotell { p += 2; grunn.append("kom rett etter kurset") }
        guard p >= 6 else { return nil }
        let samlet = grunn.joined(separator: ", ")
        return (p, samlet.prefix(1).uppercased() + String(samlet.dropFirst()))
    }

    /// Kurset bilaget passer best til, med grunnen. Bare kurs fra kalenderen: navnløse samlegrupper
    /// («Kurskostnader <måned>») har ingen kursdato å sjekke mot.
    static func beste(_ tekst: String, mottatt: Date?, kurs: [Kurs], fast: Date? = nil) -> (kurs: Kurs, grunn: String)? {
        var best: (Kurs, Int, String)?
        // Små bokstaver og kategorien er like for alle kursene: regnes én gang per bilag (yt-regnskap-21)
        let forberedt = forbered(tekst)
        let datoerITekst = fast == nil ? datoer(i: tekst) : []
        for k in kurs where k.fraKalender {
            guard let (p, g) = vurder(tekst, forberedt: forberedt, datoerITekst: datoerITekst, mottatt: mottatt, kurs: k, kursdager: dager(k), fast: fast) else { continue }
            if best == nil || p > best!.1 { best = (k, p, g) }
        }
        return best.map { ($0.0, $0.2) }
    }

    /// Bilag per kurs-id. Hvert bilag havner bare på kurset det passer best.
    /// `tekster`: det telefonen har lest i Fiken-innboksens bilag (KlareBilag), så kvitteringer uten dato i navnet
    /// også kjennes igjen (receipt_….pdf fra Joe & The Juice lå uten kurs).
    static func finn(kurs: [Kurs], data: RegnskapData, tekster: [Int: String] = [:],
                     serverDatoer: [String: String] = [:]) -> [String: [KursBilag]] {
        var ut: [String: [KursBilag]] = [:]
        func plasser(_ tekst: String, mottatt: Date?, nokkel: String = "", lag: (String) -> KursBilag) {
            if let (k, g) = beste(tekst, mottatt: mottatt, kurs: kurs, fast: dag(serverDatoer[nokkel])) { ut[k.id, default: []].append(lag(g)) }
        }
        for b in data.innboks {
            let tekst = [b.navn, b.beskrivelse, b.filnavn, tekster[b.document_id]].compactMap { $0 }.joined(separator: "\n")
            plasser(tekst, mottatt: dag(b.opprettet), nokkel: "innboks:\(b.document_id)") { g in
                KursBilag(id: "f\(b.document_id)", kilde: .fiken(b), tittel: b.beskrivelse?.isEmpty == false ? b.beskrivelse! : b.tittel,
                          grunn: "Fiken-innboksen · " + g, dato: b.opprettet, ikon: "doc")
            }
        }
        for e in data.epost {
            for v in e.ubehandlede {
                let tekst = [e.emne, e.utdrag, v.filnavn, v.tekst].compactMap { $0 }.joined(separator: "\n")
                plasser(tekst, mottatt: dag(e.dato), nokkel: "epost:\(v.id)") { g in
                    KursBilag(id: "e\(v.id)", kilde: .epost(e, v), tittel: v.filnavn ?? (e.emne ?? "Vedlegg"),
                              grunn: "E-post fra \(e.avsender) · " + g, dato: e.dato, ikon: "envelope")
                }
            }
        }
        return ut
    }
}

/// Året til en dag skrevet uten år («12. jan»), ut fra når bilaget kom: inntil to måneder fram i tid, ellers bakover. «12. jan» på et
/// bilag fra desember er neste januar (feiljakt 2026-12-22-ko-regnskap-35), og «5. des» på et bilag fra oktober er samme år – det ble
/// året før (feiljakt 2026-12-22-ko4-regnskap-5). Samme regel som aarFor i Edge-funksjonen regnskap-epostindeks.
enum KursAar {
    static func aar(maaned: Int, mottattAar: Int, mottattMaaned: Int) -> Int {
        let fram = (maaned - mottattMaaned + 12) % 12
        if fram <= 2 { return maaned < mottattMaaned ? mottattAar + 1 : mottattAar }
        return maaned > mottattMaaned ? mottattAar - 1 : mottattAar
    }
}
