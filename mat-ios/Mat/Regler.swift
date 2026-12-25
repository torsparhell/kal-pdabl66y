import Foundation

/// Regnereglene, uten skjerm og nett, så de kan prøves for seg (mat-ios/tester).
enum Regler {
    static func sum(_ m: [Maltid], _ n: Naering) -> Double { m.reduce(0) { $0 + $1.verdi(n) } }

    static func paaDag(_ m: [Maltid], _ dag: Date, _ k: Calendar = .current) -> [Maltid] {
        m.filter { k.isDate($0.tid, inSameDayAs: dag) }.sorted { $0.tid > $1.tid }
    }

    /// Porsjonen − og + regner i (den første, når den er til å regne med)
    private static func porsjon(_ v: Vare) -> Double? { v.porsjoner.first.flatMap { $0.gram >= 5 ? $0.gram : nil } }
    private static func litt(_ gram: Double) -> Double { gram < 50 ? 5 : gram < 200 ? 10 : 25 }

    /// Steget ned. Under 10 g er det en firedel, så en liten porsjon (5 g pålegg, en teskje) ikke blir 1 g av ett trykk.
    private static func mindre(_ gram: Double) -> Double { gram < 10 ? max(1, (gram / 4).rounded()) : litt(gram) }

    /// Grammene etter ett trykk på −: en hel porsjon så lenge det er mer enn én igjen, ellers et lite steg.
    /// Ett trykk skal aldri gjøre én porsjon om til 1 gram.
    static func ned(_ v: Vare) -> Double {
        if let p = porsjon(v), v.gram > p, v.gram.truncatingRemainder(dividingBy: p) == 0 { return v.gram - p }
        return max(1, v.gram - mindre(v.gram))
    }

    /// Grammene etter ett trykk på +. Under én porsjon stopper det på hel porsjon på veien opp.
    static func opp(_ v: Vare) -> Double {
        if let p = porsjon(v) {
            if v.gram < p { return min(p, v.gram + litt(v.gram)) }
            if v.gram.truncatingRemainder(dividingBy: p) == 0 { return v.gram + p }
        }
        // Også porsjoner under 5 g: veien opp igjen stopper på hel porsjon
        if let p = v.porsjoner.first?.gram, v.gram < p, p - v.gram <= litt(v.gram) { return p }
        return v.gram + litt(v.gram)
    }

    /// «2 × skive». Porsjoner i Matvaretabellen som heter «pr brødskive», blir til «Til 1 brødskive».
    static func porsjonstekst(_ antall: Int, _ navn: String, gange: Bool = true) -> String {
        guard navn.hasPrefix("pr ") else { return gange ? "\(antall) × \(navn)" : "\(antall) \(navn)" }
        let ting = String(navn.dropFirst(3))
        return "Til \(antall) \(ting)" + (antall > 1 && ting.hasSuffix("e") ? "r" : "")
    }

    /// Mengder som er lagret eller kommer fra serveren som «1 pr brødskive», skrevet om til vanlig norsk.
    static func ryddMengde(_ s: String) -> String {
        let deler = s.components(separatedBy: " pr ")
        guard deler.count == 2, let n = Int(deler[0].replacingOccurrences(of: " ×", with: "")) else { return s }
        return porsjonstekst(n, "pr " + deler[1])
    }

    /// Når hele teksten tolkes på nytt: det Tor har rettet for hånd siden forrige tolking, beholdes.
    /// `forrige` er det Claude svarte sist, `naa` er måltidet slik det står, `ny` er det nye svaret.
    /// Samme vare kjennes igjen på navnet (og rekkefølgen, når den står flere ganger).
    /// Det som er lagt til for hånd eller med svaret på spørsmålet, blir stående, med mindre det nye svaret har varen selv.
    static func behold(forrige: [Vare], naa: [Vare], ny: [Vare]) -> [Vare] {
        func nokler(_ v: [Vare]) -> [String] {
            var sett: [String: Int] = [:]
            return v.map { let n = $0.navn.lowercased(); sett[n, default: 0] += 1; return "\(n)#\(sett[n]!)" }
        }
        let claude = Dictionary(uniqueKeysWithValues: zip(nokler(forrige), forrige))
        let tor = Dictionary(uniqueKeysWithValues: zip(nokler(naa), naa))
        let nye = Set(nokler(ny))
        let lagtTil = zip(nokler(naa), naa).filter { claude[$0.0] == nil && !nye.contains($0.0) }.map(\.1)
        return zip(nokler(ny), ny).compactMap { k, v -> Vare? in
            guard let for_ = claude[k] else { return v }
            guard let hans = tor[k] else { return nil }   // fjernet for hånd
            return hans.gram == for_.gram ? v : endret(v, gram: hans.gram)
        } + lagtTil
    }

