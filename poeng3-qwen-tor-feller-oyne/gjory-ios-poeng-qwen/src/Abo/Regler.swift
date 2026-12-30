import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        let f0 = o.sistGjort?.pluss(o.intervallDager) ?? iDag
        var f = f0
        if let sist = o.sistGjort {
            var p = 0
            while true {
                let v = antallFerieDager(fra: sist, til: f0.pluss(p), ferier: ferier)
                if v == p { break }
                p = v
            }
            f = f0.pluss(p)
        }
        if !o.maaneder.isEmpty {
            if !o.maaneder.contains(f.maaned) { f = foersteIMaanedEtter(f, o.maaneder) }
            if f < iDag && !o.maaneder.contains(iDag.maaned) { f = foersteIMaanedEtter(iDag, o.maaneder) }
        }
        return f
    }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        forfall(o, iDag: iDag, ferier: ferier).map { iDag.dager(til: $0) }
    }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset || o.slettet { return "På pause" }
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        let d = iDag.dager(til: f)
        if o.sistGjort == nil && d <= 0 { return "Aldri gjort" }
        if d > 1 { return "Om \(d) dager" }
        if d == 1 { return "I morgen" }
        if d == 0 { return "I dag" }
        if d == -1 { return "1 dag over" }
        return "\(-d) dager over"
    }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let aktuelle = oppgaver.filter { o in
            guard !o.pauset, !o.slettet else { return false }
            return forfall(o, iDag: iDag, ferier: ferier).map { $0 <= iDag } ?? false
        }
        let valgte = aktuelle.filter { o in
            switch bare {
            case nil: return true
            case .some(let p):
                switch o.hvem {
                case .begge: return true
                case .annenhver: return o.tur == p
                case .anna: return p == .anna
                case .bjorn: return p == .bjorn
                }
            }
        }
        return valgte.sorted { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? 0
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? 0
            if da != db { return da < db }
            let na = norskNokkel(a.navn), nb = norskNokkel(b.navn)
            if na != nb { return listeforran(na, nb) }
            return a.id < b.id
        }
    }
    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        let n = Dag.antall(aar, maaned)
        var s = (1...n).map { DagSum(dag: $0, anna: 0, bjorn: 0) }
        for g in gjort where g.dato.aar == aar && g.dato.maaned == maaned {
            if g.person == .anna { s[g.dato.dag - 1].anna += 1 } else { s[g.dato.dag - 1].bjorn += 1 }
        }
        return s
    }
    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        let p = perDag(gjort, aar: aar, maaned: maaned)
        var ut: [DagSum] = [], a = 0, b = 0
        for d in p { a += d.anna; b += d.bjorn; ut.append(DagSum(dag: d.dag, anna: a, bjorn: b)) }
        return ut
    }

    /// Norsk alfabetisk nøkkel: æ, ø, å bakerst, ellers bokstavenes kodepunkter.
    static func norskNokkel(_ tekst: String) -> [Int] {
        tekst.lowercased().unicodeScalars.map { s in
            switch s {
            case "æ": 123
            case "ø": 124
            case "å": 125
            default: Int(s.value) ?? 0
            }
        }
    }
    /// Sann når teksten a kjemfør teksten b i norsk alfabetisk orden.
    static func norskEnn(_ a: String, _ b: String) -> Bool { listeforran(norskNokkel(a), norskNokkel(b)) }
    private static func listeforran(_ a: [Int], _ b: [Int]) -> Bool {
        for i in 0..<min(a.count, b.count) {
            if a[i] != b[i] { return a[i] < b[i] }
        }
        return a.count < b.count
    }

    /// Antall distinkte feriedager i (fra, til].
    private static func antallFerieDager(fra: Dag, til: Dag, ferier: [Ferie]) -> Int {
        var n = 0
        var d = fra.pluss(1)
        while d <= til {
            if ferier.contains(where: { $0.fra <= d && d <= $0.til }) { n += 1 }
            d = d.pluss(1)
        }
        return n
    }
    private static func foersteIMaanedEtter(_ d: Dag, _ maaneder: Set<Int>) -> Dag {
        var m = d.maaned + 1, a = d.aar
        if m > 12 { m = 1; a += 1 }
        while !maaneder.contains(m) {
            m += 1
            if m > 12 { m = 1; a += 1 }
        }
        return Dag(a, m, 1)
    }
}