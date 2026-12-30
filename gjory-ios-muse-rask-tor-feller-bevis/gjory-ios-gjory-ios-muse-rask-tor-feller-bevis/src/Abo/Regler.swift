import Foundation

enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var due: Dag = o.sistGjort.map { $0.pluss(o.intervallDager) } ?? iDag
        // Ferie: flytt én dag per feriedag etter sistGjort og til og med forfallet, også etter flytting.
        let feriedager: Set<Dag> = Set(ferier.flatMap { f in f.fra <= f.til ? (0...(f.fra.dager(til: f.til))).map { f.fra.pluss($0) } : [] })
        var telt: Set<Dag> = []
        while true {
            let nye = feriedager.filter { d in d <= due && (o.sistGjort.map { d > $0 } ?? true) && !telt.contains(d) }
            if nye.isEmpty { break }
            telt.formUnion(nye)
            due = due.pluss(nye.count)
        }
        // Sesong
        if !o.maaneder.isEmpty {
            if due < iDag && !o.maaneder.contains(iDag.maaned) {
                due = nesteSesongStart(etter: iDag, maaneder: o.maaneder)
            } else if !o.maaneder.contains(due.maaned) {
                due = nesteSesongStart(etter: due, maaneder: o.maaneder)
            }
        }
        return due
    }

    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }

    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset || o.slettet { return "På pause" }
        guard let n = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if o.sistGjort == nil && n == 0 { return "Aldri gjort" }
        if n == 0 { return "I dag" }
        if n == 1 { return "I morgen" }
        if n > 1 { return "Om \(n) dager" }
        if n == -1 { return "1 dag over" }
        return "\(abs(n)) dager over"
    }

    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let kandidater = oppgaver.filter { o in
            guard let n = dagerIgjen(o, iDag: iDag, ferier: ferier), n <= 0 else { return false }
            if let bare = bare {
                switch o.hvem {
                case .begge: return true
                case .annenhver: return o.tur == bare
                case .anna: return bare == .anna
                case .bjorn: return bare == .bjorn
                }
            }
            return true
        }
        return kandidater.sorted { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? 0
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? 0
            if da != db { return da < db }
            let cmp = norskSammenlign(a.navn, b.navn)
            if cmp != 0 { return cmp < 0 }
            return a.id < b.id
        }
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var sums: [DagSum] = []
        for d in 1...Dag.antall(aar, maaned) {
            var a = 0, b = 0
            for g in gjort where g.dato.aar == aar && g.dato.maaned == maaned && g.dato.dag == d {
                if g.person == .anna { a += 1 } else { b += 1 }
            }
            sums.append(DagSum(dag: d, anna: a, bjorn: b))
        }
        return sums
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0, out: [DagSum] = []
        for s in perDag(gjort, aar: aar, maaned: maaned) {
            a += s.anna; b += s.bjorn
            out.append(DagSum(dag: s.dag, anna: a, bjorn: b))
        }
        return out
    }

    private static func nesteSesongStart(etter: Dag, maaneder: Set<Int>) -> Dag {
        var aar = etter.aar, maaned = etter.maaned + 1
        if maaned > 12 { maaned = 1; aar += 1 }
        while !maaneder.contains(maaned) {
            maaned += 1
            if maaned > 12 { maaned = 1; aar += 1 }
        }
        return Dag(aar, maaned, 1)
    }

    private static func norskSammenlign(_ a: String, _ b: String) -> Int {
        let aa = a.lowercased(), bb = b.lowercased()
        var i = 0
        while i < aa.count && i < bb.count {
            let ra = rang(aa[aa.index(aa.startIndex, offsetBy: i)])
            let rb = rang(bb[bb.index(bb.startIndex, offsetBy: i)])
            if ra != rb { return ra < rb ? -1 : 1 }
            i += 1
        }
        if aa.count == bb.count { return 0 }
        return aa.count < bb.count ? -1 : 1
    }

    private static func rang(_ c: Character) -> Int {
        switch c {
        case "a": return 0; case "b": return 1; case "c": return 2; case "d": return 3; case "e": return 4; case "f": return 5; case "g": return 6; case "h": return 7; case "i": return 8; case "j": return 9; case "k": return 10; case "l": return 11; case "m": return 12; case "n": return 13; case "o": return 14; case "p": return 15; case "q": return 16; case "r": return 17; case "s": return 18; case "t": return 19; case "u": return 20; case "v": return 21; case "w": return 22; case "x": return 23; case "y": return 24; case "z": return 25; case "æ": return 26; case "ø": return 27; case "å": return 28
        default: return 29 + Int(c.unicodeScalars.first?.value ?? 0)
        }
    }
}
