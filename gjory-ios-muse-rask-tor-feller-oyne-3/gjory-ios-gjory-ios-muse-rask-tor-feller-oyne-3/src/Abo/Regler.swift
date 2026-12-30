import Foundation

enum Regler {
    private static func nesteInkludertMaaned(etter: Int, aar: Int, maaneder: Set<Int>) -> Dag {
        for offset in 1...12 {
            let m = (etter - 1 + offset) % 12 + 1
            let y = aar + (etter - 1 + offset) / 12
            if maaneder.contains(m) { return Dag(y, m, 1) }
        }
        return Dag(aar, etter, 1)
    }

    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var due: Dag
        if let sist = o.sistGjort {
            let base = sist.pluss(o.intervallDager)
            due = base
            // Ferie: fiks-punkt due = base + antall feriedager i (sist, due].
            while true {
                var sett = Set<Dag>()
                for f in ferier {
                    var d = f.fra
                    while d <= f.til {
                        if d > sist && d <= due { sett.insert(d) }
                        d = d.pluss(1)
                    }
                }
                let ny = base.pluss(sett.count)
                if ny == due { break }
                due = ny
            }
        } else {
            due = iDag
        }
        if !o.maaneder.isEmpty {
            if !o.maaneder.contains(due.maaned) {
                due = nesteInkludertMaaned(etter: due.maaned, aar: due.aar, maaneder: o.maaneder)
            }
            if due < iDag && !o.maaneder.contains(iDag.maaned) {
                due = nesteInkludertMaaned(etter: iDag.maaned, aar: iDag.aar, maaneder: o.maaneder)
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
        guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if o.sistGjort == nil && d == 0 { return "Aldri gjort" }
        switch d {
        case 0: return "I dag"
        case 1: return "I morgen"
        case let n where n > 1: return "Om \(n) dager"
        case -1: return "1 dag over"
        default: return "\(abs(d)) dager over"
        }
    }

    private static func norskNokkel(_ s: String) -> [Int] {
        s.lowercased().map { ch in
            switch ch {
            case "a": return 0
            case "b": return 1
            case "c": return 2
            case "d": return 3
            case "e": return 4
            case "f": return 5
            case "g": return 6
            case "h": return 7
            case "i": return 8
            case "j": return 9
            case "k": return 10
            case "l": return 11
            case "m": return 12
            case "n": return 13
            case "o": return 14
            case "p": return 15
            case "q": return 16
            case "r": return 17
            case "s": return 18
            case "t": return 19
            case "u": return 20
            case "v": return 21
            case "w": return 22
            case "x": return 23
            case "y": return 24
            case "z": return 25
            case "æ": return 26
            case "ø": return 27
            case "å": return 28
            case " ": return -1
            default: return 100 + Int(ch.unicodeScalars.first?.value ?? 0)
            }
        }
    }

    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let kandidater = oppgaver.filter { o in
            guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier), d <= 0 else { return false }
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
        return kandidater.sorted { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? 0
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? 0
            if da != db { return da < db }
            let ka = norskNokkel(a.navn), kb = norskNokkel(b.navn)
            for i in 0..<min(ka.count, kb.count) { if ka[i] != kb[i] { return ka[i] < kb[i] } }
            return ka.count < kb.count
        }
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var result: [DagSum] = []
        for dag in 1...Dag.antall(aar, maaned) {
            let inn = gjort.filter { $0.dato.aar == aar && $0.dato.maaned == maaned && $0.dato.dag == dag }
            result.append(DagSum(dag: dag, anna: inn.filter { $0.person == .anna }.count, bjorn: inn.filter { $0.person == .bjorn }.count))
        }
        return result
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0, result: [DagSum] = []
        for s in perDag(gjort, aar: aar, maaned: maaned) {
            a += s.anna; b += s.bjorn
            result.append(DagSum(dag: s.dag, anna: a, bjorn: b))
        }
        return result
    }
}
