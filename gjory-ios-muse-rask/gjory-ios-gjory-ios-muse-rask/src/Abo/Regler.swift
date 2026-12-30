import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var due: Dag
        if let sist = o.sistGjort {
            due = sist.pluss(o.intervallDager)
        } else {
            due = iDag
        }
        if o.sistGjort != nil && !ferier.isEmpty {
            due = ferieSkyv(o, iDag: iDag, due: due, ferier: ferier)
        }
        if !o.maaneder.isEmpty {
            due = sesongSkyv(due, iDag: iDag, maaneder: o.maaneder)
        }
        return due
    }

    private static func ferieSkyv(_ o: Oppgave, iDag: Dag, due: Dag, ferier: [Ferie]) -> Dag {
        // Distinct holiday days. Lower bound: strictly after sistGjort, or on/after iDag when never done.
        let lower: Dag = o.sistGjort ?? iDag.pluss(-1)
        var current = due
        while true {
            var counted = Set<Dag>()
            for f in ferier {
                var d = f.fra
                while d <= f.til {
                    if d > lower && d <= current {
                        counted.insert(d)
                    }
                    d = d.pluss(1)
                }
            }
            let shifted = due.pluss(counted.count)
            if shifted == current {
                // Need check if counted based on current equals shift from original due.
                // If current already equals due + counted, stable.
                break
            }
            // Recompute from original due each iteration? current should be due + counted
            current = shifted
        }
        return current
    }

    private static func sesongSkyv(_ due: Dag, iDag: Dag, maaneder: Set<Int>) -> Dag {
        if due < iDag && !maaneder.contains(iDag.maaned) {
            return firstOfNextIncludedMonth(after: iDag, maaneder: maaneder)
        }
        if !maaneder.contains(due.maaned) {
            return firstOfNextIncludedMonth(after: due, maaneder: maaneder)
        }
        return due
    }

    private static func firstOfNextIncludedMonth(after date: Dag, maaneder: Set<Int>) -> Dag {
        // First day of next month (strictly after date's month) that is included.
        var aar = date.aar
        var maaned = date.maaned + 1
        if maaned > 12 { maaned = 1; aar += 1 }
        while !maaneder.contains(maaned) {
            maaned += 1
            if maaned > 12 { maaned = 1; aar += 1 }
        }
        return Dag(aar, maaned, 1)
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
        if d > 1 { return "Om \(d) dager" }
        if d == -1 { return "1 dag over" }
        return "\(abs(d)) dager over"
    }

    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        var result: [(Oppgave, Int)] = []
        for o in oppgaver {
            guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier), d <= 0 else { continue }
            if let p = bare {
                switch o.hvem {
                case .begge: break
                case .annenhver: if o.tur != p { continue }
                case .anna: if p != .anna { continue }
                case .bjorn: if p != .bjorn { continue }
                }
            }
            result.append((o, d))
        }
        result.sort { a, b in
            if a.1 != b.1 { return a.1 < b.1 }
            return norskSammenlign(a.0.navn, b.0.navn)
        }
        return result.map { $0.0 }
    }

    private static func norskSammenlign(_ a: String, _ b: String) -> Bool {
        let aa = a.lowercased().map { rank($0) }
        let bb = b.lowercased().map { rank($0) }
        for i in 0..<min(aa.count, bb.count) {
            if aa[i] != bb[i] { return aa[i] < bb[i] }
        }
        return aa.count < bb.count
    }
    private static func rank(_ c: Character) -> Int {
        if c == "æ" { return 27 }
        if c == "ø" { return 28 }
        if c == "å" { return 29 }
        if c >= "a" && c <= "z" { return Int(c.unicodeScalars.first!.value) - 96 } // 1..26
        if c >= "0" && c <= "9" { return Int(c.unicodeScalars.first!.value) - 48 }
        return 1000 + Int(c.unicodeScalars.first?.value ?? 0)
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        let antall = Dag.antall(aar, maaned)
        var result: [DagSum] = []
        for dag in 1...antall {
            var a = 0, b = 0
            for g in gjort where g.dato.aar == aar && g.dato.maaned == maaned && g.dato.dag == dag {
                if g.person == .anna { a += 1 } else { b += 1 }
            }
            result.append(DagSum(dag: dag, anna: a, bjorn: b))
        }
        return result
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0
        var result: [DagSum] = []
        for s in perDag(gjort, aar: aar, maaned: maaned) {
            a += s.anna; b += s.bjorn
            result.append(DagSum(dag: s.dag, anna: a, bjorn: b))
        }
        return result
    }
}
