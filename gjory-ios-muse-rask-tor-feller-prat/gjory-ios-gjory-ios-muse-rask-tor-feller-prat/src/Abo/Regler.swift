import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        let base: Dag
        if let sist = o.sistGjort {
            base = sist.pluss(o.intervallDager)
        } else {
            base = iDag
        }
        var due = base
        if let sist = o.sistGjort {
            while true {
                var dager = Set<Dag>()
                for f in ferier {
                    var d = f.fra
                    while d <= f.til {
                        if d > sist && d <= due { dager.insert(d) }
                        d = d.pluss(1)
                    }
                }
                let ny = base.pluss(dager.count)
                if ny == due { break }
                due = ny
            }
        }
        if !o.maaneder.isEmpty {
            if due < iDag && !o.maaneder.contains(iDag.maaned) {
                return nesteMaanedStart(etter: iDag, maaneder: o.maaneder)
            }
            if !o.maaneder.contains(due.maaned) {
                return nesteMaanedStart(etter: due, maaneder: o.maaneder)
            }
        }
        return due
    }

    private static func nesteMaanedStart(etter ref: Dag, maaneder: Set<Int>) -> Dag {
        for offset in 1...24 {
            let total = ref.aar * 12 + (ref.maaned - 1) + offset
            let aar = total / 12, maaned = total % 12 + 1
            if maaneder.contains(maaned) { return Dag(aar, maaned, 1) }
        }
        return ref
    }

    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }

    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset { return "På pause" }
        if o.slettet { return "På pause" }
        let f = forfall(o, iDag: iDag, ferier: ferier)
        guard let f else { return "På pause" }
        if o.sistGjort == nil && f == iDag { return "Aldri gjort" }
        let d = iDag.dager(til: f)
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        if d > 1 { return "Om \(d) dager" }
        if d == -1 { return "1 dag over" }
        return "\(-d) dager over"
    }

    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        var res: [Oppgave] = []
        for o in oppgaver {
            guard let f = forfall(o, iDag: iDag, ferier: ferier), f <= iDag else { continue }
            if let bare {
                switch o.hvem {
                case .begge: break
                case .anna: if bare != .anna { continue }
                case .bjorn: if bare != .bjorn { continue }
                case .annenhver: if o.tur != bare { continue }
                }
            }
            res.append(o)
        }
        return res.sorted(by: { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? 0
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? 0
            if da != db { return da < db }
            return norskMindre(a.navn, b.navn)
        })
    }

    private static func norskMindre(_ a: String, _ b: String) -> Bool {
        let aa = a.lowercased(), bb = b.lowercased()
        let ai = Array(aa), bi = Array(bb)
        let n = min(ai.count, bi.count)
        for i in 0..<n {
            let ra = rang(ai[i]), rb = rang(bi[i])
            if ra != rb { return ra < rb }
        }
        if ai.count != bi.count { return ai.count < bi.count }
        return a < b
    }
    private static func rang(_ c: Character) -> Int {
        switch c {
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
        default: return 1000 + Int(c.unicodeScalars.first?.value ?? 0)
        }
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        let antall = Dag.antall(aar, maaned)
        var res: [DagSum] = []
        for dag in 1...antall {
            var a = 0, b = 0
            for g in gjort where g.dato.aar == aar && g.dato.maaned == maaned && g.dato.dag == dag {
                if g.person == .anna { a += 1 } else { b += 1 }
            }
            res.append(DagSum(dag: dag, anna: a, bjorn: b))
        }
        return res
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        let per = perDag(gjort, aar: aar, maaned: maaned)
        var a = 0, b = 0, res: [DagSum] = []
        for s in per {
            a += s.anna; b += s.bjorn
            res.append(DagSum(dag: s.dag, anna: a, bjorn: b))
        }
        return res
    }
}
