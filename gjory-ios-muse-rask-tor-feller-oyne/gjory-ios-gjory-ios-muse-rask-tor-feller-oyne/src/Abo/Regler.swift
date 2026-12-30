import Foundation

enum Regler {
    private static func nesteMaanedEtter(_ anchor: Dag, _ maaneder: Set<Int>) -> Dag {
        for offset in 1...12 {
            let m0 = anchor.maaned - 1 + offset
            let m = m0 % 12 + 1
            if maaneder.contains(m) { return Dag(anchor.aar + m0 / 12, m, 1) }
        }
        return Dag(anchor.aar + 1, 1, 1)
    }
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var base: Dag
        if let sist = o.sistGjort { base = sist.pluss(o.intervallDager) } else { base = iDag }
        if let sist = o.sistGjort {
            var shift = 0
            while true {
                let candidate = base.pluss(shift)
                var sett = Set<Dag>()
                for f in ferier {
                    var d = f.fra
                    while d <= f.til {
                        if d > sist && d <= candidate { sett.insert(d) }
                        d = d.pluss(1)
                    }
                }
                if sett.count == shift { break }
                shift = sett.count
            }
            base = base.pluss(shift)
        }
        if !o.maaneder.isEmpty && !o.maaneder.contains(base.maaned) {
            if base < iDag && !o.maaneder.contains(iDag.maaned) {
                base = nesteMaanedEtter(iDag, o.maaneder)
            } else {
                base = nesteMaanedEtter(base, o.maaneder)
            }
        }
        return base
    }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset || o.slettet { return "På pause" }
        guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if o.sistGjort == nil && d == 0 { return "Aldri gjort" }
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        if d > 1 { return "Om \(String(d)) dager" }
        if d == -1 { return "1 dag over" }
        return "\(String(-d)) dager over"
    }
    private static func norRank(_ c: Character) -> Int {
        let l = String(c).lowercased()
        switch l {
        case "a": return 1
        case "b": return 2
        case "c": return 3
        case "d": return 4
        case "e": return 5
        case "f": return 6
        case "g": return 7
        case "h": return 8
        case "i": return 9
        case "j": return 10
        case "k": return 11
        case "l": return 12
        case "m": return 13
        case "n": return 14
        case "o": return 15
        case "p": return 16
        case "q": return 17
        case "r": return 18
        case "s": return 19
        case "t": return 20
        case "u": return 21
        case "v": return 22
        case "w": return 23
        case "x": return 24
        case "y": return 25
        case "z": return 26
        case "æ": return 27
        case "ø": return 28
        case "å": return 29
        default: return 30 + Int(l.unicodeScalars.first?.value ?? 0)
        }
    }
    private static func norCompare(_ a: String, _ b: String) -> Bool {
        let aa = Array(a), bb = Array(b)
        for i in 0..<min(aa.count, bb.count) {
            let ra = norRank(aa[i]), rb = norRank(bb[i])
            if ra != rb { return ra < rb }
        }
        return aa.count < bb.count
    }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let filtrert = oppgaver.filter { o in
            guard let f = forfall(o, iDag: iDag, ferier: ferier), f <= iDag else { return false }
            if let p = bare {
                switch o.hvem {
                case .begge: return true
                case .anna: return p == .anna
                case .bjorn: return p == .bjorn
                case .annenhver: return o.tur == p
                }
            }
            return true
        }
        return filtrert.sorted { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? Int.max
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? Int.max
            if da != db { return da < db }
            if a.navn != b.navn { return norCompare(a.navn, b.navn) }
            return a.id < b.id
        }
    }
    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var sums = (1...Dag.antall(aar, maaned)).map { DagSum(dag: $0, anna: 0, bjorn: 0) }
        for g in gjort where g.dato.aar == aar && g.dato.maaned == maaned {
            if g.dato.dag >= 1 && g.dato.dag <= sums.count {
                if g.person == .anna { sums[g.dato.dag - 1].anna += 1 } else { sums[g.dato.dag - 1].bjorn += 1 }
            }
        }
        return sums
    }
    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0
        return perDag(gjort, aar: aar, maaned: maaned).map { s in
            a += s.anna; b += s.bjorn
            return DagSum(dag: s.dag, anna: a, bjorn: b)
        }
    }
}
