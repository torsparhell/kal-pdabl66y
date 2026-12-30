import Foundation

enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var due: Dag
        if let sist = o.sistGjort { due = sist.pluss(o.intervallDager) } else { due = iDag }
        if let sist = o.sistGjort {
            var counted: Set<Dag> = []
            while true {
                let kandidater = ferier.flatMap { f in
                    var d = f.fra
                    var out: [Dag] = []
                    while d <= f.til { out.append(d); d = d.pluss(1) }
                    return out
                }.filter { $0 > sist && $0 <= due && !counted.contains($0) }
                guard let neste = kandidater.min() else { break }
                counted.insert(neste)
                due = due.pluss(1)
            }
        }
        if !o.maaneder.isEmpty {
            if !o.maaneder.contains(due.maaned) {
                due = nesteMaaned(due, o.maaneder)
            }
            if due < iDag && !o.maaneder.contains(iDag.maaned) {
                due = nesteMaaned(iDag, o.maaneder)
            }
        }
        return due
    }
    private static func nesteMaaned(_ fra: Dag, _ maaneder: Set<Int>) -> Dag {
        for offset in 1...12 {
            let total = fra.maaned - 1 + offset
            let maaned = total % 12 + 1
            let aar = fra.aar + total / 12
            if maaneder.contains(maaned) { return Dag(aar, maaned, 1) }
        }
        return fra
    }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let due = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: due)
    }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset { return "På pause" }
        if o.slettet { return "Slettet" }
        if o.sistGjort == nil, let due = forfall(o, iDag: iDag, ferier: ferier), due == iDag { return "Aldri gjort" }
        guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        if d > 1 { return "Om \(d) dager" }
        if d == -1 { return "1 dag over" }
        return "\(abs(d)) dager over"
    }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let filtrert = oppgaver.filter { o in
            guard let due = forfall(o, iDag: iDag, ferier: ferier), due <= iDag else { return false }
            if let bare = bare {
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
        let rang: [String: Int] = ["a":0,"b":1,"c":2,"d":3,"e":4,"f":5,"g":6,"h":7,"i":8,"j":9,"k":10,"l":11,"m":12,"n":13,"o":14,"p":15,"q":16,"r":17,"s":18,"t":19,"u":20,"v":21,"w":22,"x":23,"y":24,"z":25,"æ":26,"ø":27,"å":28]
        let aa = a.lowercased().map { String($0) }
        let bb = b.lowercased().map { String($0) }
        for i in 0..<min(aa.count, bb.count) {
            let ra = rang[aa[i]] ?? 99
            let rb = rang[bb[i]] ?? 99
            if ra != rb { return ra < rb }
            if aa[i] != bb[i] { return aa[i] < bb[i] }
        }
        return aa.count < bb.count
    }
    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        (1...Dag.antall(aar, maaned)).map { dag in
            let g = gjort.filter { $0.dato.aar == aar && $0.dato.maaned == maaned && $0.dato.dag == dag }
            return DagSum(dag: dag, anna: g.filter { $0.person == .anna }.count, bjorn: g.filter { $0.person == .bjorn }.count)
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
