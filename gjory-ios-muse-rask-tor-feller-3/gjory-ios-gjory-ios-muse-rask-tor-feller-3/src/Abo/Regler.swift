import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var due: Dag
        if let sist = o.sistGjort { due = sist.pluss(o.intervallDager) } else { due = iDag }
        due = ferieSkyv(due, o: o, iDag: iDag, ferier: ferier)
        if !o.maaneder.isEmpty {
            if due <= iDag && !o.maaneder.contains(iDag.maaned) {
                due = nesteSesongStart(etter: iDag, maaneder: o.maaneder)
            } else if !o.maaneder.contains(due.maaned) {
                due = nesteSesongStart(etter: due, maaneder: o.maaneder)
            }
        }
        return due
    }
    private static func ferieSkyv(_ due: Dag, o: Oppgave, iDag: Dag, ferier: [Ferie]) -> Dag {
        var days = Set<Dag>()
        for f in ferier { var d = f.fra; while d <= f.til { days.insert(d); d = d.pluss(1) } }
        let lower: Dag? = o.sistGjort ?? iDag.pluss(-1)
        var current = due
        var counted = Set<Dag>()
        while true {
            let candidates = days.filter { d in d <= current && counted.contains(d) == false && (lower.map { d > $0 } ?? true) }
            guard let d = candidates.min() else { break }
            counted.insert(d)
            current = current.pluss(1)
        }
        return current
    }
    private static func nesteSesongStart(etter: Dag, maaneder: Set<Int>) -> Dag {
        var aar = etter.aar, maaned = etter.maaned + 1
        while true {
            if maaned > 12 { maaned = 1; aar += 1 }
            if maaneder.contains(maaned) { return Dag(aar, maaned, 1) }
            maaned += 1
        }
    }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let due = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: due)
    }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if o.sistGjort == nil && d == 0 { return "Aldri gjort" }
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        if d > 1 { return "Om \(String(d)) dager" }
        if d == -1 { return "1 dag over" }
        return "\(String(-d)) dager over"
    }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let filtered = oppgaver.filter { o in
            guard let due = forfall(o, iDag: iDag, ferier: ferier), due <= iDag else { return false }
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
        return filtered.sorted { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? 0
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? 0
            if da != db { return da < db }
            let cmp = norskSammenlign(a.navn, b.navn)
            if cmp != 0 { return cmp < 0 }
            return a.id < b.id
        }
    }
    private static func norskSammenlign(_ a: String, _ b: String) -> Int {
        let ka = norskNokkel(a), kb = norskNokkel(b)
        if ka == kb { return 0 }
        for i in 0..<min(ka.count, kb.count) { if ka[i] != kb[i] { return ka[i] < kb[i] ? -1 : 1 } }
        return ka.count < kb.count ? -1 : 1
    }
    private static func norskNokkel(_ s: String) -> [Int] {
        s.lowercased().map { c in
            switch c {
            case "æ": return 27
            case "ø": return 28
            case "å": return 29
            default:
                let ascii = c.asciiValue
                if ascii != nil && ascii! >= 97 && ascii! <= 122 { return Int(ascii! - 96) }
                return 100 + Int(c.unicodeScalars.first?.value ?? 0)
            }
        }
    }
    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        (1...Dag.antall(aar, maaned)).map { dag in
            var a = 0, b = 0
            for g in gjort where g.dato.aar == aar && g.dato.maaned == maaned && g.dato.dag == dag {
                if g.person == .anna { a += 1 } else { b += 1 }
            }
            return DagSum(dag: dag, anna: a, bjorn: b)
        }
    }
    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0
        return perDag(gjort, aar: aar, maaned: maaned).map { s in a += s.anna; b += s.bjorn; return DagSum(dag: s.dag, anna: a, bjorn: b) }
    }
}