    /// Spørsmålet og svaret etter ny tolking. Et svar han har gitt, blir stående (og kan byttes) når det nye svaret
    /// verken har tatt opp svarets varer selv eller spør om noe annet. Ellers gjelder det nye spørsmålet, ubesvart.
    static func etterTolking(sporsmal: Sporsmal?, svar: String?, forSvar: [String: Int]?, tolket: [Vare], varer: [Vare], nytt: Sporsmal?)
        -> (sporsmal: Sporsmal?, svar: String?, forSvar: [String: Int]?) {
        guard let s = sporsmal, let svar, let valg = s.valg.first(where: { $0.tekst == svar }) else { return (nytt, nil, nil) }
        let navn = Set(valg.varer.map(\.navn))
        let tattOpp = navn.contains { n in tolket.filter { $0.navn == n }.count > (forSvar?[n] ?? 0) }
        let sammeSporsmal = nytt.map { ny in ny.valg.contains { $0.tekst == svar || $0.varer.contains { navn.contains($0.navn) } } } ?? true
        guard !tattOpp, sammeSporsmal else { return (nytt, nil, nil) }
        var antall = varer.reduce(into: [String: Int]()) { $0[$1.navn, default: 0] += 1 }
        for x in valg.varer where (antall[x.navn] ?? 0) > 0 { antall[x.navn, default: 0] -= 1 }
        return (s, svar, antall)
    }

    /// Varene uten dem svaret på spørsmålet la til. `for_` er hvor mange det var av hvert navn før svaret, så en lik
    /// vare som lå der fra før, blir stående.
    static func utenSvar(_ varer: [Vare], lagtTil: [Vare], for_: [String: Int]?) -> [Vare] {
        var ut = varer
        for x in lagtTil {
            let antall = ut.filter { $0.navn == x.navn }.count
            if antall > (for_?[x.navn] ?? 0), let i = ut.lastIndex(where: { $0.navn == x.navn }) { ut.remove(at: i) }
        }
        return ut
    }

    static func endret(_ v: Vare, gram: Double) -> Vare {
        var n = v
        n.gram = min(5000, max(1, gram.rounded()))
        n.mengde = mengde(n)
        return n
    }

    static func mengde(_ v: Vare) -> String {
        if let p = v.porsjoner.first(where: { $0.gram >= 5 && v.gram.truncatingRemainder(dividingBy: $0.gram) == 0 }) {
            return porsjonstekst(Int(v.gram / p.gram), p.navn)
        }
        return "\(Int(v.gram)) g"
    }

    /// Måltider Tor pleier å spise rundt denne tida: de vanligste titlene innenfor tre timer, siste 60 dager.
    /// Det som alt er logget i dag, foreslås ikke – unntatt drikke o.l. på én vare, som gjerne tas flere ganger.
    static func pleier(_ m: [Maltid], naa: Date = Date(), antall: Int = 3, _ k: Calendar = .current) -> [Maltid] {
        let fra = k.date(byAdding: .day, value: -60, to: naa) ?? naa
        let minutt = { (d: Date) in k.component(.hour, from: d) * 60 + k.component(.minute, from: d) }
        let iDag = Set(m.filter { k.isDate($0.tid, inSameDayAs: naa) && $0.varer.count > 1 }.map { $0.visTittel.lowercased() })
        var poeng: [String: (n: Double, siste: Maltid)] = [:]
        for x in m where x.venter == nil && !x.varer.isEmpty && x.tid >= fra && x.tid <= naa {
            let d = abs(minutt(x.tid) - minutt(naa))
            let vekt = min(d, 1440 - d) <= 180 ? 1.0 : 0.25
            let t = x.visTittel.lowercased()
            let f = poeng[t]
            poeng[t] = ((f?.n ?? 0) + vekt, f.map { $0.siste.tid > x.tid ? $0.siste : x } ?? x)
        }
        return poeng.filter { !iDag.contains($0.key) }
            .sorted { ($0.value.n, $0.value.siste.tid) > ($1.value.n, $1.value.siste.tid) }
            .prefix(antall).map(\.value.siste)
    }

