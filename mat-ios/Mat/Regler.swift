import Foundation

/// Regnereglene, uten skjerm og nett, så de kan prøves for seg (mat-ios/tester).
enum Regler {
    static func sum(_ m: [Maltid], _ n: Naering) -> Double { m.reduce(0) { $0 + $1.verdi(n) } }

    static func paaDag(_ m: [Maltid], _ dag: Date, _ k: Calendar = .current) -> [Maltid] {
        m.filter { k.isDate($0.tid, inSameDayAs: dag) }.sorted { $0.tid > $1.tid }
    }

    /// Hvor mye ett trykk på − eller + endrer: én porsjon når mengden er hele porsjoner, ellers et rundt tall.
    static func steg(_ v: Vare) -> Double {
        if let p = v.porsjoner.first, p.gram >= 5, v.gram.truncatingRemainder(dividingBy: p.gram) == 0 { return p.gram }
        return v.gram < 50 ? 5 : v.gram < 200 ? 10 : 25
    }

    static func endret(_ v: Vare, gram: Double) -> Vare {
        var n = v
        n.gram = min(5000, max(1, gram.rounded()))
        n.mengde = mengde(n)
        return n
    }

    static func mengde(_ v: Vare) -> String {
        if let p = v.porsjoner.first(where: { $0.gram >= 5 && v.gram.truncatingRemainder(dividingBy: $0.gram) == 0 }) {
            return "\(Int(v.gram / p.gram)) × \(p.navn)"
        }
        return "\(Int(v.gram)) g"
    }

    /// Måltider Tor pleier å spise rundt denne tida: de vanligste titlene innenfor tre timer, siste 60 dager.
    /// Det som alt er logget i dag, foreslås ikke – unntatt drikke o.l. på én vare, som gjerne tas flere ganger.
    static func pleier(_ m: [Maltid], naa: Date = Date(), antall: Int = 3, _ k: Calendar = .current) -> [Maltid] {
        let fra = k.date(byAdding: .day, value: -60, to: naa) ?? naa
        let minutt = { (d: Date) in k.component(.hour, from: d) * 60 + k.component(.minute, from: d) }
        let iDag = Set(m.filter { k.isDate($0.tid, inSameDayAs: naa) && $0.varer.count > 1 }.map { $0.tittel.lowercased() })
        var poeng: [String: (n: Double, siste: Maltid)] = [:]
        for x in m where x.venter == nil && !x.varer.isEmpty && !x.tittel.isEmpty && x.tid >= fra && x.tid <= naa {
            let d = abs(minutt(x.tid) - minutt(naa))
            let vekt = min(d, 1440 - d) <= 180 ? 1.0 : 0.25
            let t = x.tittel.lowercased()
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
            guard x.venter == nil, !x.varer.isEmpty, !x.tittel.isEmpty else { return false }
            guard s.isEmpty || x.tittel.lowercased().contains(s) || x.varer.contains(where: { $0.navn.lowercased().contains(s) }) else { return false }
            return sett.insert(x.tittel.lowercased()).inserted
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
