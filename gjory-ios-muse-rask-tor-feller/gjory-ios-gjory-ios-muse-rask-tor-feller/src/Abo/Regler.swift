import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var due: Dag = o.sistGjort.map { $0.pluss(o.intervallDager) } ?? iDag
        var tellt: Set<Dag> = []
        while true {
            let kandidater = Set(ferier.flatMap { ferie in
                var dager: [Dag] = []
                var d = ferie.fra
                while d <= ferie.til {
                    if (o.sistGjort == nil || d > o.sistGjort!) && d <= due && !tellt.contains(d) {
                        dager.append(d)
                    }
                    d = d.pluss(1)
                }
                return dager
            })
            if kandidater.isEmpty { break }
            tellt.formUnion(kandidater)
            due = due.pluss(kandidater.count)
        }
        if o.maaneder.isEmpty { return due }
        if due < iDag && !o.maaneder.contains(iDag.maaned) {
            return nesteMaanedEtter(iDag, o.maaneder)
        }
        if !o.maaneder.contains(due.maaned) {
            return nesteMaanedEtter(due, o.maaneder)
        }
        return due
    }

    private static func nesteMaanedEtter(_ dag: Dag, _ maaneder: Set<Int>) -> Dag {
        var aar = dag.aar, maaned = dag.maaned
        for _ in 0..<12 {
            maaned += 1
            if maaned == 13 { maaned = 1; aar += 1 }
            if maaneder.contains(maaned) { return Dag(aar, maaned, 1) }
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
            let navn = norskSammenlign(a.navn, b.navn)
            if navn != 0 { return navn < 0 }
            return a.id < b.id
        }
    }

    private static func norskSammenlign(_ a: String, _ b: String) -> Int {
        let alfabet: [Character] = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z", "æ", "ø", "å"]
        let aa = Array(a.lowercased()), bb = Array(b.lowercased())
        for i in 0..<min(aa.count, bb.count) {
            if aa[i] == bb[i] { continue }
            let ra = alfabet.firstIndex(of: aa[i]) ?? 1000 + Int(aa[i].unicodeScalars.first?.value ?? 0)
            let rb = alfabet.firstIndex(of: bb[i]) ?? 1000 + Int(bb[i].unicodeScalars.first?.value ?? 0)
            return ra < rb ? -1 : 1
        }
        return aa.count < bb.count ? -1 : (aa.count > bb.count ? 1 : 0)
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        (1...Dag.antall(aar, maaned)).map { dag in
            DagSum(dag: dag,
                   anna: gjort.filter { $0.person == .anna && $0.dato.aar == aar && $0.dato.maaned == maaned && $0.dato.dag == dag }.count,
                   bjorn: gjort.filter { $0.person == .bjorn && $0.dato.aar == aar && $0.dato.maaned == maaned && $0.dato.dag == dag }.count)
        }
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0
        return perDag(gjort, aar: aar, maaned: maaned).map { d in
            a += d.anna; b += d.bjorn
            return DagSum(dag: d.dag, anna: a, bjorn: b)
        }
    }
}