    /// Hvert måltid én gang (samme tittel), nyeste først – til «Som før».
    static func unike(_ m: [Maltid], sok: String = "") -> [Maltid] {
        var sett = Set<String>()
        let s = sok.trimmingCharacters(in: .whitespaces).lowercased()
        return m.sorted { $0.tid > $1.tid }.filter { x in
            guard x.venter == nil, !x.varer.isEmpty else { return false }
            guard s.isEmpty || x.visTittel.lowercased().contains(s) || x.varer.contains(where: { $0.navn.lowercased().contains(s) }) else { return false }
            return sett.insert(x.visTittel.lowercased()).inserted
        }
    }

    /// Hvor langt streken er fylt (0–1). Samme retning for begge slags mål: streken viser hvor mye av tallet som er brukt.
    static func andel(_ verdi: Double, _ maal: Maal) -> Double { maal.verdi > 0 ? min(1, max(0, verdi / maal.verdi)) : 0 }

    /// Skyen er fasit for det som ligger der, men aldri over det som venter på å bli sendt (`venter`) eller ble sendt mens
    /// hentingen gikk (`nylig`). `fra`: eldste dag som ble hentet – eldre måltider på telefonen røres ikke.
    static func flett(lokale: [Maltid], sky: [Maltid], venter: Set<UUID>, slettet: Set<UUID>, nylig: Set<UUID>, fra: Date) -> [Maltid] {
        let behold = venter.union(nylig)
        let lokaltPaaId = Dictionary(lokale.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var ut: [Maltid] = []
        var skyId = Set<UUID>()
        for s in sky where !slettet.contains(s.id) {
            skyId.insert(s.id)
            if let l = lokaltPaaId[s.id], behold.contains(s.id) || l.venter != nil { ut.append(l); continue }   // venter = ny tekst som ikke er tolket ennå
            if let l = lokaltPaaId[s.id], likt(l, s) { ut.append(l); continue }   // samme innhold: behold utgaven skjermen viser
            ut.append(s)
        }
        ut += lokale.filter { !skyId.contains($0.id) && !slettet.contains($0.id) && (behold.contains($0.id) || $0.venter != nil || $0.tid < fra) }
        return ut.sorted { $0.tid > $1.tid }
    }

    static func likt(_ a: Maltid, _ b: Maltid) -> Bool {
        a.tittel == b.tittel && abs(a.tid.timeIntervalSince(b.tid)) < 1 && a.varer.count == b.varer.count
            && zip(a.varer, b.varer).allSatisfy { x, y in var z = y; z.id = x.id; return x == z }
    }

    /// Snitt per dag, bare over dager med noe logget.
    static func snitt(_ m: [Maltid], _ n: Naering, dager: [Date], _ k: Calendar = .current) -> Double? {
        let v = dager.map { paaDag(m, $0, k) }.filter { !$0.isEmpty }.map { sum($0, n) }
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }

    /// Tidspunkt fra databasen («2026-12-22T16:12:00.123456+00:00»). Sekunddelene leses for seg, fordi de har ulikt antall sifre.
    static func dato(_ s: String) -> Date? {
        var t = s, del = 0.0
        if let r = s.range(of: #"\.[0-9]+"#, options: .regularExpression) {
            del = Double("0" + s[r]) ?? 0
            t.removeSubrange(r)
        }
        return ISO8601DateFormatter().date(from: t)?.addingTimeInterval(del)
    }

    static func tall(_ v: Double, _ n: Naering) -> String {
        if n == .salt || n == .jern { return v.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "nb_NO"))) }
        return Int(v.rounded()).formatted(.number.locale(Locale(identifier: "nb_NO")))
    }
}
