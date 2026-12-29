import Foundation

enum Regler {
    private static func nesteInkludertMaaned(etterMaaned: Int, aar: Int, maaneder: Set<Int>) -> Dag {
        if etterMaaned < 12 {
            for m in (etterMaaned + 1)...12 where maaneder.contains(m) { return Dag(aar, m, 1) }
        }
        let minst = maaneder.min() ?? 1
        return Dag(aar + 1, minst, 1)
    }
    private static func feriedagerMellom(_ fra: Dag, _ til: Dag, ferier: [Ferie]) -> Set<Dag> {
        var dager: Set<Dag> = []
        if fra < til {
            var d = fra
            while d <= til {
                if ferier.contains(where: { $0.fra <= d && d <= $0.til }) { dager.insert(d) }
                d = d.pluss(1)
            }
        }
        return dager
    }
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var due: Dag
        if let sist = o.sistGjort { due = sist.pluss(o.intervallDager) } else { due = iDag }
        if let sist = o.sistGjort {
            var telt: Set<Dag> = []
            while true {
                let nye = feriedagerMellom(sist.pluss(1), due, ferier: ferier).subtracting(telt)
                if nye.isEmpty { break }
                telt.formUnion(nye)
                due = due.pluss(nye.count)
            }
        }
        if !o.maaneder.isEmpty {
            if due < iDag && !o.maaneder.contains(iDag.maaned) {
                due = nesteInkludertMaaned(etterMaaned: iDag.maaned, aar: iDag.aar, maaneder: o.maaneder)
            } else if !o.maaneder.contains(due.maaned) {
                due = nesteInkludertMaaned(etterMaaned: due.maaned, aar: due.aar, maaneder: o.maaneder)
            }
        }
        return due
    }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset { return "På pause" }
        if o.slettet { return "Slettet" }
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if o.sistGjort == nil && f == iDag { return "Aldri gjort" }
        switch iDag.dager(til: f) {
        case 0: return "I dag"
        case 1: return "I morgen"
        case let d where d > 1: return "Om \(d) dager"
        case -1: return "1 dag over"
        case let d where d < -1: return "\(-d) dager over"
        default: return "I dag"
        }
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
        default: return 0
        }
    }
    private static func norskMindre(_ a: String, _ b: String) -> Bool {
        let aa = Array(a.lowercased()), bb = Array(b.lowercased())
        var i = 0
        while i < aa.count && i < bb.count {
            let ra = rang(aa[i]), rb = rang(bb[i])
            if ra != rb { return ra < rb }
            i += 1
        }
        return aa.count < bb.count
    }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let filtrert = oppgaver.filter { o in
            guard let f = forfall(o, iDag: iDag, ferier: ferier), f <= iDag else { return false }
            if let bare {
                switch o.hvem {
                case .anna: return bare == .anna
                case .bjorn: return bare == .bjorn
                case .begge: return true
                case .annenhver: return o.tur == bare
                }
            }
            return true
        }
        return filtrert.sorted { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? 0
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? 0
            if da != db { return da < db }
            return norskMindre(a.navn, b.navn)
        }
    }
    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        (1...Dag.antall(aar, maaned)).map { dag in
            let hits = gjort.filter { $0.dato.aar == aar && $0.dato.maaned == maaned && $0.dato.dag == dag }
            return DagSum(dag: dag, anna: hits.filter { $0.person == .anna }.count, bjorn: hits.filter { $0.person == .bjorn }.count)
        }
    }
    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0
        return perDag(gjort, aar: aar, maaned: maaned).map { s in
            a += s.anna; b += s.bjorn
            return DagSum(dag: s.dag, anna: a, bjorn: b)
        }
    }
}
