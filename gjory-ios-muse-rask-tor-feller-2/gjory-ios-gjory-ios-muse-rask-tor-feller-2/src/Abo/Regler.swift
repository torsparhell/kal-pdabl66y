import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        let grunn: Dag
        if let sist = o.sistGjort { grunn = sist.pluss(o.intervallDager) } else { grunn = iDag }
        var due = grunn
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
                if dager.isEmpty { break }
                let ny = grunn.pluss(dager.count)
                if ny == due { break }
                due = ny
            }
        }
        if !o.maaneder.isEmpty {
            if !o.maaneder.contains(due.maaned) {
                due = nesteInkludertEtter(due, o.maaneder)
            } else if due < iDag && !o.maaneder.contains(iDag.maaned) {
                due = nesteInkludertEtter(iDag, o.maaneder)
            }
        }
        return due
    }
    private static func nesteInkludertEtter(_ fra: Dag, _ maaneder: Set<Int>) -> Dag {
        var aar = fra.aar, maaned = fra.maaned
        while true {
            maaned += 1
            if maaned > 12 { maaned = 1; aar += 1 }
            if maaneder.contains(maaned) { return Dag(aar, maaned, 1) }
        }
    }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset { return "På pause" }
        if o.slettet { return "Slettet" }
        if o.sistGjort == nil && forfall(o, iDag: iDag, ferier: ferier) == iDag { return "Aldri gjort" }
        guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "Aldri gjort" }
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        if d > 1 { return "Om \(String(d)) dager" }
        if d == -1 { return "1 dag over" }
        return "\(String(-d)) dager over"
    }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let filtrert = oppgaver.filter { o in
            guard let f = forfall(o, iDag: iDag, ferier: ferier), f <= iDag else { return false }
            if let bare {
                switch o.hvem {
                case .begge: return true
                case .anna: return bare == .anna
                case .bjorn: return bare == .bjorn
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
    private static func norskMindre(_ a: String, _ b: String) -> Bool {
        let aa = Array(a.lowercased()), bb = Array(b.lowercased())
        let n = min(aa.count, bb.count)
        for i in 0..<n {
            let ra = norskRang(aa[i]), rb = norskRang(bb[i])
            if ra != rb { return ra < rb }
        }
        return aa.count < bb.count
    }
    private static func norskRang(_ c: Character) -> Int {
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
        (1...Dag.antall(aar, maaned)).map { dag in
            let dager = gjort.filter { $0.dato.aar == aar && $0.dato.maaned == maaned && $0.dato.dag == dag }
            return DagSum(dag: dag, anna: dager.filter { $0.person == .anna }.count, bjorn: dager.filter { $0.person == .bjorn }.count)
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
